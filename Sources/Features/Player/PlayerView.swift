import SwiftUI

struct PlayerView: View {
    let bvid: String
    let cid: Int64
    let title: String

    @StateObject private var model = PlayerViewModel()
    @ObservedObject private var downloads = DownloadManager.shared
    @State private var danmakuOn = true

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                playerArea
                detailArea
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .task { await bootstrap() }
        .onDisappear { model.stop() }
    }

    private func bootstrap() async {
        if let local = DownloadManager.shared.localURLs(bvid: bvid, cid: cid) {
            await model.loadLocal(video: local.0, audio: local.1)
            return
        }
        await model.load(bvid: bvid, cid: cid)
    }

    private var playerArea: some View {
        ZStack {
            Color.black
            VideoSurface(player: model.player.videoPlayer, onLayer: { layer in
                model.player.attach(layer: layer)
            })
            if danmakuOn && Settings.shared.danmakuEnabled && !model.offline {
                DanmakuCanvas(
                    engine: model.danmaku,
                    time: model.player.currentTime,
                    opacity: Settings.shared.danmakuOpacity
                )
            }
            if model.loading {
                ProgressView().tint(.white)
            }
        }
        .frame(height: 232)
        .overlay(alignment: .bottom) { transport }
        .background(Color.black)
    }

    private var transport: some View {
        VStack(spacing: 4) {
            Slider(
                value: Binding(
                    get: { model.player.currentTime },
                    set: { model.player.seek($0) }
                ),
                in: 0...max(model.player.duration, 1)
            )
            .tint(Theme.pink)

            HStack(spacing: 16) {
                Button { model.player.toggle() } label: {
                    Image(systemName: model.player.isPlaying ? "pause.fill" : "play.fill")
                        .foregroundStyle(.white)
                }
                Text(VideoSummary.text(seconds: Int(model.player.currentTime)))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.white.opacity(0.85))
                Text(VideoSummary.text(seconds: Int(model.player.duration)))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.white.opacity(0.5))

                Spacer()

                Button { danmakuOn.toggle() } label: {
                    Image(systemName: danmakuOn ? "text.bubble.fill" : "text.bubble")
                        .foregroundStyle(.white)
                }
                .opacity(model.offline ? 0.4 : 1)

                Button { model.player.pip.toggle() } label: {
                    Image(systemName: "pip.enter")
                        .foregroundStyle(.white)
                }
                .opacity(model.player.pip.isPossible ? 1 : 0.4)

                AirPlayButton()
                    .frame(width: 22, height: 22)

                Button { cacheVideo() } label: {
                    Image(systemName: cacheIcon)
                        .foregroundStyle(.white)
                }
                .disabled(model.detail == nil || isCaching)

                Menu {
                    ForEach(0..<model.qualities.count, id: \.self) { index in
                        Button(model.qualityNames[safe: index] ?? String(model.qualities[index])) {
                            Task { await model.changeQuality(model.qualities[index]) }
                        }
                    }
                } label: {
                    Image(systemName: "rectangle.on.rectangle")
                        .foregroundStyle(.white)
                }
            }
            .font(.footnote)
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
        .background(
            LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .top, endPoint: .bottom)
        )
    }

    private var isCaching: Bool {
        downloads.isDownloading(bvid: bvid, cid: model.selectedCid)
    }

    private var cacheIcon: String {
        if downloads.contains(bvid: bvid, cid: model.selectedCid) { return "checkmark.circle.fill" }
        if isCaching { return "arrow.down.circle" }
        return "arrow.down.circle"
    }

    private func cacheVideo() {
        guard let detail = model.detail else { return }
        let target = model.selectedCid > 0 ? model.selectedCid : detail.cid
        Task {
            await DownloadManager.shared.enqueue(
                bvid: detail.bvid,
                cid: target,
                title: detail.title,
                cover: detail.pic
            )
        }
    }

    private var detailArea: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(model.detail?.title ?? title)
                .font(.headline)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 10) {
                RemoteImage(url: model.detail?.owner?.face ?? "")
                    .frame(width: 34, height: 34)
                    .clipShape(Circle())
                Text(model.detail?.owner?.name ?? "UP主")
                    .font(.subheadline)
                Spacer()
                if model.offline {
                    Label("离线", systemImage: "arrow.down.circle.fill")
                        .font(.caption2)
                        .foregroundStyle(Theme.pink)
                }
                Text(model.detail.map { VideoSummary.text(seconds: $0.duration) } ?? "")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if let progress = downloads.progress[downloads.key(bvid: bvid, cid: model.selectedCid)] {
                ProgressView(value: progress) {
                    Text("缓存中 " + String(Int(progress * 100)) + "%")
                        .font(.caption2)
                }
                .tint(Theme.pink)
            }

            if let stat = model.detail?.stat {
                HStack(spacing: 18) {
                    Label(String(stat.view ?? 0), systemImage: "play.rectangle")
                    Label(String(stat.danmaku ?? 0), systemImage: "text.bubble")
                    Label(String(stat.like ?? 0), systemImage: "hand.thumbsup")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            if let desc = model.detail?.desc, !desc.isEmpty {
                Text(desc)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(6)
            }

            if let pages = model.detail?.pages, pages.count > 1 {
                VStack(alignment: .leading, spacing: 10) {
                    Text("分P（\(pages.count)）")
                        .font(.subheadline.weight(.semibold))
                    ForEach(pages) { page in
                        Button {
                            Task { await model.switchPage(page) }
                        } label: {
                            HStack(spacing: 8) {
                                Text("P\(page.page)")
                                    .font(.caption)
                                    .foregroundStyle(Theme.pink)
                                Text(page.part)
                                    .font(.caption)
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                Spacer()
                                Text(VideoSummary.text(seconds: page.duration))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if let message = model.message {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
        }
        .padding(16)
    }
}
