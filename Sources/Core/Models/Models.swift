import Foundation

enum API {
    static let web = "https://api.bilibili.com"
    static let app = "https://app.bilibili.com"
    static let passport = "https://passport.bilibili.com"
    static let vc = "https://api.vc.bilibili.com"
}

struct VideoSummary: Identifiable, Hashable, Decodable {
    let bvid: String
    let cid: Int64?
    let pic: String
    let title: String
    let duration: Int
    let pubdate: Int?
    let owner: Owner?
    let stat: Stat?

    var id: String { bvid }

    struct Owner: Hashable, Decodable {
        let mid: Int64?
        let name: String?
        let face: String?
    }

    struct Stat: Hashable, Decodable {
        let view: Int?
        let danmaku: Int?
        let like: Int?
    }

    enum CodingKeys: String, CodingKey {
        case bvid, cid, pic, title, duration, pubdate, owner, stat, id
    }

    init(bvid: String, cid: Int64?, pic: String, title: String, duration: Int, pubdate: Int?, owner: Owner?, stat: Stat?) {
        self.bvid = bvid
        self.cid = cid
        self.pic = pic
        self.title = title
        self.duration = duration
        self.pubdate = pubdate
        self.owner = owner
        self.stat = stat
    }

    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        let direct = (try? box.decode(String.self, forKey: .bvid)) ?? nil
        let fallback = (try? box.decode(String.self, forKey: .id)) ?? nil
        bvid = direct ?? fallback ?? ""
        cid = (try? box.decode(Int64.self, forKey: .cid)) ?? nil
        pic = (try? box.decode(String.self, forKey: .pic)) ?? ""
        title = (try? box.decode(String.self, forKey: .title)) ?? ""
        duration = (try? box.decode(Int.self, forKey: .duration)) ?? 0
        pubdate = (try? box.decode(Int.self, forKey: .pubdate)) ?? nil
        owner = (try? box.decode(Owner.self, forKey: .owner)) ?? nil
        stat = (try? box.decode(Stat.self, forKey: .stat)) ?? nil
    }

    var durationText: String {
        VideoSummary.text(seconds: duration)
    }

    var viewText: String {
        let value = stat?.view ?? 0
        if value >= 100000000 { return String(format: "%.1f亿", Double(value) / 100000000.0) }
        if value >= 10000 { return String(format: "%.1f万", Double(value) / 10000.0) }
        return String(value)
    }

    static func text(seconds: Int) -> String {
        let hours = seconds / 3600
        let minutes = (seconds % 3600) / 60
        let secs = seconds % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%02d:%02d", minutes, secs)
    }

    static func seconds(from text: String?) -> Int {
        guard let text, !text.isEmpty else { return 0 }
        let parts = text.split(separator: ":").compactMap { Int($0) }
        if parts.count == 3 { return parts[0] * 3600 + parts[1] * 60 + parts[2] }
        if parts.count == 2 { return parts[0] * 60 + parts[1] }
        return parts.first ?? 0
    }
}

struct VideoDetail: Decodable {
    let bvid: String
    let aid: Int64
    let cid: Int64
    let title: String
    let desc: String?
    let pic: String
    let duration: Int
    let pubdate: Int?
    let owner: VideoSummary.Owner?
    let stat: VideoSummary.Stat?
    let pages: [Page]?

    struct Page: Decodable, Identifiable, Hashable {
        let cid: Int64
        let page: Int
        let part: String
        let duration: Int
        var id: Int64 { cid }
    }
}

struct PlayInfo: Decodable {
    let quality: Int?
    let accept_quality: [Int]?
    let accept_description: [String]?
    let dash: Dash?
    let durl: [Durl]?

    struct Dash: Decodable {
        let duration: Int?
        let video: [Stream]?
        let audio: [Stream]?
    }

    struct Stream: Decodable, Identifiable {
        let id: Int
        let baseUrl: String
        let bandwidth: Int?
        let codecid: Int?
        let width: Int?
        let height: Int?

        enum CodingKeys: String, CodingKey {
            case id, baseUrl, base_url, bandwidth, codecid, width, height
        }

        init(from decoder: Decoder) throws {
            let box = try decoder.container(keyedBy: CodingKeys.self)
            id = (try? box.decode(Int.self, forKey: .id)) ?? 0
            let camel = (try? box.decode(String.self, forKey: .baseUrl)) ?? nil
            let snake = (try? box.decode(String.self, forKey: .base_url)) ?? nil
            baseUrl = camel ?? snake ?? ""
            bandwidth = (try? box.decode(Int.self, forKey: .bandwidth)) ?? nil
            codecid = (try? box.decode(Int.self, forKey: .codecid)) ?? nil
            width = (try? box.decode(Int.self, forKey: .width)) ?? nil
            height = (try? box.decode(Int.self, forKey: .height)) ?? nil
        }
    }

    struct Durl: Decodable {
        let url: String
        let length: Int?
        let size: Int?
    }
}

struct Account: Decodable {
    let isLogin: Bool?
    let uname: String?
    let face: String?
    let mid: Int64?
    let money: Double?
    let level_info: Level?

    struct Level: Decodable {
        let current_level: Int?
    }

    var name: String { uname ?? "未登录" }
}

struct Season: Identifiable, Decodable, Hashable {
    let season_id: Int64
    let title: String
    let cover: String
    let index_show: String?
    let badge: String?
    let order: String?

    var id: Int64 { season_id }
}

struct SearchRaw: Decodable {
    let bvid: String?
    let pic: String?
    let title: String?
    let author: String?
    let duration: String?
    let play: Int?

    var summary: VideoSummary? {
        guard let bvid, !bvid.isEmpty else { return nil }
        let owner = VideoSummary.Owner(mid: nil, name: author, face: nil)
        let stat = VideoSummary.Stat(view: play, danmaku: nil, like: nil)
        return VideoSummary(
            bvid: bvid,
            cid: nil,
            pic: pic ?? "",
            title: (title ?? "").strippingTags,
            duration: VideoSummary.seconds(from: duration),
            pubdate: nil,
            owner: owner,
            stat: stat
        )
    }
}

struct FavFolder: Identifiable, Decodable, Hashable {
    let id: Int64
    let title: String
    let media_count: Int?
}

struct DynamicItem: Identifiable, Hashable {
    let id: String
    let text: String
    let timestamp: Int
    let image: String?

    var timeText: String {
        let date = Date(timeIntervalSince1970: TimeInterval(timestamp))
        let formatter = DateFormatter()
        formatter.dateFormat = "MM-dd HH:mm"
        return formatter.string(from: date)
    }
}

struct QRLogin: Decodable {
    let url: String
    let qrcode_key: String
}

struct QRState: Decodable {
    var loginCookies: [String: String] = [:]
    enum CodingKeys: String, CodingKey { case url, code, message }
    let url: String?
    let code: Int?
    let message: String?
}

extension String {
    var strippingTags: String {
        var out = ""
        var inside = false
        for character in self {
            if character == "<" { inside = true; continue }
            if character == ">" { inside = false; continue }
            if !inside { out.append(character) }
        }
        return out.replacingOccurrences(of: "&amp;", with: "&")
    }
}
