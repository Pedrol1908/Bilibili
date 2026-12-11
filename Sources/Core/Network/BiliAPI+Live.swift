import Foundation

struct LiveRoom: Identifiable, Decodable, Hashable {
    let roomid: Int64
    let title: String
    let uname: String?
    let cover: String?
    let online: Int?
    let area_name: String?

    var id: Int64 { roomid }

    var onlineText: String {
        let value = online ?? 0
        if value >= 10000 { return String(format: "%.1f万", Double(value) / 10000.0) }
        return String(value)
    }
}

struct LivePlayInfo: Decodable {
    let playurl_info: PlayURLInfo?

    struct PlayURLInfo: Decodable {
        let playurl: PlayURL?
    }

    struct PlayURL: Decodable {
        let stream: [Stream]?
    }

    struct Stream: Decodable {
        let protocol_name: String?
        let format: [Format]?
    }

    struct Format: Decodable {
        let format_name: String?
        let codec: [Codec]?
    }

    struct Codec: Decodable {
        let codec_name: String?
        let current_qn: Int?
        let base_url: String?
        let url_info: [URLInfo]?
    }

    struct URLInfo: Decodable {
        let host: String?
        let extra: String?
    }
}

struct LiveRoomInfo: Decodable {
    let room_id: Int64?
    let title: String?
    let online: Int?
    let uid: Int64?
}

struct LiveDanmuInfo: Decodable {
    let token: String?
    let host_list: [Host]?

    struct Host: Decodable {
        let host: String?
        let wss_port: Int?
        let ws_port: Int?
    }
}

extension BiliAPI {
    func liveList(page: Int = 1) async throws -> [LiveRoom] {
        struct Box: Decodable {
            let list: [LiveRoom]?
        }
        let box: Box = try await client.get("https://api.live.bilibili.com", "/xlive/web-interface/v1/second/getList", [
            "platform": "web",
            "parent_area_id": "0",
            "area_id": "0",
            "sort_type": "online",
            "page": String(page)
        ])
        return (box.list ?? []).filter { $0.roomid > 0 }
    }

    func liveRoomInfo(roomId: Int64) async throws -> LiveRoomInfo {
        try await client.get("https://api.live.bilibili.com", "/room/v1/Room/get_info", [
            "room_id": String(roomId)
        ])
    }

    func livePlayURL(roomId: Int64) async throws -> URL? {
        let info: LivePlayInfo = try await client.get("https://api.live.bilibili.com", "/xlive/web-room/v2/index/getRoomPlayInfo", [
            "room_id": String(roomId),
            "protocol": "0,1",
            "format": "0,1,2",
            "codec": "0",
            "qn": "10000",
            "platform": "web",
            "ptype": "8",
            "dolby": "5",
            "panorama": "1"
        ])
        guard let streams = info.playurl_info?.playurl?.stream else { return nil }
        for stream in streams where stream.protocol_name == "http_hls" {
            for format in stream.format ?? [] {
                for codec in format.codec ?? [] {
                    guard let path = codec.base_url, !path.isEmpty else { continue }
                    for server in codec.url_info ?? [] {
                        guard let host = server.host,
                              let url = URL(string: host + path + (server.extra ?? "")),
                              url.scheme == "https" || url.scheme == "http" else { continue }
                        return url
                    }
                }
            }
        }
        return nil
    }

    func liveDanmuInfo(roomId: Int64) async throws -> LiveDanmuInfo {
        try await client.get("https://api.live.bilibili.com", "/xlive/web-room/v1/index/getDanmuInfo", [
            "id": String(roomId),
            "type": "0"
        ])
    }
}
