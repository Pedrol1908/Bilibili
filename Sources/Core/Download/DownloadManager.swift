import Foundation
import Combine

struct OfflineItem: Codable, Identifiable, Hashable {
    let bvid: String
    let cid: Int64
    let title: String
    let cover: String
    let quality: Int
    let videoFile: String
    let audioFile: String?
    let bytes: Int64
    let createdAt: Double

    var id: String { bvid + "-" + String(cid) }

    var sizeText: String {
        let mb = Double(bytes) / 1024.0 / 1024.0
        return String(format: "%.1f MB", mb)
    }
}

final class FileDownloader: NSObject, URLSessionDownloadDelegate {
    static let shared = FileDownloader()

    private var session: URLSession!
    private let lock = NSLock()
    private var continuations: [Int: CheckedContinuation<URL, Error>] = [:]
    private var destinations: [Int: URL] = [:]
    private var handlers: [Int: (Double) -> Void] = [:]

    override init() {
        super.init()
        session = URLSession(configuration: .default, delegate: self, delegateQueue: nil)
    }

    func fetch(_ url: URL, to destination: URL, progress: @escaping (Double) -> Void) async throws -> URL {
        var request = URLRequest(url: url)
        request.setValue("https://www.bilibili.com/", forHTTPHeaderField: "Referer")
        request.setValue(BiliClient.userAgent, forHTTPHeaderField: "User-Agent")
        let task = session.downloadTask(with: request)
        let identifier = task.taskIdentifier
        lock.lock()
        destinations[identifier] = destination
        handlers[identifier] = progress
        lock.unlock()
        return try await withCheckedThrowingContinuation { continuation in
            lock.lock()
            continuations[identifier] = continuation
            lock.unlock()
            task.resume()
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard totalBytesExpectedToWrite > 0 else { return }
        lock.lock()
        let handler = handlers[downloadTask.taskIdentifier]
        lock.unlock()
        handler?(Double(totalBytesWritten) / Double(totalBytesExpectedToWrite))
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        lock.lock()
        let destination = destinations[downloadTask.taskIdentifier]
        let continuation = continuations.removeValue(forKey: downloadTask.taskIdentifier)
        handlers[downloadTask.taskIdentifier] = nil
        lock.unlock()
        guard let destination else {
            continuation?.resume(throwing: APIError(code: -1, message: "缺少目标路径"))
            return
        }
        do {
            if FileManager.default.fileExists(atPath: destination.path) {
                try FileManager.default.removeItem(at: destination)
            }
            try FileManager.default.moveItem(at: location, to: destination)
            continuation?.resume(returning: destination)
        } catch {
            continuation?.resume(throwing: error)
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let error else { return }
        lock.lock()
        let continuation = continuations.removeValue(forKey: task.taskIdentifier)
        lock.unlock()
        continuation?.resume(throwing: error)
    }
}

final class DownloadManager: ObservableObject {
    static let shared = DownloadManager()

    @Published private(set) var items: [OfflineItem] = []
    @Published private(set) var progress: [String: Double] = [:]
    @Published private(set) var errors: [String: String] = [:]

    private let folder: URL
    private let indexFile: URL

    private init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        folder = base.appendingPathComponent("Offline", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        indexFile = folder.appendingPathComponent("index.json")
        if let data = try? Data(contentsOf: indexFile),
           let list = try? JSONDecoder().decode([OfflineItem].self, from: data) {
            items = list
        }
    }

    func key(bvid: String, cid: Int64) -> String { bvid + "-" + String(cid) }

    func contains(bvid: String, cid: Int64) -> Bool {
        items.contains { $0.bvid == bvid && $0.cid == cid }
    }

    func isDownloading(bvid: String, cid: Int64) -> Bool {
        progress[key(bvid: bvid, cid: cid)] != nil
    }

    func localURLs(bvid: String, cid: Int64) -> (URL, URL?)? {
        guard let item = items.first(where: { $0.bvid == bvid && $0.cid == cid }) else { return nil }
        let video = folder.appendingPathComponent(item.videoFile)
        guard FileManager.default.fileExists(atPath: video.path) else { return nil }
        var audio: URL?
        if let name = item.audioFile {
            let candidate = folder.appendingPathComponent(name)
            if FileManager.default.fileExists(atPath: candidate.path) { audio = candidate }
        }
        return (video, audio)
    }

    func enqueue(bvid: String, cid: Int64, title: String, cover: String) async {
        let key = key(bvid: bvid, cid: cid)
        if contains(bvid: bvid, cid: cid) || isDownloading(bvid: bvid, cid: cid) { return }
        await MainActor.run {
            self.progress[key] = 0
            self.errors[key] = nil
        }
        do {
            let play = try await BiliAPI.shared.playURL(bvid: bvid, cid: cid, qn: Settings.shared.quality)
            guard let picked = pick(play) else {
                throw APIError(code: -1, message: "没有可缓存的码流")
            }
            let dir = folder.appendingPathComponent(key, isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let videoURL = dir.appendingPathComponent("video.m4s")
            let audioURL = dir.appendingPathComponent("audio.m4s")

            try await FileDownloader.shared.fetch(picked.video, to: videoURL) { value in
                Task { @MainActor in self.progress[key] = value * (picked.audio == nil ? 1.0 : 0.7) }
            }
            var hasAudio = false
            if let audio = picked.audio {
                try await FileDownloader.shared.fetch(audio, to: audioURL) { value in
                    Task { @MainActor in self.progress[key] = 0.7 + value * 0.3 }
                }
                hasAudio = true
            }

            let attrs = try? FileManager.default.attributesOfItem(atPath: videoURL.path)
            var size = (attrs?[.size] as? NSNumber)?.int64Value ?? 0
            if hasAudio {
                let audioAttrs = try? FileManager.default.attributesOfItem(atPath: audioURL.path)
                size += (audioAttrs?[.size] as? NSNumber)?.int64Value ?? 0
            }

            let item = OfflineItem(
                bvid: bvid,
                cid: cid,
                title: title,
                cover: cover,
                quality: picked.quality,
                videoFile: key + "/video.m4s",
                audioFile: hasAudio ? key + "/audio.m4s" : nil,
                bytes: size,
                createdAt: Date().timeIntervalSince1970
            )
            await MainActor.run {
                self.items.removeAll { $0.id == item.id }
                self.items.insert(item, at: 0)
                self.progress[key] = nil
                self.save()
            }
        } catch {
            await MainActor.run {
                self.progress[key] = nil
                self.errors[key] = error.localizedDescription
            }
        }
    }

    func remove(_ item: OfflineItem) {
        let dir = folder.appendingPathComponent(item.id, isDirectory: true)
        try? FileManager.default.removeItem(at: dir)
        items.removeAll { $0.id == item.id }
        save()
    }

    private func pick(_ info: PlayInfo) -> (video: URL, audio: URL?, quality: Int)? {
        if let dash = info.dash, let videos = dash.video, !videos.isEmpty {
            let sorted = videos.sorted { ($0.bandwidth ?? 0) > ($1.bandwidth ?? 0) }
            guard let video = sorted.first, let videoURL = URL(string: video.baseUrl) else { return nil }
            let audio = (dash.audio ?? []).sorted { ($0.bandwidth ?? 0) > ($1.bandwidth ?? 0) }.first
            return (videoURL, audio.flatMap { URL(string: $0.baseUrl) }, video.id)
        }
        if let durl = info.durl?.first, let url = URL(string: durl.url) {
            return (url, nil, info.quality ?? 0)
        }
        return nil
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(items) else { return }
        try? data.write(to: indexFile)
    }
}
