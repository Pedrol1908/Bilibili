import SwiftUI

@main
struct BiliNanoApp: App {
    @StateObject private var session = AppSession.shared

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(session)
                .tint(Theme.pink)
                .task { await session.bootstrap() }
        }
    }
}
