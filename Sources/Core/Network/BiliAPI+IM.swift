import Foundation

struct IMSession: Identifiable, Decodable {
    let talker_id: Int64
    let unread_count: Int?
    let last_msg: Last?

    struct Last: Decodable {
        let timestamp: Int?
        let content: String?
    }

    var id: Int64 { talker_id }

    var preview: String {
        guard let raw = last_msg?.content, let data = raw.data(using: .utf8) else { return "" }
        if let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let text = object["content"] as? String {
            return text
        }
        return raw
    }
}

struct IMMessage: Identifiable, Decodable {
    let msg_key: Int64?
    let sender_uid: Int64?
    let content: String?
    let timestamp: Int?
    let msg_type: Int?

    var id: Int64 { msg_key ?? Int64(timestamp ?? 0) }

    var text: String {
        guard let raw = content, let data = raw.data(using: .utf8) else { return "" }
        if let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let text = object["content"] as? String {
            return text
        }
        return raw
    }
}

struct UserCard: Decodable {
    struct Card: Decodable {
        let name: String?
        let face: String?
    }
    let card: Card?
}

extension BiliAPI {
    func imSessions() async throws -> [IMSession] {
        struct Box: Decodable {
            let session_list: [IMSession]?
        }
        let box: Box = try await client.get(API.vc, "/session_svr/v1/session_svr/get_sessions", [
            "session_type": "1",
            "group_id": "0",
            "build": "0",
            "mobi_app": "web"
        ])
        return (box.session_list ?? []).sorted { ($0.last_msg?.timestamp ?? 0) > ($1.last_msg?.timestamp ?? 0) }
    }

    func imMessages(talker: Int64) async throws -> [IMMessage] {
        struct Box: Decodable {
            let messages: [IMMessage]?
        }
        let box: Box = try await client.get(API.vc, "/svr_sync/v1/svr_sync/fetch_session_msgs", [
            "talker_id": String(talker),
            "session_type": "1",
            "size": "50",
            "build": "0",
            "mobi_app": "web"
        ])
        return (box.messages ?? []).sorted { ($0.timestamp ?? 0) < ($1.timestamp ?? 0) }
    }

    func sendMessage(to uid: Int64, text: String) async throws {
        let payload = ["content": text]
        let body = (try? JSONSerialization.data(withJSONObject: payload)) ?? Data()
        let encoded = String(data: body, encoding: .utf8) ?? "{}"
        let fields = [
            "msg[sender_uid]": String(CookieStore.shared.mid),
            "msg[receiver_id]": String(uid),
            "msg[receiver_type]": "1",
            "msg[msg_type]": "1",
            "msg[content]": encoded,
            "csrf": CookieStore.shared.csrf,
            "csrf_token": CookieStore.shared.csrf
        ]
        struct Ack: Decodable {
            let msg_key: Int64?
        }
        let _: Ack = try await client.postJSON(API.vc, "/web_im/v1/web_im/send_msg", fields)
    }

    func userCard(mid: Int64) async throws -> UserCard {
        try await client.get(API.web, "/x/web-interface/card", ["mid": String(mid)])
    }
}
