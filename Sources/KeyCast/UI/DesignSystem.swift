import SwiftUI
import AppKit

public enum KeyCastTheme {
    /// Transparent so native NSGlassEffectView Liquid Glass refracts behind-window content
    public static let bg = Color.clear
    public static let surface = Color.white.opacity(0.055)
    public static let elevated = Color.white.opacity(0.095)
    public static let selected = Color(red: 1.0, green: 0.118, blue: 0.176).opacity(0.16)
    public static let border = Color.white.opacity(0.11)
    public static let textSecondary = Color.white.opacity(0.55)
    /// Crimson Red matching the KeyCast K logo
    public static let accent = Color(red: 1.0, green: 0.118, blue: 0.176)      // #FF1E2D
    public static let accentBlue = Color(red: 1.0, green: 0.118, blue: 0.176)  // Unified Crimson Accent
}

public struct KeyCastLogoView: View {
    public var size: CGFloat = 22
    public var cornerRadius: CGFloat = 5

    public init(size: CGFloat = 22, cornerRadius: CGFloat = 5) {
        self.size = size
        self.cornerRadius = cornerRadius
    }

    public var body: some View {
        Group {
            if let img = Self.loadLogoImage() {
                Image(nsImage: img)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                ZStack {
                    Color.black
                    Text("K")
                        .font(.system(size: size * 0.62, weight: .black))
                        .foregroundColor(KeyCastTheme.accent)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .stroke(KeyCastTheme.accent.opacity(0.35), lineWidth: 0.6)
        )
    }

    public static func loadLogoImage() -> NSImage? {
        if let url = Bundle.main.url(forResource: "KeyCastLogo", withExtension: "png"),
           let img = NSImage(contentsOf: url) {
            return img
        }
        if let url = Bundle.module.url(forResource: "KeyCastLogo", withExtension: "png"),
           let img = NSImage(contentsOf: url) {
            return img
        }
        return nil
    }
}

public struct KeyCastPrimaryButtonStyle: ButtonStyle {
    public var color: Color = KeyCastTheme.accent
    public init(color: Color = KeyCastTheme.accent) { self.color = color }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .foregroundColor(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(color.opacity(configuration.isPressed ? 0.72 : 0.92))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(Color.white.opacity(0.22), lineWidth: 0.6)
            )
            .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

public struct KeyCastSecondaryButtonStyle: ButtonStyle {
    public var isDestructive: Bool = false
    public init(isDestructive: Bool = false) { self.isDestructive = isDestructive }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .foregroundColor(isDestructive ? Color(red: 1.0, green: 0.35, blue: 0.35) : .white.opacity(0.92))
            .padding(.horizontal, 10)
            .padding(.vertical, 5.5)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(configuration.isPressed ? Color.white.opacity(0.16) : Color.white.opacity(0.08))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(isDestructive ? KeyCastTheme.accent.opacity(0.45) : Color.white.opacity(0.14), lineWidth: 0.6)
            )
            .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
