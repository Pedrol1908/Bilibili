import Foundation
import Combine

final class HomeModel: ObservableObject {
    @Published var items: [VideoSummary] = []
    @Published var loading = false
    @Published var message: String?

    private var cache: [Int: [VideoSummary]] = [:]

    func load(tab: Int, force: Bool = false) async {
        if !force, let hit = cache[tab], !hit.isEmpty {
            await MainActor.run { self.items = hit; self.message = nil }
            return
        }
        await MainActor.run {
            self.loading = true
            self.message = nil
        }
        do {
            let list: [VideoSummary]
            switch tab {
            case 1:
                list = try await BiliAPI.shared.popular(page: 1)
            case 2:
                list = try await BiliAPI.shared.ranking()
            default:
                list = try await BiliAPI.shared.recommend()
            }
            cache[tab] = list
            await MainActor.run {
                self.items = list
                self.loading = false
                if list.isEmpty { self.message = "暂无内容" }
            }
        } catch {
            await MainActor.run {
                self.loading = false
                self.message = error.localizedDescription
            }
        }
    }

    func reload(tab: Int) async {
        await load(tab: tab, force: true)
    }
}
