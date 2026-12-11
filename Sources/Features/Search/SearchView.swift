import SwiftUI

final class SearchModel: ObservableObject {
    @Published var items: [VideoSummary] = []
    @Published var loading = false
    @Published var message: String?

    func search(_ keyword: String) async {
        let text = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        await MainActor.run {
            self.loading = true
            self.message = nil
        }
        do {
            let list = try await BiliAPI.shared.search(text)
            await MainActor.run {
                self.items = list
                self.loading = false
                if list.isEmpty { self.message = "没有找到相关视频" }
            }
        } catch {
            await MainActor.run {
                self.loading = false
                self.message = error.localizedDescription
            }
        }
    }
}

struct SearchView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var model = SearchModel()
    @State private var keyword = ""

    var body: some View {
        NavigationStack {
            List {
                ForEach(model.items) { item in
                    NavigationLink(value: item) {
                        SearchRow(item: item)
                    }
                }
                if model.loading {
                    HStack {
                        Spacer()
                        ProgressView()
                        Spacer()
                    }
                }
                if let message = model.message {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .listStyle(.plain)
            .navigationTitle("搜索")
            .navigationDestination(for: VideoSummary.self) { item in
                PlayerView(bvid: item.bvid, cid: item.cid ?? 0, title: item.title)
            }
            .searchable(text: $keyword, prompt: "搜索视频、UP主")
            .onSubmit(of: .search) {
                Task { await model.search(keyword) }
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }
}

struct SearchRow: View {
    let item: VideoSummary

    var body: some View {
        HStack(spacing: 10) {
            RemoteImage(url: item.pic)
                .frame(width: 132, height: 74)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
                Text(item.title)
                    .font(.subheadline)
                    .lineLimit(2)
                Text(item.owner?.name ?? "")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text(item.viewText + " 播放")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}
