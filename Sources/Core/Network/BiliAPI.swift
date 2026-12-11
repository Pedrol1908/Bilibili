import Foundation

final class BiliAPI {
    static let shared = BiliAPI()

    let client = BiliClient.shared
    private(set) var wbiKeys: (img: String, sub: String)?

    private init() {}

    private struct FeedBox: Decodable {
        let item: [VideoSummary]?
        let list: [VideoSummary]?
    }

    func ensureBuvid() async {
        if CookieStore.shared.header.contains("buvid3") { return }
        struct Spi: Decodable {
            let b_3: String?
            let b_4: String?
        }
        if let spi: Spi = try? await client.get(API.web, "/x/frontend/finger/spi") {
            if let value = spi.b_3, !value.isEmpty { CookieStore.shared.set("buvid3", value) }
            if let value = spi.b_4, !value.isEmpty { CookieStore.shared.set("buvid4", value) }
        }
    }

    func refreshWBI() async {
        struct NavBox: Decodable {
            struct Wbi: Decodable {
                let img_url: String?
                let sub_url: String?
            }
            let wbi_img: Wbi?
        }
        if let nav: NavBox = try? await client.get(API.web, "/x/web-interface/nav", allow: [0, -101]) {
            if let img = nav.wbi_img?.img_url, let sub = nav.wbi_img?.sub_url {
                wbiKeys = Signer.wbiKeys(from: img, subURL: sub)
            }
        }
    }

    func nav() async throws -> Account {
        try await client.get(API.web, "/x/web-interface/nav", allow: [0, -101])
    }

    func recommend() async throws -> [VideoSummary] {
        let box: FeedBox = try await client.get(API.web, "/x/web-interface/index/top/feed/rcmd", [
            "ps": "20",
            "fresh_type": "3",
            "feed_version": "V8",
            "fresh_idx": "1",
            "fresh_idx_1h": "1"
        ])
        return (box.item ?? box.list ?? []).filter { !$0.bvid.isEmpty }
    }

    func popular(page: Int) async throws -> [VideoSummary] {
        let box: FeedBox = try await client.get(API.web, "/x/web-interface/popular", [
            "ps": "20",
            "pn": String(page)
        ])
        return (box.list ?? box.item ?? []).filter { !$0.bvid.isEmpty }
    }

    func ranking() async throws -> [VideoSummary] {
        let box: FeedBox = try await client.get(API.web, "/x/web-interface/ranking/v2", [
            "rid": "0",
            "type": "all"
        ])
        return (box.list ?? box.item ?? []).filter { !$0.bvid.isEmpty }
    }

    func video(bvid: String) async throws -> VideoDetail {
        try await client.get(API.web, "/x/web-interface/view", ["bvid": bvid])
    }

    func playURL(bvid: String, cid: Int64, qn: Int) async throws -> PlayInfo {
        try await client.get(API.web, "/x/player/playurl", [
            "bvid": bvid,
            "cid": String(cid),
            "qn": String(qn),
            "fnval": "4048",
            "fnver": "0",
            "fourk": "1",
            "platform": "html5",
            "high_quality": "1"
        ])
    }

    func danmaku(cid: Int64, aid: Int64) async -> [Danmaku] {
        var all: [Danmaku] = []
        await withTaskGroup(of: [Danmaku].self) { group in
            for index in 1...6 {
                group.addTask {
                    let params = [
                        "type": "1",
                        "oid": String(cid),
                        "pid": String(aid),
                        "segment_index": String(index)
                    ]
                    guard let data = try? await BiliClient.shared.raw(API.web, "/x/v2/dm/web/seg.so", params) else {
                        return []
                    }
                    return DanmakuDecoder.decode(data)
                }
            }
            for await part in group {
                all.append(contentsOf: part)
            }
        }
        return all.sorted { $0.progress < $1.progress }
    }

    func search(_ keyword: String, page: Int = 1) async throws -> [VideoSummary] {
        if wbiKeys == nil { await refreshWBI() }
        struct Box: Decodable {
            let result: [SearchRaw]?
        }
        let box: Box = try await client.get(API.web, "/x/web-interface/wbi/search/type", [
            "search_type": "video",
            "keyword": keyword,
            "page": String(page),
            "page_size": "20"
        ], wbi: true, keys: wbiKeys)
        return (box.result ?? []).compactMap { $0.summary }
    }

    func seasons(page: Int = 1) async throws -> [Season] {
        struct Box: Decodable {
            let list: [Season]?
        }
        let box: Box = try await client.get(API.web, "/pgc/season/index/result", [
            "season_type": "1",
            "type": "1",
            "page": String(page),
            "pagesize": "20",
            "is_finish": "-1",
            "st": "1",
            "sort": "0"
        ])
        return box.list ?? []
    }

    func history() async throws -> [VideoSummary] {
        struct Box: Decodable {
            struct Row: Decodable {
                struct Inner: Decodable {
                    let bvid: String?
                    let cid: Int64?
                    let oid: Int64?
                }
                let title: String?
                let cover: String?
                let history: Inner?
            }
            let list: [Row]?
        }
        let box: Box = try await client.get(API.web, "/x/web-interface/history/cursor", [
            "max": "0",
            "view_at": "0",
            "business": "",
            "ps": "30"
        ])
        return (box.list ?? []).compactMap { row in
            guard let inner = row.history, let bvid = inner.bvid, !bvid.isEmpty else { return nil }
            return VideoSummary(
                bvid: bvid,
                cid: inner.cid,
                pic: row.cover ?? "",
                title: row.title ?? "",
                duration: 0,
                pubdate: nil,
                owner: nil,
                stat: nil
            )
        }
    }

    func favorites(mid: Int64) async throws -> [FavFolder] {
        struct Box: Decodable {
            let list: [FavFolder]?
        }
        let box: Box = try await client.get(API.web, "/x/v3/fav/folder/created/list-all", [
            "up_mid": String(mid)
        ])
        return box.list ?? []
    }

    func dynamic(uid: Int64) async throws -> [DynamicItem] {
        struct Box: Decodable {
            struct Desc: Decodable {
                let timestamp: Int?
                let type: Int?
                let rid: Int64?
            }
            struct Card: Decodable {
                let desc: Desc?
                let card: String?
            }
            let cards: [Card]?
        }
        let box: Box = try await client.get(API.vc, "/dynamic_svr/v1/dynamic_svr/space_history", [
            "host_uid": String(uid),
            "offset_dynamic_id": "0",
            "need_top": "0"
        ])
        var items: [DynamicItem] = []
        for (index, card) in (box.cards ?? []).enumerated() {
            var text = ""
            var image: String?
            if let raw = card.card, let data = raw.data(using: .utf8) {
                if let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                    if let item = object["item"] as? [String: Any] {
                        text = item["content"] as? String ?? item["description"] as? String ?? ""
                        if let pictures = item["pictures"] as? [[String: Any]], let first = pictures.first {
                            image = first["img_src"] as? String
                        }
                    }
                    if text.isEmpty {
                        text = object["title"] as? String ?? object["description"] as? String ?? ""
                        if let pic = object["pic"] as? String { image = pic }
                    }
                }
            }
            guard !text.isEmpty || image != nil else { continue }
            items.append(DynamicItem(
                id: String(index) + "-" + String(card.desc?.timestamp ?? 0),
                text: text,
                timestamp: card.desc?.timestamp ?? 0,
                image: image
            ))
        }
        return items
    }

    func qrGenerate() async throws -> QRLogin {
        try await client.get(API.passport, "/x/passport-login/web/qrcode/generate")
    }

    func qrPoll(key: String) async throws -> QRState {
        try await client.get(API.passport, "/x/passport-login/web/qrcode/poll", [
            "qrcode_key": key
        ])
    }
}

struct VideoComment: Decodable, Identifiable {
    struct Member: Decodable { let uname: String }
    struct Content: Decodable { let message: String }
    let rpid: Int64
    let member: Member
    let content: Content
    var id: Int64 { rpid }
}

extension BiliAPI {
    func relatedVideos(bvid: String) async throws -> [VideoSummary] {
        let rows: [VideoSummary] = try await client.get(API.web, "/x/web-interface/archive/related", ["bvid": bvid])
        var seen: Set<String> = [bvid, ""]
        return rows.filter { seen.insert($0.bvid).inserted }
    }

    func hotComments(aid: Int64) async throws -> [VideoComment] {
        struct Page: Decodable { let replies: [VideoComment]? }
        let page: Page = try await client.get(API.web, "/x/v2/reply", [
            "type": "1", "oid": String(aid), "sort": "2", "pn": "1", "ps": "20"
        ])
        return page.replies ?? []
    }
}
