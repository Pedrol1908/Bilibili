import SwiftUI

struct FavMedia: Identifiable, Decodable, Hashable {
    let bvid: String?
    let cover: String?
    let title: String?
    let duration: Int?
    let upper: Upper?

    struct Upper: Decodable, Hashable {
        let name: String?
    }

    var id: String { (bvid ?? "") + "|" + (title ?? "") }
}

extension BiliAPI {
    func favResources(mediaId: Int64, page: Int = 1) async throws -> [FavMedia] {
        struct Box: Decodable {
            let medias: [FavMedia]?
        }
        let box: Box = try await client.get(API.web, "/x/v3/fav/resource/list", [
            "media_id": String(mediaId),
            "pn": String(page),
            "ps": "20",
            "platform": "web"
        ])
        return box.medias ?? []
    }
}

final class FavDetailModel: ObservableObject {
    @Published var items: [FavMedia] = []
    @Published var loading = false
    @Published var message: String?

    func load(mediaId: Int64) async {
        await MainActor.run {
            self.loading = true
            self.message = nil
        }
        do {
            let list = try await BiliAPI.shared.favResources(mediaId: mediaId)
            await MainActor.run {
                self.items = list
                self.loading = false
                if list.isEmpty { self.message = "这个收藏夹是空的" }
            }
        } catch {
            await MainActor.run {
                self.loading = false
                self.message = error.localizedDescription
            }
        }
    }
}

struct FavDetailView: View {
    let folder: FavFolder
    @StateObject private var model = FavDetailModel()

    var body: some View {
        List(model.items) { media in
            NavigationLink {
                PlayerView(bvid: media.bvid ?? "", cid: 0, title: media.title ?? "")
            } label: {
                HStack(spacing: 10) {
                    RemoteImage(url: media.cover ?? "")
                        .frame(width: 120, height: 68)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(media.title ?? "")
                            .font(.caption)
                            .lineLimit(2)
                        Text(media.upper?.name ?? "")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle(folder.title)
        .navigationBarTitleDisplayMode(.inline)
        .task { await model.load(mediaId: folder.id) }
        .overlay {
            if model.loading { ProgressView() }
            if let message = model.message {
                Text(message).font(.footnote).foregroundStyle(.secondary)
            }
        }
    }
}
