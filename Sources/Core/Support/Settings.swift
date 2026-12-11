import Foundation
import Combine

final class Settings: ObservableObject {
    static let shared = Settings()

    private let defaults = UserDefaults.standard

    @Published var quality: Int {
        didSet { defaults.set(quality, forKey: "quality") }
    }
    @Published var danmakuEnabled: Bool {
        didSet { defaults.set(danmakuEnabled, forKey: "danmaku") }
    }
    @Published var danmakuOpacity: Double {
        didSet { defaults.set(danmakuOpacity, forKey: "dmOpacity") }
    }
    @Published var preferDASH: Bool {
        didSet { defaults.set(preferDASH, forKey: "dash") }
    }
    @Published var autoPlay: Bool {
        didSet { defaults.set(autoPlay, forKey: "autoplay") }
    }

    private init() {
        quality = defaults.object(forKey: "quality") as? Int ?? 80
        danmakuEnabled = defaults.object(forKey: "danmaku") as? Bool ?? true
        danmakuOpacity = defaults.object(forKey: "dmOpacity") as? Double ?? 0.9
        preferDASH = defaults.object(forKey: "dash") as? Bool ?? true
        autoPlay = defaults.object(forKey: "autoplay") as? Bool ?? true
    }
}
