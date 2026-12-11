import Foundation
import Combine
import Compression

struct LiveMessage: Identifiable {
    let id = UUID()
    let user: String
    let text: String
    let color: UInt32
}

enum Zlib {
    static func inflate(_ data: Data) -> Data {
        guard !data.isEmpty else { return Data() }
        var capacity = max(data.count * 12, 64 * 1024)
        for _ in 0..<3 {
            var output = [UInt8](repeating: 0, count: capacity)
            let written = data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) -> Int in
                guard let base = raw.bindMemory(to: UInt8.self).baseAddress else { return 0 }
                return compression_decode_buffer(&output, capacity, base, data.count, nil, COMPRESSION_ZLIB)
            }
            if written > 0 { return Data(output.prefix(written)) }
            capacity *= 4
        }
        return Data()
    }
}

final class LiveDanmakuClient: ObservableObject {
    @Published private(set) var messages: [LiveMessage] = []
    @Published private(set) var connected = false

    private var socket: URLSessionWebSocketTask?
    private var receiveTask: Task<Void, Never>?
    private var heartbeat: Task<Void, Never>?

    func connect(roomId: Int64, token: String, host: String, port: Int) {
        disconnect()
        guard let url = URL(string: "wss://" + host + ":" + String(port) + "/sub") else { return }
        let socket = URLSession.shared.webSocketTask(with: url)
        self.socket = socket
        socket.resume()
        connected = true

        let auth: [String: Any] = [
            "uid": 0,
            "roomid": roomId,
            "protover": 2,
            "platform": "web",
            "type": 2,
            "key": token
        ]
        if let body = try? JSONSerialization.data(withJSONObject: auth) {
            socket.send(.data(Self.packet(op: 7, body: body))) { _ in }
        }

        receiveTask = Task { [weak self] in
            while !Task.isCancelled {
                do {
                    let message = try await socket.receive()
                    switch message {
                    case .data(let data):
                        self?.handle(data)
                    case .string(let text):
                        if let data = text.data(using: .utf8) { self?.handle(data) }
                    @unknown default:
                        break
                    }
                } catch {
                    break
                }
            }
            await MainActor.run { self?.connected = false }
        }

        heartbeat = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 30_000_000_000)
                if Task.isCancelled { return }
                guard let socket = self?.socket else { return }
                socket.send(.data(Self.packet(op: 2, body: Data("[object Object]".utf8)))) { _ in }
            }
        }
    }

    func disconnect() {
        receiveTask?.cancel()
        heartbeat?.cancel()
        receiveTask = nil
        heartbeat = nil
        socket?.cancel(with: .goingAway, reason: nil)
        socket = nil
        connected = false
    }

    private func handle(_ data: Data) {
        let items = Self.parse(data)
        if items.isEmpty { return }
        Task { @MainActor in
            self.messages.append(contentsOf: items)
            if self.messages.count > 200 {
                self.messages.removeFirst(self.messages.count - 200)
            }
        }
    }

    static func packet(op: UInt32, body: Data) -> Data {
        var data = Data()
        var total = UInt32(16 + body.count).littleEndian
        var header = UInt16(16).littleEndian
        var version = UInt16(1).littleEndian
        var operation = op.littleEndian
        var sequence = UInt32(1).littleEndian
        data.append(Data(bytes: &total, count: 4))
        data.append(Data(bytes: &header, count: 2))
        data.append(Data(bytes: &version, count: 2))
        data.append(Data(bytes: &operation, count: 4))
        data.append(Data(bytes: &sequence, count: 4))
        data.append(body)
        return data
    }

    static func parse(_ data: Data) -> [LiveMessage] {
        let bytes = [UInt8](data)
        var offset = 0
        var result: [LiveMessage] = []
        while offset + 16 <= bytes.count {
            let total = Int(readU32(bytes, offset))
            let headerLength = Int(readU16(bytes, offset + 4))
            let version = Int(readU16(bytes, offset + 6))
            let op = Int(readU32(bytes, offset + 8))
            if total < headerLength || offset + total > bytes.count { break }
            let body = Data(bytes[(offset + headerLength)..<(offset + total)])
            if op == 5 {
                if version == 2 {
                    result.append(contentsOf: parse(Zlib.inflate(body)))
                } else if let text = String(data: body, encoding: .utf8), let message = decode(text) {
                    result.append(message)
                }
            }
            offset += total
        }
        return result
    }

    static func decode(_ text: String) -> LiveMessage? {
        guard let data = text.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let cmd = object["cmd"] as? String,
              cmd.hasPrefix("DANMU_MSG"),
              let info = object["info"] as? [Any],
              info.count > 2 else { return nil }
        let content = info[1] as? String ?? ""
        if content.isEmpty { return nil }
        var user = ""
        if let meta = info[2] as? [Any], meta.count > 1 {
            user = meta[1] as? String ?? ""
        }
        var color: UInt32 = 0xffffff
        if let head = info[0] as? [Any], head.count > 3, let raw = head[3] as? Int {
            color = UInt32(truncatingIfNeeded: raw)
        }
        return LiveMessage(user: user, text: content, color: color)
    }

    private static func readU16(_ bytes: [UInt8], _ offset: Int) -> UInt16 {
        UInt16(bytes[offset]) | (UInt16(bytes[offset + 1]) << 8)
    }

    private static func readU32(_ bytes: [UInt8], _ offset: Int) -> UInt32 {
        UInt32(bytes[offset])
            | (UInt32(bytes[offset + 1]) << 8)
            | (UInt32(bytes[offset + 2]) << 16)
            | (UInt32(bytes[offset + 3]) << 24)
    }
}
