import SwiftUI

/// Renders a crisp Raycast-style solid rounded-square icon badge.
public struct PremiumIconBadge: View {
    public let symbol: String
    public let color: Color
    public var size: CGFloat = 22

    public init(symbol: String, color: Color, size: CGFloat = 22) {
        self.symbol = symbol
        self.color = color
        self.size = size
    }

    public var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                .fill(color)
            Image(systemName: symbol)
                .font(.system(size: size * 0.54, weight: .semibold))
                .foregroundColor(.white)
        }
        .frame(width: size, height: size)
    }

    public static func color(for category: CommandCategory, id: String) -> Color {
        if id.contains("clipboard") { return Color(red: 1.0, green: 0.584, blue: 0.0) }     // #FF9500
        if id.contains("fileSearch") { return Color(red: 0.039, green: 0.518, blue: 1.0) }   // #0A84FF
        if id.contains("notes") { return Color(red: 1.0, green: 0.800, blue: 0.0) }         // #FFCC00
        if id.contains("snippets") { return Color(red: 1.0, green: 0.216, blue: 0.373) }    // #FF375F
        if id.contains("quicklinks") { return Color(red: 0.196, green: 0.678, blue: 0.902) } // #32ADE6
        if id.contains("emoji") { return Color(red: 0.686, green: 0.322, blue: 0.871) }      // #AF52DE
        if id.contains("calendar") { return Color(red: 1.0, green: 0.231, blue: 0.188) }    // #FF3B30
        if id.contains("contacts") { return Color(red: 0.188, green: 0.820, blue: 0.345) }  // #30D158
        if id.contains("calculator") { return Color(red: 0.369, green: 0.361, blue: 0.902) }// #5E5CE6
        if id.contains("settings") { return Color(red: 0.227, green: 0.227, blue: 0.235) }  // #3A3A3C
        if id.contains("extension") { return Color(red: 1.0, green: 0.231, blue: 0.188) }   // #FF3B30
        if id.contains("focus") { return Color(red: 0.251, green: 0.784, blue: 0.878) }     // #40C8E0
        switch category {
        case .application: return Color(red: 0.039, green: 0.518, blue: 1.0)
        case .systemSetting: return Color(red: 0.227, green: 0.227, blue: 0.235)
        case .clipboard: return Color(red: 1.0, green: 0.584, blue: 0.0)
        case .windowManagement: return Color(red: 0.686, green: 0.322, blue: 0.871)
        case .systemAction: return Color(red: 0.369, green: 0.361, blue: 0.902)
        case .utility: return Color(red: 0.196, green: 0.678, blue: 0.902)
        case .quicklink: return Color(red: 0.196, green: 0.678, blue: 0.902)
        case .snippet: return Color(red: 1.0, green: 0.216, blue: 0.373)
        case .note: return Color(red: 1.0, green: 0.800, blue: 0.0)
        case .scriptCommand: return Color(red: 0.188, green: 0.820, blue: 0.345)
        case .extensionCommand: return Color(red: 1.0, green: 0.231, blue: 0.188)
        case .settings: return Color(red: 0.227, green: 0.227, blue: 0.235)
        }
    }
}
