import SwiftUI

struct HomeView: View {
    @StateObject private var model = HomeModel()
    @State private var tab = 0
    @State private var showSearch = false

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 18) {
                    GlassGroup(spacing: 10) {
                        Picker("频道", selection: $tab) {
                            Text("推荐").tag(0)
                            Text("热门").tag(1)
                            Text("排行").tag(2)
                        }
                        .pickerStyle(.segmented)
                        .padding(6)
                        .glassCard(corner: 14)
                        .padding(.horizontal)
                    }

                    ForEach(model.items) { item in
                        NavigationLink(value: item) {
                            VideoCard(item: item)
                        }
                        .buttonStyle(.plain)
                    }

                    if model.loading {
                        ProgressView().padding(.vertical, 24)
                    }
                    if let message = model.message {
                        Text(message)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal)
                    }
                }
                .padding(.vertical, 8)
            }
            .refreshable { await model.reload(tab: tab) }
            .navigationTitle("哔哩轻")
            .navigationDestination(for: VideoSummary.self) { item in
                PlayerView(bvid: item.bvid, cid: item.cid ?? 0, title: item.title)
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSearch = true } label: {
                        Image(systemName: "magnifyingglass")
                    }
                }
            }
            .sheet(isPresented: $showSearch) {
                SearchView()
            }
            .task { await model.load(tab: tab) }
            .onChange(of: tab) { _, value in
                Task { await model.load(tab: value) }
            }
        }
    }
}

struct VideoCard: View {
    let item: VideoSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .bottomTrailing) {
                RemoteImage(url: item.pic)
                    .frame(height: 196)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
                Text(item.durationText)
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.black.opacity(0.6), in: Capsule())
                    .padding(8)
            }
            Text(item.title)
                .font(.subheadline.weight(.medium))
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            HStack(spacing: 6) {
                Text(item.owner?.name ?? "UP主")
                Text("·")
                Text(item.viewText + " 播放")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.horizontal)
        .contentShape(Rectangle())
    }
}
