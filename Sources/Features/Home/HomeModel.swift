import Foundation
import Combine

@MainActor
final class HomeModel: ObservableObject {
    @Published private(set) var items: [VideoSummary] = []
    @Published private(set) var loading = false
    @Published private(set) var message: String?

    private var cache: [Int: [VideoSummary]] = [:]
    private var currentRequest = UUID()

    func load(tab: Int, force: Bool = false) async {
        guard !Task.isCancelled else { return }
        let request = UUID()
        currentRequest = request
        items = cache[tab] ?? []
        message = nil
        loading = false
        if !force, !items.isEmpty { return }

        loading = true
        defer { if currentRequest == request { loading = false } }
        do {
            let list: [VideoSummary]
            switch tab {
            case 1: list = try await BiliAPI.shared.popular(page: 1)
            case 2: list = try await BiliAPI.shared.ranking()
            default: list = try await BiliAPI.shared.recommend()
            }
            guard currentRequest == request, !Task.isCancelled else { return }
            cache[tab] = list
            items = list
            if list.isEmpty { message = "暂无内容" }
        } catch {
            guard currentRequest == request, !Task.isCancelled else { return }
            message = error.localizedDescription
        }
    }
}
