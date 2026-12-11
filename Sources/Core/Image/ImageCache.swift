import SwiftUI
import UIKit

final class ImageCache {
    static let shared = ImageCache()

    private let memory = NSCache<NSString, UIImage>()
    private let folder: URL

    private init() {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        folder = base.appendingPathComponent("images", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        memory.countLimit = 120
        memory.totalCostLimit = 64 * 1024 * 1024
    }

    func cached(_ url: String) -> UIImage? {
        memory.object(forKey: url as NSString)
    }

    func load(_ url: String) async -> UIImage? {
        if let hit = cached(url) { return hit }
        let key = Signer.md5(url)
        let file = folder.appendingPathComponent(key)
        if let data = try? Data(contentsOf: file), let image = UIImage(data: data) {
            memory.setObject(image, forKey: url as NSString)
            return image
        }
        guard let remote = URL(string: url) else { return nil }
        var request = URLRequest(url: remote)
        request.setValue("https://www.bilibili.com/", forHTTPHeaderField: "Referer")
        request.setValue(BiliClient.userAgent, forHTTPHeaderField: "User-Agent")
        guard let result = try? await URLSession.shared.data(for: request) else { return nil }
        guard let image = UIImage(data: result.0) else { return nil }
        try? result.0.write(to: file)
        memory.setObject(image, forKey: url as NSString)
        return image
    }
}

struct RemoteImage: View {
    let url: String
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Rectangle().fill(Color(uiColor: .tertiarySystemFill))
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            }
        }
        .clipped()
        .task(id: url) {
            if let hit = ImageCache.shared.cached(url) {
                image = hit
                return
            }
            let loaded = await ImageCache.shared.load(url)
            if let loaded { image = loaded }
        }
    }
}
