import Foundation
import Combine

final class AppSession: ObservableObject {
    static let shared = AppSession()

    @Published var account: Account?
    @Published var loggedIn = false
    @Published var ready = false

    private init() {}

    func bootstrap() async {
        await BiliAPI.shared.ensureBuvid()
        await BiliAPI.shared.refreshWBI()
        await refreshAccount()
        await MainActor.run { self.ready = true }
    }

    func refreshAccount() async {
        guard let nav = try? await BiliAPI.shared.nav() else { return }
        let logged = (nav.isLogin == true) && CookieStore.shared.isLoggedIn
        await MainActor.run {
            self.account = nav
            self.loggedIn = logged
        }
    }

    func logout() {
        CookieStore.shared.clear()
        account = nil
        loggedIn = false
    }
}
