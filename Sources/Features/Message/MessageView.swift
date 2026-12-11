import SwiftUI

final class MessageModel: ObservableObject {
    @Published var sessions: [IMSession] = []
    @Published var names: [Int64: String] = [:]
    @Published var faces: [Int64: String] = [:]
    @Published var loading = false
    @Published var message: String?

    func load() async {
        await MainActor.run {
            self.loading = true
            self.message = nil
        }
        do {
            let list = try await BiliAPI.shared.imSessions()
            await MainActor.run {
                self.sessions = list
                self.loading = false
                if list.isEmpty { self.message = "暂无私信" }
            }
            for session in list.prefix(12) {
                guard let card = try? await BiliAPI.shared.userCard(mid: session.talker_id) else { continue }
                await MainActor.run {
                    if let name = card.card?.name { self.names[session.talker_id] = name }
                    if let face = card.card?.face { self.faces[session.talker_id] = face }
                }
            }
        } catch {
            await MainActor.run {
                self.loading = false
                self.message = error.localizedDescription
            }
        }
    }
}

struct MessageView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var session: AppSession
    @StateObject private var model = MessageModel()

    var body: some View {
        NavigationStack {
            Group {
                if !session.loggedIn {
                    VStack(spacing: 12) {
                        Image(systemName: "envelope")
                            .font(.system(size: 40))
                            .foregroundStyle(.secondary)
                        Text("登录后查看私信").foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List(model.sessions) { item in
                        NavigationLink {
                            ChatView(peer: item, name: model.names[item.talker_id] ?? "UID " + String(item.talker_id))
                        } label: {
                            HStack(spacing: 10) {
                                RemoteImage(url: model.faces[item.talker_id] ?? "")
                                    .frame(width: 40, height: 40)
                                    .clipShape(Circle())
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(model.names[item.talker_id] ?? "UID " + String(item.talker_id))
                                        .font(.subheadline)
                                    Text(item.preview)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                                if let unread = item.unread_count, unread > 0 {
                                    Text(String(unread))
                                        .font(.caption2)
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Theme.pink, in: Capsule())
                                }
                            }
                        }
                    }
                    .listStyle(.plain)
                    .refreshable { await model.load() }
                }
            }
            .navigationTitle("私信")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("关闭") { dismiss() }
                }
            }
            .task {
                if session.loggedIn && model.sessions.isEmpty { await model.load() }
            }
            .overlay {
                if model.loading { ProgressView() }
                if let message = model.message {
                    Text(message).font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
    }
}

final class ChatModel: ObservableObject {
    @Published var messages: [IMMessage] = []
    @Published var message: String?

    private var talker: Int64 = 0

    func load(talker: Int64) async {
        self.talker = talker
        do {
            let list = try await BiliAPI.shared.imMessages(talker: talker)
            await MainActor.run { self.messages = list }
        } catch {
            await MainActor.run { self.message = error.localizedDescription }
        }
    }

    func send(_ text: String) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, talker > 0 else { return }
        do {
            try await BiliAPI.shared.sendMessage(to: talker, text: trimmed)
            await load(talker: talker)
        } catch {
            await MainActor.run { self.message = error.localizedDescription }
        }
    }
}

struct ChatView: View {
    let peer: IMSession
    let name: String
    @StateObject private var model = ChatModel()
    @State private var draft = ""

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        ForEach(model.messages) { item in
                            bubble(item).id(item.id)
                        }
                    }
                    .padding(12)
                }
                .onChange(of: model.messages.count) { _, _ in
                    if let last = model.messages.last {
                        withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
                    }
                }
            }

            HStack(spacing: 8) {
                TextField("发消息", text: $draft)
                    .textFieldStyle(.roundedBorder)
                Button("发送") {
                    let text = draft
                    draft = ""
                    Task { await model.send(text) }
                }
                .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(10)
        }
        .navigationTitle(name)
        .navigationBarTitleDisplayMode(.inline)
        .task { await model.load(talker: peer.talker_id) }
    }

    private func bubble(_ item: IMMessage) -> some View {
        let mine = (item.sender_uid ?? 0) == CookieStore.shared.mid
        return HStack {
            if mine { Spacer(minLength: 40) }
            Text(item.text)
                .font(.subheadline)
                .padding(10)
                .background(mine ? Theme.pink : Color(uiColor: .secondarySystemBackground))
                .foregroundStyle(mine ? Color.white : Color.primary)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            if !mine { Spacer(minLength: 40) }
        }
    }
}
