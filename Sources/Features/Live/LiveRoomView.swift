import SwiftUI
import AVFoundation

final class LiveRoomModel: ObservableObject {
    let player = AVPlayer()
    let danmaku = LiveDanmakuClient()

    @Published var url: URL?
    @Published var message: String?

    func start(room: LiveRoom) async {
        do {
            let info = try await BiliAPI.shared.liveDanmuInfo(roomId: room.roomid)
            if let host = info.host_list?.first?.host,
               let port = info.host_list?.first?.wss_port ?? info.host_list?.first?.ws_port {
                danmaku.connect(roomId: room.roomid, token: info.token ?? "", host: host, port: port)
            }
            guard let play = try await BiliAPI.shared.livePlayURL(roomId: room.roomid) else {
                await MainActor.run { self.message = "当前直播间没有可用流" }
                return
            }
            await MainActor.run {
                self.url = play
                self.player.replaceCurrentItem(with: AVPlayerItem(url: play))
                self.player.play()
            }
        } catch {
            await MainActor.run { self.message = error.localizedDescription }
        }
    }

    func stop() {
        player.pause()
        player.replaceCurrentItem(with: nil)
        danmaku.disconnect()
    }
}

struct LiveRoomView: View {
    let room: LiveRoom
    @StateObject private var model = LiveRoomModel()

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                Color.black
                VideoSurface(player: model.player)
                if model.url == nil {
                    ProgressView().tint(.white)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(room.title)
                        .font(.footnote)
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    HStack(spacing: 8) {
                        Text("在线 " + room.onlineText)
                        Text(model.danmaku.connected ? "弹幕已连接" : "弹幕连接中")
                    }
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.75))
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(LinearGradient(colors: [.clear, .black.opacity(0.7)], startPoint: .top, endPoint: .bottom))
            }
            .frame(height: 240)

            if let message = model.message {
                Text(message).font(.footnote).foregroundStyle(.secondary).padding(8)
            }

            List(model.danmaku.messages) { item in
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
        .task { await model.start(room: room) }
        .onDisappear { model.stop() }
    }
}
