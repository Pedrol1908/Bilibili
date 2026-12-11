import Foundation
import Combine

@MainActor
final class AppSession: ObservableObject {
    static let shared = AppSession()

    @Published var account: Account?
    @Published var loggedIn = false
    @Published var ready = false
    private var revision = 0

    private init() {}

    func bootstrap() async {
        await refreshAccount()
        ready = true
        await BiliAPI.shared.ensureBuvid()
        await BiliAPI.shared.refreshWBI()
    }

    func refreshAccount() async {
        let snapshot = revision
        guard let nav = try? await BiliAPI.shared.nav(), snapshot == revision else { return }
        account = nav
        loggedIn = nav.isLogin == true && CookieStore.shared.isLoggedIn
    }

    func signIn(cookies: [String: String]) async throws {
        guard !(cookies["SESSDATA"] ?? "").isEmpty else {
            throw APIError(code: -1, message: "请先在官方页面完成登录")
        }
        let snapshot = revision
        let nav = try await BiliClient.shared.verifiedAccount(cookies: cookies)
        try Task.checkCancellation()
        guard revision == snapshot else { throw CancellationError() }
        try CookieStore.shared.replaceLogin(cookies)
        revision += 1
        account = nav
        loggedIn = true
    }

    func logout() {
        revision += 1
        CookieStore.shared.clear()
        account = nil
        loggedIn = false
    }
}
