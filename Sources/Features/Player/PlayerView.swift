import SwiftUI

struct PlayerView: View {
    let bvid: String
    let cid: Int64
    let title: String

    @StateObject private var model = PlayerViewModel()
    @ObservedObject private var downloads = DownloadManager.shared
    @State private var danmakuOn = true

    @State private var showComments = false
    @State private var showControls = true
    @State private var showDescription = false

    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                playerArea
                    .frame(height: min(geometry.size.width * 9 / 16, geometry.size.height * 0.54))

                if !model.offline, model.detail != nil {
                    Picker("视频内容", selection: $showComments) {
                        Text("简介").tag(false)
                        Text("评论").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 16).padding(.vertical, 8)
                }
                ScrollView {
                    if showComments, let detail = model.detail, !model.offline {
                        VideoDiscussion(aid: detail.aid)
                    } else {
                        VStack(alignment: .leading, spacing: 0) {
                            detailArea
                            if !model.offline, model.detail != nil {
                                RelatedVideos(bvid: bvid)
                            }
                        }
                    }
                }
            }
        }
        .toolbar(.visible, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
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
        .contentShape(Rectangle())
        .onTapGesture { showControls.toggle() }
        .accessibilityAction(named: "显示或隐藏播放控件") { showControls.toggle() }
        .overlay(alignment: .bottom) {
            if showControls { transport }
        }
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
            .accessibilityLabel("播放进度")
            .tint(Theme.blue)

            HStack(spacing: 12) {
                Button { model.player.toggle() } label: {
                    Image(systemName: model.player.isPlaying ? "pause.fill" : "play.fill")
                        .foregroundStyle(.white)
                }
                .accessibilityLabel(model.player.isPlaying ? "暂停" : "播放")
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
                .accessibilityLabel(danmakuOn ? "关闭弹幕" : "开启弹幕")
                .disabled(model.offline)

                Button { model.player.pip.toggle() } label: {
                    Image(systemName: "pip.enter")
                        .foregroundStyle(.white)
                }
                .accessibilityLabel("画中画")
                .opacity(model.player.pip.isPossible ? 1 : 0.4)

                AirPlayButton()
                    .frame(width: 22, height: 22)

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
                .accessibilityLabel("画质")
                .disabled(model.qualities.isEmpty)
            }
            .font(.footnote)
        }
        .padding(10)
        .glassCard(corner: 18)
        .environment(\.colorScheme, .dark)
        .padding(.horizontal, 8)
        .padding(.bottom, 8)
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

            HStack(spacing: 20) {
                if let url = URL(string: "https://www.bilibili.com/video/" + bvid) {
                    ShareLink(item: url) { Label("分享", systemImage: "square.and.arrow.up") }
                }
                if !model.offline {
                    Button(action: cacheVideo) {
                        Label(downloads.contains(bvid: bvid, cid: model.selectedCid) ? "已缓存" : "缓存", systemImage: cacheIcon)
                    }
                    .disabled(model.detail == nil || isCaching || downloads.contains(bvid: bvid, cid: model.selectedCid))
                }
            }
            .font(.subheadline.weight(.medium))
            .tint(Theme.blue)

            if let desc = model.detail?.desc, !desc.isEmpty {
                DisclosureGroup("视频简介", isExpanded: $showDescription) {
                    Text(desc)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 4)
                }
                .font(.subheadline.weight(.medium))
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

private struct RelatedVideos: View {
    let bvid: String
    @State private var items: [VideoSummary]?
    @State private var errorText: String?
    @State private var attempt = 0

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 10) {
            Divider()
            Text("相关推荐").font(.headline)
            if let items {
                if items.isEmpty { Text("暂无相关推荐").foregroundStyle(.secondary) }
                ForEach(items) { item in
                    NavigationLink {
                        PlayerView(bvid: item.bvid, cid: item.cid ?? 0, title: item.title)
                    } label: {
                        SearchRow(item: item)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            } else if let errorText {
                Text(errorText).font(.footnote).foregroundStyle(.secondary)
                Button("重新加载推荐") { attempt += 1 }
            } else {
                ProgressView()
            }
        }
        .padding(.horizontal, 16).padding(.bottom, 20)
        .task(id: attempt) {
            guard items == nil else { return }
            errorText = nil
            do {
                let list = try await BiliAPI.shared.relatedVideos(bvid: bvid)
                if !Task.isCancelled { items = list }
            } catch {
                if !Task.isCancelled { errorText = error.localizedDescription }
            }
        }
    }
}

private struct VideoDiscussion: View {
    let aid: Int64
    @State private var comments: [VideoComment]?
    @State private var errorText: String?
    @State private var attempt = 0

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 14) {
            Text("热门评论").font(.headline)
            if let comments {
                if comments.isEmpty { Text("暂无评论").foregroundStyle(.secondary) }
                ForEach(comments) { comment in
                    VStack(alignment: .leading, spacing: 5) {
                        Text(comment.member.uname).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        Text(comment.content.message).font(.subheadline)
                        Divider().padding(.top, 5)
                    }
                }
            } else if let errorText {
                Text(errorText).font(.footnote).foregroundStyle(.secondary)
                Button("重新加载评论") { attempt += 1 }
            } else {
                ProgressView()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .task(id: attempt) {
            guard comments == nil else { return }
            errorText = nil
            do {
                let list = try await BiliAPI.shared.hotComments(aid: aid)
                if !Task.isCancelled { comments = list }
            } catch {
                if !Task.isCancelled { errorText = error.localizedDescription }
            }
        }
    }
}
