import Foundation

final class CookieStore {
    static let shared = CookieStore()

    private let storageKey = "bili.cookies"
    private let ignored: Set<String> = ["path", "domain", "expires", "max-age", "secure", "httponly", "samesite", "version", "comment"]

    private var map: [String: String]

    private init() {
        map = UserDefaults.standard.dictionary(forKey: storageKey) as? [String: String] ?? [:]
    }

    var header: String {
        map.keys.sorted().map { $0 + "=" + (map[$0] ?? "") }.joined(separator: "; ")
    }

    var isLoggedIn: Bool {
        if let value = map["SESSDATA"], !value.isEmpty { return true }
        return false
    }

    var csrf: String { map["bili_jct"] ?? "" }

    var mid: Int64 { Int64(map["DedeUserID"] ?? "") ?? 0 }

    func merge(raw: String) {
        let pairs = raw.split(separator: ";")
        for pair in pairs {
            let trimmed = pair.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let eq = trimmed.firstIndex(of: "=") else { continue }
            let name = String(trimmed[trimmed.startIndex..<eq]).trimmingCharacters(in: .whitespaces)
            let value = String(trimmed[trimmed.index(after: eq)...]).trimmingCharacters(in: .whitespaces)
            if name.isEmpty || value.isEmpty { continue }
            if ignored.contains(name.lowercased()) { continue }
            map[name] = value
        }
        persist()
    }

    func merge(url: URL) {
        guard let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems else { return }
        for item in items where item.value != nil {
            map[item.name] = item.value
        }
        persist()
    }

    func set(_ name: String, _ value: String) {
        map[name] = value
        persist()
    }

    func clear() {
        map = [:]
        persist()
    }

    private func persist() {
        UserDefaults.standard.set(map, forKey: storageKey)
    }
}
