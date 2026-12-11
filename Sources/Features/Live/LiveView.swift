import SwiftUI

final class LiveModel: ObservableObject {
    @Published var rooms: [LiveRoom] = []
    @Published var loading = false
    @Published var message: String?

    func load() async {
        await MainActor.run {
            self.loading = true
            self.message = nil
        }
        do {
            let list = try await BiliAPI.shared.liveList()
            await MainActor.run {
                self.rooms = list
                self.loading = false
                if list.isEmpty { self.message = "暂无直播" }
            }
        } catch {
            await MainActor.run {
                self.loading = false
                self.message = error.localizedDescription
            }
        }
    }
}

struct LiveView: View {
    @StateObject private var model = LiveModel()
    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 16) {
                    ForEach(model.rooms) { room in
                        NavigationLink {
                            LiveRoomView(room: room)
                        } label: {
                            LiveCard(room: room)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(12)
                if model.loading { ProgressView().padding() }
                if let message = model.message {
                    Text(message).font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("直播")
            .task { if model.rooms.isEmpty { await model.load() } }
            .refreshable { await model.load() }
        }
    }
}

struct LiveCard: View {
    let room: LiveRoom

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .topLeading) {
                RemoteImage(url: room.cover ?? "")
                    .frame(height: 110)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                HStack(spacing: 4) {
                    Image(systemName: "dot.radiowaves.left.and.right")
                    Text(room.onlineText)
                }
                .font(.caption2)
                .foregroundStyle(.white)
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(Theme.pink.opacity(0.9), in: Capsule())
                .padding(6)
            }
            Text(room.title)
                .font(.caption)
                .lineLimit(2)
            Text(room.uname ?? "")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }
}
