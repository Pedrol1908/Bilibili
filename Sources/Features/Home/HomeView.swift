import SwiftUI

struct HomeView: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @EnvironmentObject private var session: AppSession
    @StateObject private var model = HomeModel()
    @State private var tab = 0
    @State private var sheet: HomeSheet?
    private let channels = ["推荐", "热门", "排行"]

    private enum HomeSheet: Int, Identifiable {
        case search, messages, login
        var id: Int { rawValue }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                header
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 16) {
                        if let lead = model.items.first, tab == 0 {
                            NavigationLink(value: lead) {
                                FeaturedVideo(item: lead)
                            }
                            .buttonStyle(.plain)
                        }

                        LazyVGrid(columns: columns, alignment: .leading, spacing: 18) {
                            ForEach(model.items.dropFirst(tab == 0 ? 1 : 0)) { item in
                                NavigationLink(value: item) { VideoCard(item: item) }
                                    .buttonStyle(.plain)
                            }
                        }
                        if model.loading {
                            ProgressView().frame(maxWidth: .infinity)
                        }
                        if let message = model.message {
                            VStack(spacing: 8) {
                                Text(message).font(.footnote).foregroundStyle(.secondary)
                                Button("重新加载") { Task { await model.load(tab: tab, force: true) } }
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                }
                .id(tab)
                .refreshable { await model.load(tab: tab, force: true) }
            }
            .navigationTitle("Bilinano")
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: VideoSummary.self) { item in
                PlayerView(bvid: item.bvid, cid: item.cid ?? 0, title: item.title)
            }
            .sheet(item: $sheet) { sheet in
                switch sheet {
                case .search: SearchView()
                case .messages: MessageView()
                case .login: LoginView()
                }
            }
            .task(id: tab) { await model.load(tab: tab) }
        }
    }

    private var columns: [GridItem] {
        if typeSize.isAccessibilitySize { return [GridItem(.flexible())] }
        return [GridItem(.adaptive(minimum: 138, maximum: 300), spacing: 12, alignment: .top)]
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                if session.loggedIn {
                    if let face = session.account?.face, !face.isEmpty {
                        RemoteImage(url: face.hasPrefix("//") ? "https:" + face : face)
                            .frame(width: 38, height: 38).clipShape(Circle())
                            .accessibilityLabel(session.account?.name ?? "头像")
                    } else {
                        Image(systemName: "person.crop.circle.fill")
                            .font(.title).foregroundStyle(.secondary)
                            .accessibilityLabel(session.account?.name ?? "头像")
                    }
                } else {
                    Button { sheet = .login } label: {
                        Text("登录").font(.caption.weight(.medium))
                            .frame(width: 40, height: 40)
                            .background(Theme.card, in: Circle())
                            .frame(width: 44, height: 44)
                    }
                }
                Button { sheet = .search } label: {
                    Label("搜索视频、UP 主", systemImage: "magnifyingglass")
                        .font(.subheadline).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .padding(.horizontal, 14)
                        .background(Theme.card, in: Capsule())
                }
                Button { sheet = .messages } label: {
                    Image(systemName: "envelope").frame(width: 44, height: 44)
                }
                .accessibilityLabel("私信")
            }
            .buttonStyle(.plain)

            HStack(spacing: 4) {
                ForEach(channels.indices, id: \.self) { index in
                    Button { tab = index } label: {
                        Text(channels[index])
                            .font(.subheadline.weight(tab == index ? .bold : .regular))
                            .padding(.horizontal, 16).frame(minHeight: 44)
                            .background(tab == index ? Theme.blue.opacity(0.18) : .clear, in: Capsule())
                    }
                    .accessibilityAddTraits(tab == index ? .isSelected : [])
                }
            }
            .buttonStyle(.plain)
            .glassCard(corner: 24)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
    }
}

private struct FeaturedVideo: View {
    let item: VideoSummary

    var body: some View {
        Rectangle().fill(Theme.card)
            .aspectRatio(2.25, contentMode: .fit)
            .overlay { RemoteImage(url: item.pic) }
            .overlay {
                LinearGradient(colors: [.clear, .black.opacity(0.80)], startPoint: .center, endPoint: .bottom)
            }
            .overlay(alignment: .bottomLeading) {
                Text(item.title)
                    .font(.headline).foregroundStyle(.white).lineLimit(2)
                    .padding(14)
            }
            .clipShape(RoundedRectangle(cornerRadius: 18))
    }
}

private struct VideoCard: View {
    let item: VideoSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Rectangle().fill(Theme.card)
                .aspectRatio(16.0 / 9.0, contentMode: .fit)
                .overlay { RemoteImage(url: item.pic) }
                .overlay(alignment: .bottomTrailing) {
                    if item.duration > 0 {
                        Text(item.durationText)
                            .font(.caption2.monospacedDigit()).foregroundStyle(.white)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(.black.opacity(0.68), in: Capsule())
                            .padding(6)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 10))
            Text(item.title)
                .font(.subheadline.weight(.semibold))
                .lineLimit(2).multilineTextAlignment(.leading)
            HStack(spacing: 5) {
                Text(item.owner?.name ?? "UP 主").lineLimit(1)
                Spacer(minLength: 2)
                if item.stat?.view != nil {
                    Label(item.viewText, systemImage: "play.fill").lineLimit(1)
                }
            }
            .font(.caption2).foregroundStyle(.secondary)
        }
        .contentShape(Rectangle())
    }
}
