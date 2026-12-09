import Foundation
import AppKit

public struct EmojiItem: Identifiable, Hashable {
    public var id: String { char }
    public let char: String
    public let name: String
    public let category: String
    public let keywords: [String]
}

/// Built-in Emoji & Symbols picker with full Unicode emoji discovery via CoreFoundation,
/// categories, keyword search, and recent usage persistence.
public final class EmojiService: ObservableObject {
    public static let shared = EmojiService()

    @Published public private(set) var recentChars: [String] = []
    private let recentFile = "recent_emojis.json"

    private init() {
        self.recentChars = PersistenceStore.shared.load([String].self, from: recentFile, defaultValue: [])
    }

    public func recordUsage(_ emoji: EmojiItem, pasteDirectly: Bool = true) {
        recentChars.removeAll { $0 == emoji.char }
        recentChars.insert(emoji.char, at: 0)
        if recentChars.count > 30 {
            recentChars = Array(recentChars.prefix(30))
        }
        PersistenceStore.shared.saveAsync(recentChars, to: recentFile)

        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(emoji.char, forType: .string)
        if pasteDirectly {
            LauncherWindowController.shared.hideAndPasteToPreviousApp()
        } else {
            HUDController.shared.show(message: "Copied \(emoji.char)", symbol: "face.smiling")
        }
    }

    public func search(_ query: String) -> [EmojiItem] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty {
            let recents = recentChars.compactMap { ch in Self.catalog.first(where: { $0.char == ch }) }
            let rest = Self.catalog.filter { item in !recentChars.contains(item.char) }
            return Array((recents + rest).prefix(240))
        }
        return Self.catalog.filter { item in
            item.name.lowercased().contains(q) ||
            item.category.lowercased().contains(q) ||
            item.keywords.contains(where: { $0.lowercased().contains(q) })
        }
    }

    public static let catalog: [EmojiItem] = buildFullUnicodeCatalog()

    private static func buildFullUnicodeCatalog() -> [EmojiItem] {
        var items: [EmojiItem] = []
        var seen = Set<String>()

        func add(_ char: String, name: String? = nil, category: String, keywords: [String] = []) {
            guard !seen.contains(char) else { return }
            let resolvedName = name ?? unicodeDisplayName(for: char)
            guard !resolvedName.isEmpty else { return }
            seen.insert(char)
            items.append(EmojiItem(char: char, name: resolvedName, category: category, keywords: keywords))
        }

        // Priority curated symbols & Mac keys
        let macSymbols: [(String, String, [String])] = [
            ("⌘", "Command Key", ["cmd", "apple", "mac", "shortcut"]),
            ("⌥", "Option Key", ["alt", "option", "mac"]),
            ("⇧", "Shift Key", ["shift", "mac"]),
            ("⌃", "Control Key", ["ctrl", "control", "mac"]),
            ("→", "Rightwards Arrow", ["arrow", "right", "next"]),
            ("←", "Leftwards Arrow", ["arrow", "left", "back"]),
            ("↑", "Upwards Arrow", ["arrow", "up"]),
            ("↓", "Downwards Arrow", ["arrow", "down"]),
            ("•", "Bullet", ["dot", "list"]),
            ("—", "Em Dash", ["dash", "punctuation"]),
            ("…", "Horizontal Ellipsis", ["dots", "more"]),
            ("©", "Copyright", ["legal"]),
            ("™", "Trade Mark", ["tm"]),
            ("€", "Euro Sign", ["eur", "money"]),
            ("£", "Pound Sign", ["gbp", "money"]),
            ("₹", "Indian Rupee Sign", ["inr", "money"]),
            ("¥", "Yen Sign", ["jpy", "cny", "money"])
        ]
        for (ch, n, kw) in macSymbols {
            add(ch, name: n, category: "Symbols", keywords: kw)
        }

        // Full Unicode Emoji Blocks
        let ranges: [(ClosedRange<UInt32>, String)] = [
            (0x1F600...0x1F64F, "Smileys & People"),
            (0x1F900...0x1F9FF, "Supplemental Symbols"),
            (0x1FA70...0x1FAFF, "Extended Symbols"),
            (0x1F300...0x1F5FF, "Nature & Objects"),
            (0x1F680...0x1F6FF, "Travel & Places"),
            (0x2600...0x26FF, "Misc Symbols"),
            (0x2700...0x27BF, "Dingbats")
        ]

        for (range, cat) in ranges {
            for scalarVal in range {
                guard let scalar = UnicodeScalar(scalarVal), scalar.properties.isEmojiPresentation || scalar.properties.isEmoji else {
                    continue
                }
                let ch = String(scalar)
                add(ch, category: cat)
            }
        }
        return items
    }

    private static func unicodeDisplayName(for char: String) -> String {
        let cfStr = NSMutableString(string: char) as CFMutableString
        CFStringTransform(cfStr, nil, kCFStringTransformToUnicodeName, false)
        let raw = cfStr as String
        // Format "\\N{GRINNING FACE}" -> "Grinning Face"
        if raw.hasPrefix("\\N{"), raw.hasSuffix("}") {
            let inner = String(raw.dropFirst(3).dropLast(1))
            return inner.lowercased().capitalized
        }
        return ""
    }
}
