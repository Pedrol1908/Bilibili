import SwiftUI

final class DynamicModel: ObservableObject {
    @Published var items: [DynamicItem] = []
    @Published var loading = false
    @Published var message: String?

    func load(uid: Int64) async {
        guard uid > 0 else {
            await MainActor.run {
                self.items = []
                self.message = "登录后查看动态"
            }
            return
        }
        await MainActor.run {
            self.loading = true
            self.message = nil
        }
        do {
            let list = try await BiliAPI.shared.dynamic(uid: uid)
            await MainActor.run {
                self.items = list
                self.loading = false
                if list.isEmpty { self.message = "暂无动态" }
            }
        } catch {
            await MainActor.run {
                self.loading = false
                self.message = error.localizedDescription
            }
        }
    }
}

struct DynamicView: View {
    @EnvironmentObject private var session: AppSession
    @StateObject private var model = DynamicModel()
    @State private var showLogin = false

    var body: some View {
        NavigationStack {
            Group {
                if !session.loggedIn {
                    VStack(spacing: 14) {
                        Image(systemName: "person.crop.circle")
                            .font(.system(size: 44))
                            .foregroundStyle(.secondary)
                        Text("登录后查看关注动态")
                            .foregroundStyle(.secondary)
                        Button("扫码登录") { showLogin = true }
                            .buttonStyle(.borderedProminent)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List(model.items) { item in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(item.timeText)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            Text(item.text)
                                .font(.subheadline)
                                .lineLimit(6)
                            if let image = item.image, !image.isEmpty {
                                RemoteImage(url: image)
                                    .frame(height: 160)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                        }
                        .padding(.vertical, 6)
                    }
                    .listStyle(.plain)
                    .refreshable { await model.load(uid: session.account?.mid ?? 0) }
                }
            }
            .navigationTitle("动态")
            .toolbar {
                if session.loggedIn {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            Task { await model.load(uid: session.account?.mid ?? 0) }
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                    }
                }
            }
            .sheet(isPresented: $showLogin) {
                LoginView()
                    .environmentObject(session)
            }
            .task {
                if session.loggedIn && model.items.isEmpty {
                    await model.load(uid: session.account?.mid ?? 0)
                }
            }
            .onChange(of: session.loggedIn) { _, value in
                if value {
                    Task { await model.load(uid: session.account?.mid ?? 0) }
                }
            }
        }
    }
}
