import Foundation
import CryptoKit

enum Signer {
    static let appKey = "1d8b6e7d45233436"
    static let appSec = "560c52ccd288fed045859ed18bffd973"

    private static let mixinTab: [Int] = [
        46, 47, 18, 2, 53, 8, 23, 32, 15, 50, 10, 31, 58, 3, 45, 35,
        27, 43, 5, 49, 33, 9, 42, 19, 29, 28, 14, 39, 12, 38, 41, 13,
        37, 48, 7, 16, 24, 55, 40, 61, 26, 17, 0, 1, 60, 51, 30, 4,
        22, 25, 54, 21, 56, 59, 6, 63, 57, 62, 11, 36, 20, 34, 44, 52
    ]

    static func md5(_ text: String) -> String {
        let digest = Insecure.MD5.hash(data: Data(text.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    static func percentEncode(_ value: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }

    static func encodedQuery(_ params: [String: String]) -> String {
        params.keys.sorted().map { key in
            key + "=" + percentEncode(params[key] ?? "")
        }.joined(separator: "&")
    }

    static func mixinKey(imgKey: String, subKey: String) -> String {
        let raw = Array(imgKey + subKey)
        var out = ""
        for index in mixinTab where index < raw.count {
            out.append(raw[index])
        }
        return String(out.prefix(32))
    }

    static func wbiKeys(from imgURL: String, subURL: String) -> (img: String, sub: String)? {
        func tail(_ value: String) -> String {
            let last = value.split(separator: "/").last.map(String.init) ?? value
            return last.split(separator: ".").first.map(String.init) ?? last
        }
        let img = tail(imgURL)
        let sub = tail(subURL)
        if img.isEmpty || sub.isEmpty { return nil }
        return (img, sub)
    }
}
