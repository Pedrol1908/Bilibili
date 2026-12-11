import SwiftUI

struct MineView: View {
    @EnvironmentObject private var session: AppSession
    @State private var showLogin = false
    @State private var showHistory = false
    @State private var showFavorites = false
    @State private var showSettings = false
    @State private var showMessages = false
    @State private var showDownloads = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 14) {
                        RemoteImage(url: session.account?.face ?? "")
                            .frame(width: 56, height: 56)
                            .clipShape(Circle())
                        VStack(alignment: .leading, spacing: 4) {
                            Text(session.account?.name ?? "未登录")
                                .font(.headline)
                            Text(session.loggedIn ? "UID " + String(session.account?.mid ?? 0) : "登录后可同步历史与收藏")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        if !session.loggedIn {
                            Button("登录") { showLogin = true }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                        }
                    }
                    .padding(.vertical, 6)
                }

                Section {
                    Button { showHistory = true } label: {
                        Label("观看历史", systemImage: "clock.arrow.circlepath")
                    }
                    Button { showFavorites = true } label: {
                        Label("收藏夹", systemImage: "star")
                    }
                    Button { showMessages = true } label: {
                        Label("私信", systemImage: "envelope")
                    }
                    Button { showDownloads = true } label: {
                        Label("离线缓存", systemImage: "arrow.down.circle")
                    }
                    Button { showSettings = true } label: {
                        Label("设置", systemImage: "gearshape")
                    }
                }

                if session.loggedIn {
                    Section {
                        Button(role: .destructive) {
                            session.logout()
                        } label: {
                            Text("退出登录")
                        }
                    }
                }

                Section {
                    Text("Bilinano 1.0 · SwiftUI 原生实现")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("我的")
            .sheet(isPresented: $showLogin) {
                LoginView().environmentObject(session)
            }
            .sheet(isPresented: $showHistory) {
                HistoryView()
            }
            .sheet(isPresented: $showFavorites) {
                FavoritesView(mid: session.account?.mid ?? 0)
            }
            .sheet(isPresented: $showSettings) {
                SettingsView()
            }
            .sheet(isPresented: $showMessages) {
                MessageView().environmentObject(session)
            }
            .sheet(isPresented: $showDownloads) {
                DownloadView()
            }
        }
    }
}

final class HistoryModel: ObservableObject {
    @Published var items: [VideoSummary] = []
    @Published var loading = false
    @Published var message: String?

    func load() async {
        await MainActor.run {
            self.loading = true
            self.message = nil
        }
        do {
            let list = try await BiliAPI.shared.history()
            await MainActor.run {
                self.items = list
                self.loading = false
                if list.isEmpty { self.message = "暂无历史记录" }
            }
        } catch {
            await MainActor.run {
                self.loading = false
                self.message = error.localizedDescription
            }
        }
    }
}

struct HistoryView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var model = HistoryModel()

    var body: some View {
        NavigationStack {
            List(model.items) { item in
                SearchRow(item: item)
            }
            .listStyle(.plain)
            .navigationTitle("观看历史")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("关闭") { dismiss() }
                }
            }
            .task { await model.load() }
            .overlay {
                if model.loading { ProgressView() }
                if let message = model.message {
                    Text(message).font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
    }
}

final class FavoriteModel: ObservableObject {
    @Published var folders: [FavFolder] = []
    @Published var loading = false
    @Published var message: String?

    func load(mid: Int64) async {
        guard mid > 0 else {
            await MainActor.run { self.message = "请先登录" }
            return
        }
        await MainActor.run {
            self.loading = true
            self.message = nil
        }
        do {
            let list = try await BiliAPI.shared.favorites(mid: mid)
            await MainActor.run {
                self.folders = list
                self.loading = false
                if list.isEmpty { self.message = "暂无收藏夹" }
            }
        } catch {
            await MainActor.run {
                self.loading = false
                self.message = error.localizedDescription
            }
        }
    }
}

struct FavoritesView: View {
    let mid: Int64
    @Environment(\.dismiss) private var dismiss
    @StateObject private var model = FavoriteModel()

    var body: some View {
        NavigationStack {
            List(model.folders) { folder in
                NavigationLink {
                    FavDetailView(folder: folder)
                } label: {
                    HStack {
                        Image(systemName: "folder")
                            .foregroundStyle(Theme.pink)
                        Text(folder.title)
                        Spacer()
                        Text(String(folder.media_count ?? 0))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("收藏夹")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("关闭") { dismiss() }
                }
            }
            .task { await model.load(mid: mid) }
            .overlay {
                if model.loading { ProgressView() }
                if let message = model.message {
                    Text(message).font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
    }
}
