import Foundation
import Security

final class CookieStore {
    static let shared = CookieStore()
    static let loginNames: Set<String> = ["SESSDATA", "bili_jct", "DedeUserID", "DedeUserID__ckMd5", "sid"]

    private let lock = NSLock()
    private let key: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: (Bundle.main.bundleIdentifier ?? "Bilinano") + ".session",
        kSecAttrAccount as String: "bilibili"
    ]
    private var map: [String: String] = [:]

    private init() {
        var query = key
        query[kSecReturnData as String] = true
        var value: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &value)
        if status == errSecSuccess, let data = value as? Data,
           let saved = try? JSONDecoder().decode([String: String].self, from: data) {
            map = saved
        } else if status == errSecItemNotFound,
                  let old = UserDefaults.standard.dictionary(forKey: "bili.cookies") as? [String: String] {
            map = old
            if persist(old) { UserDefaults.standard.removeObject(forKey: "bili.cookies") }
        }
    }

    var header: String { lock.withLock { map.map { $0.key + "=" + $0.value }.sorted().joined(separator: "; ") } }
    var isLoggedIn: Bool { lock.withLock { !(map["SESSDATA"] ?? "").isEmpty } }
    var csrf: String { lock.withLock { map["bili_jct"] ?? "" } }
    var mid: Int64 { lock.withLock { Int64(map["DedeUserID"] ?? "") ?? 0 } }

    func mergeResponseCookies(_ cookies: [HTTPCookie]) {
        let updates = cookies.filter { !Self.loginNames.contains($0.name) && !$0.value.isEmpty }
        guard !updates.isEmpty else { return }
        lock.withLock {
            for cookie in updates { map[cookie.name] = cookie.value }
            _ = persist(map)
        }
    }

    func replaceLogin(_ cookies: [String: String]) throws {
        guard let session = cookies["SESSDATA"], !session.isEmpty else {
            throw APIError(code: -1, message: "尚未完成登录")
        }
        try lock.withLock {
            var next = map.filter { !Self.loginNames.contains($0.key) }
            next.merge(cookies.filter { Self.loginNames.contains($0.key) }) { _, new in new }
            guard persist(next) else { throw APIError(code: -1, message: "无法保存登录状态，请解锁设备后重试") }
            map = next
        }
    }

    func set(_ name: String, _ value: String) {
        lock.withLock {
            map[name] = value
            _ = persist(map)
        }
    }

    func clear() {
        lock.withLock {
            map = [:]
            SecItemDelete(key as CFDictionary)
            UserDefaults.standard.removeObject(forKey: "bili.cookies")
        }
    }

    private func persist(_ values: [String: String]) -> Bool {
        guard let data = try? JSONEncoder().encode(values) else { return false }
        let attributes: [String: Any] = [kSecValueData as String: data]
        let status = SecItemUpdate(key as CFDictionary, attributes as CFDictionary)
        if status != errSecItemNotFound { return status == errSecSuccess }
        var newItem = key
        newItem[kSecValueData as String] = data
        newItem[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(newItem as CFDictionary, nil) == errSecSuccess
    }
}
