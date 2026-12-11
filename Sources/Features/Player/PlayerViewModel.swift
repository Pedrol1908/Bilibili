import Foundation
import Combine

final class PlayerViewModel: ObservableObject {
    let player = PlayerModel()
    let danmaku = DanmakuEngine()
    private var bag = Set<AnyCancellable>()

    init() {
        player.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &bag)
    }

    @Published var detail: VideoDetail?
    @Published var qualities: [Int] = []
    @Published var qualityNames: [String] = []
    @Published var loading = true
    @Published var message: String?
    @Published var selectedCid: Int64 = 0
    @Published var currentQuality: Int = 0
    @Published var offline = false

    func load(bvid: String, cid: Int64) async {
        await MainActor.run {
            self.loading = true
            self.message = nil
        }
        do {
            let info = try await BiliAPI.shared.video(bvid: bvid)
            let target = cid > 0 ? cid : info.cid
            await MainActor.run {
                self.detail = info
                self.selectedCid = target
            }
            try await start(bvid: bvid, cid: target, aid: info.aid, quality: Settings.shared.quality)
        } catch {
            await MainActor.run {
                self.loading = false
                self.message = error.localizedDescription
            }
        }
    }

    func loadLocal(video: URL, audio: URL?) async {
        await MainActor.run {
            self.offline = true
            self.loading = false
            self.message = nil
            self.player.load(video: video, audio: audio)
        }
        if Settings.shared.autoPlay {
            await MainActor.run { self.player.play() }
        }
    }

    func switchPage(_ page: VideoDetail.Page) async {
        guard let detail else { return }
        await MainActor.run {
            self.selectedCid = page.cid
            self.loading = true
        }
        do {
            try await start(bvid: detail.bvid, cid: page.cid, aid: detail.aid, quality: Settings.shared.quality)
        } catch {
            await MainActor.run {
                self.loading = false
                self.message = error.localizedDescription
            }
        }
    }

    func changeQuality(_ qn: Int) async {
        guard let detail else { return }
        await MainActor.run { self.loading = true }
        do {
            try await start(bvid: detail.bvid, cid: selectedCid, aid: detail.aid, quality: qn)
        } catch {
            await MainActor.run {
                self.loading = false
                self.message = error.localizedDescription
            }
        }
    }

    private func start(bvid: String, cid: Int64, aid: Int64, quality: Int) async throws {
        let play = try await BiliAPI.shared.playURL(bvid: bvid, cid: cid, qn: quality)
        let list = await BiliAPI.shared.danmaku(cid: cid, aid: aid)
        await MainActor.run {
            self.qualities = play.accept_quality ?? []
            self.qualityNames = play.accept_description ?? []
            self.apply(play)
            self.danmaku.reset()
            self.danmaku.feed(list, width: 420)
            self.loading = false
        }
    }

    private func apply(_ info: PlayInfo) {
        player.stop()
        if let dash = info.dash, let videos = dash.video, !videos.isEmpty {
            let sorted = videos.sorted { ($0.bandwidth ?? 0) > ($1.bandwidth ?? 0) }
            guard let video = sorted.first, let url = URL(string: video.baseUrl) else {
                message = "播放地址无效"
                return
            }
            let audio = (dash.audio ?? []).sorted { ($0.bandwidth ?? 0) > ($1.bandwidth ?? 0) }.first
            player.load(video: url, audio: audio.flatMap { URL(string: $0.baseUrl) })
            player.duration = Double(dash.duration ?? 0)
            currentQuality = video.id
        } else if let durl = info.durl?.first, let url = URL(string: durl.url) {
            player.load(video: url, audio: nil)
            player.duration = Double(durl.length ?? 0)
            currentQuality = info.quality ?? 0
        } else {
            message = "该视频没有可用的播放地址"
            return
        }
        if Settings.shared.autoPlay { player.play() }
    }

    func stop() {
        player.stop()
    }
}
