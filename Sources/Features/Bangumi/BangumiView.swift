import SwiftUI

final class BangumiModel: ObservableObject {
    @Published var items: [Season] = []
    @Published var loading = false
    @Published var message: String?

    func load() async {
        await MainActor.run {
            self.loading = true
            self.message = nil
        }
        do {
            let list = try await BiliAPI.shared.seasons()
            await MainActor.run {
                self.items = list
                self.loading = false
                if list.isEmpty { self.message = "暂无番剧数据" }
            }
        } catch {
            await MainActor.run {
                self.loading = false
                self.message = error.localizedDescription
            }
        }
    }
}

struct BangumiView: View {
    @StateObject private var model = BangumiModel()

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 16) {
                    ForEach(model.items) { season in
                        VStack(alignment: .leading, spacing: 6) {
                            RemoteImage(url: season.cover)
                                .frame(height: 210)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            Text(season.title)
                                .font(.caption)
                                .lineLimit(2)
                            Text(season.index_show ?? "")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(16)
                if model.loading {
                    ProgressView().padding()
                }
                if let message = model.message {
                    Text(message).font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("番剧")
            .task { if model.items.isEmpty { await model.load() } }
            .refreshable { await model.load() }
        }
    }
}
