import SwiftUI
import AVFoundation

@MainActor
final class LiveRoomModel: ObservableObject {
    let player = AVPlayer()
    @Published var url: URL?
    @Published var message: String?
    @Published var showOfficialPage = false
    private var statusObserver: NSKeyValueObservation?

    func start(room: LiveRoom) async {
        stop()
        message = nil
        do {
            let play = try await BiliAPI.shared.livePlayURL(roomId: room.roomid)
            try Task.checkCancellation()
            guard let play else {
                message = "当前直播间没有可用的 HLS 播放流"
                return
            }
            url = play
            let item = AVPlayerItem(url: play)
            player.replaceCurrentItem(with: item)
            statusObserver = item.observe(\.status, options: [.initial, .new]) { [weak self] item, _ in
                Task { @MainActor in
                    guard let self, self.player.currentItem === item, item.status == .failed else { return }
                    self.message = "播放流加载失败，可以前往官方直播间继续观看"
                }
            }
            player.play()
        } catch {
            guard !Task.isCancelled else { return }
            if let api = error as? APIError, [-352, 412].contains(api.code) {
                message = "此直播间需要在哔哩哔哩官方页面完成验证"
                showOfficialPage = true
            } else {
                message = error.localizedDescription
            }
        }
    }

    func stop() {
        statusObserver = nil
        player.pause()
        player.replaceCurrentItem(with: nil)
        url = nil
    }
}

struct LiveRoomView: View {
    let room: LiveRoom
    @StateObject private var model = LiveRoomModel()

    @StateObject private var danmaku = LiveDanmakuClient()
    @State private var danmakuUnavailable = false
    @State private var attempt = 0

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                Color.black
                VideoSurface(player: model.player)
                if model.url == nil && model.message == nil {
                    ProgressView().tint(.white)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(room.title)
                        .font(.footnote)
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    HStack(spacing: 8) {
                        Text("在线 " + room.onlineText)
                        Text(danmaku.connected ? "弹幕已连接" : (danmakuUnavailable ? "弹幕暂不可用" : "弹幕未连接"))
                    }
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.75))
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassCard(corner: 12)
                .padding(8)
            }
            .frame(height: 240)

            if let message = model.message {
                Text(message).font(.footnote).foregroundStyle(.secondary).padding(8)
                HStack {
                    Button("重试播放") { attempt += 1 }
                }
                .buttonStyle(.bordered)
            }

            List(danmaku.messages) { item in
                HStack(alignment: .top, spacing: 6) {
                    Text(item.user)
                        .font(.caption)
                        .foregroundStyle(Theme.pink)
                    Text(item.text)
                        .font(.caption)
                }
            }
            .listStyle(.plain)
        }
        .navigationTitle(room.uname ?? "直播间")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("官方直播间") { model.showOfficialPage = true }
            }
        }
        .task(id: attempt) { await model.start(room: room) }
        .task {
            do {
                let info = try await BiliAPI.shared.liveDanmuInfo(roomId: room.roomid)
                guard !Task.isCancelled else { return }
                if let server = info.host_list?.first, let host = server.host, let port = server.wss_port {
                    danmaku.connect(roomId: room.roomid, token: info.token ?? "", host: host, port: port)
                } else {
                    danmakuUnavailable = true
                }
            } catch {
                if !Task.isCancelled { danmakuUnavailable = true }
            }
        }
        .sheet(isPresented: $model.showOfficialPage) {
            OfficialLivePage(roomID: room.roomid)
        }
        .onDisappear {
            model.stop()
            danmaku.disconnect()
        }
    }
}
