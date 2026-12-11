import SwiftUI

struct RootView: View {
    @EnvironmentObject private var session: AppSession

    var body: some View {
        TabView {
            HomeView()
                .tabItem { Label("首页", systemImage: "house.fill") }

            LiveView()
                .tabItem { Label("直播", systemImage: "dot.radiowaves.left.and.right") }

            BangumiView()
                .tabItem { Label("番剧", systemImage: "play.rectangle.fill") }

            DynamicView()
                .tabItem { Label("动态", systemImage: "rectangle.stack.fill") }

            MineView()
                .tabItem { Label("我的", systemImage: "person.crop.circle") }
        }
    }
}

extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
