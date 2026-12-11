import SwiftUI

enum Theme {
    static let pink = Color(red: 0.98, green: 0.42, blue: 0.60)
    static let blue = Color(red: 0.13, green: 0.66, blue: 0.96)
    static let card = Color(uiColor: .secondarySystemBackground)
    static let radius: CGFloat = 12
}

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xff) / 255.0,
            green: Double((hex >> 8) & 0xff) / 255.0,
            blue: Double(hex & 0xff) / 255.0,
            opacity: 1.0
        )
    }
}
