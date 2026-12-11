import Foundation

struct APIError: LocalizedError {
    let code: Int
    let message: String
    var errorDescription: String? { "[" + String(code) + "] " + message }
}

struct Envelope<T: Decodable>: Decodable {
    let code: Int?
    let message: String?
    let data: T?
}

final class BiliClient {
    static let shared = BiliClient()

    static let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"

    private let session: URLSession
    private let decoder = JSONDecoder()

    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 30
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        session = URLSession(configuration: config)
    }

    func raw(
        _ base: String,
        _ path: String,
        _ params: [String: String] = [:],
        sign: Bool = false,
        wbi: Bool = false,
        wbiKeys: (img: String, sub: String)? = nil
    ) async throws -> Data {
        var query = params
        if sign {
            query["appkey"] = Signer.appKey
            query["ts"] = String(Int(Date().timeIntervalSince1970))
            query["sign"] = Signer.md5(Signer.encodedQuery(query) + Signer.appSec)
        }
        if wbi, let keys = wbiKeys {
            query["wts"] = String(Int(Date().timeIntervalSince1970))
            var filtered: [String: String] = [:]
            for (key, value) in query {
                filtered[key] = value.filter { !"!'()*".contains($0) }
            }
            let mixin = Signer.mixinKey(imgKey: keys.img, subKey: keys.sub)
            filtered["w_rid"] = Signer.md5(Signer.encodedQuery(filtered) + mixin)
            query = filtered
        }
        let full = base + path + "?" + Signer.encodedQuery(query)
        guard let url = URL(string: full) else {
            throw APIError(code: -1, message: "URL 无效")
        }
        var request = URLRequest(url: url)
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("https://www.bilibili.com/", forHTTPHeaderField: "Referer")
        request.setValue("zh-CN,zh;q=0.9", forHTTPHeaderField: "Accept-Language")
        let cookie = CookieStore.shared.header
        if !cookie.isEmpty {
            request.setValue(cookie, forHTTPHeaderField: "Cookie")
        }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw APIError(code: -2, message: "无 HTTP 响应")
        }
        if let headers = http.allHeaderFields as? [String: String], let setCookie = headers["Set-Cookie"] {
            CookieStore.shared.merge(raw: setCookie)
        }
        guard (200..<300).contains(http.statusCode) else {
            throw APIError(code: http.statusCode, message: "HTTP 状态异常")
        }
        return data
    }

    func post(_ base: String, _ path: String, _ fields: [String: String]) async throws -> Data {
        guard let url = URL(string: base + path) else {
            throw APIError(code: -1, message: "URL 无效")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("https://www.bilibili.com/", forHTTPHeaderField: "Referer")
        let cookie = CookieStore.shared.header
        if !cookie.isEmpty {
            request.setValue(cookie, forHTTPHeaderField: "Cookie")
        }
        request.httpBody = Signer.encodedQuery(fields).data(using: .utf8)
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw APIError(code: -2, message: "无 HTTP 响应")
        }
        guard (200..<300).contains(http.statusCode) else {
            throw APIError(code: http.statusCode, message: "HTTP 状态异常")
        }
        return data
    }

    func postJSON<T: Decodable>(_ base: String, _ path: String, _ fields: [String: String], allow: Set<Int> = [0]) async throws -> T {
        let data = try await post(base, path, fields)
        let envelope = try decoder.decode(Envelope<T>.self, from: data)
        let code = envelope.code ?? 0
        if !allow.contains(code) {
            throw APIError(code: code, message: envelope.message ?? "接口错误")
        }
        guard let payload = envelope.data else {
            throw APIError(code: code, message: envelope.message ?? "空数据")
        }
        return payload
    }

    func get<T: Decodable>(
        _ base: String,
        _ path: String,
        _ params: [String: String] = [:],
        sign: Bool = false,
        wbi: Bool = false,
        keys: (img: String, sub: String)? = nil,
        allow: Set<Int> = [0]
    ) async throws -> T {
        let data = try await raw(base, path, params, sign: sign, wbi: wbi, wbiKeys: keys)
        let envelope = try decoder.decode(Envelope<T>.self, from: data)
        let code = envelope.code ?? 0
        if !allow.contains(code) {
            throw APIError(code: code, message: envelope.message ?? "接口错误")
        }
        guard let payload = envelope.data else {
            throw APIError(code: code, message: envelope.message ?? "空数据")
        }
        return payload
    }
}
