import Foundation
import AppKit

// MARK: - Free-Tier Constants (Verified against Raycast Free Plan)
public enum KeyCastFreeLimits {
    /// Raycast Free allows up to 5 Notes (Pro is unlimited)
    public static let maxFreeNotes = 5
    /// Raycast Free Clipboard History retention options (Pro adds 6M, 1Y, Unlimited)
    public static let allowedRetentionDays: [ClipboardRetention] = [.oneWeek, .oneMonth, .threeMonths]
    /// Default max clipboard items stored locally
    public static let maxClipboardItems = 500
}

public enum ClipboardRetention: String, Codable, CaseIterable, Identifiable {
    case oneWeek = "P1W"
    case oneMonth = "P1M"
    case threeMonths = "P3M"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .oneWeek: return "1 Week"
        case .oneMonth: return "1 Month"
        case .threeMonths: return "3 Months"
        }
    }

    public var days: Int {
        switch self {
        case .oneWeek: return 7
        case .oneMonth: return 30
        case .threeMonths: return 90
        }
    }
}

public enum AppearanceMode: String, Codable, CaseIterable, Identifiable {
    case system
    case light
    case dark

    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .system: return "Follow System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }
}

public enum LauncherWindowMode: String, Codable, CaseIterable, Identifiable {
    case standard
    case compact

    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .standard: return "Expanded"
        case .compact: return "Compact"
        }
    }
}

public enum InterfaceSize: String, Codable, CaseIterable, Identifiable {
    case small
    case medium
    case large

    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .small: return "Small"
        case .medium: return "Medium"
        case .large: return "Large"
        }
    }

    public var titleFontSize: CGFloat {
        switch self {
        case .small: return 12.5
        case .medium: return 13.5
        case .large: return 14.5
        }
    }

    public var rowVerticalPadding: CGFloat {
        switch self {
        case .small: return 5
        case .medium: return 7
        case .large: return 9
        }
    }
}

// MARK: - Hotkey Configuration
public struct HotkeyConfig: Codable, Equatable, Hashable {
    public var keyCode: UInt32
    public var modifiers: UInt32 // Carbon modifier flags
    public var displayString: String

    public init(keyCode: UInt32, modifiers: UInt32, displayString: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.displayString = displayString
    }

    public static let defaultLauncher = HotkeyConfig(keyCode: 49, modifiers: 2048, displayString: "⌥ Space") // optionKey = 2048, Space = 49
    public static let defaultClipboard = HotkeyConfig(keyCode: 9, modifiers: 768, displayString: "⌘⇧ V") // cmdKey(256)+shiftKey(512), V = 9
    public static let defaultNotes = HotkeyConfig(keyCode: 45, modifiers: 2304, displayString: "⌘⌥ N") // cmd+opt+N
    public static let defaultDictation = HotkeyConfig(keyCode: 2, modifiers: 2048, displayString: "⌥ D") // opt+D
}

// MARK: - Settings
public struct KeyCastSettings: Codable {
    public var launcherHotkey: HotkeyConfig = .defaultLauncher
    public var clipboardHotkey: HotkeyConfig = .defaultClipboard
    public var notesHotkey: HotkeyConfig = .defaultNotes
    public var dictationHotkey: HotkeyConfig = .defaultDictation
    public var appearance: AppearanceMode = .system
    public var windowMode: LauncherWindowMode = .standard
    public var interfaceSize: InterfaceSize = .medium
    public var showInMenuBar: Bool = true
    public var launchAtLogin: Bool = false
    public var clearSearchOnClose: Bool = true
    public var popToRootAfterSeconds: Int = 60

    // Clipboard History (Free-tier settings)
    public var clipboardEnabled: Bool = true
    public var clipboardRetention: ClipboardRetention = .threeMonths
    public var clipboardIgnoreSensitive: Bool = true
    public var clipboardIgnoredBundleIDs: [String] = [
        "com.1password.1password",
        "com.agilebits.onepassword7",
        "com.bitwarden.desktop",
        "com.lastpass.LastPass",
        "com.apple.keychainaccess",
        "org.keepassx.keepassxc"
    ]
    public var clipboardPasteDirectly: Bool = true

    // Window Management (Free-tier settings)
    public var windowInnerGap: Int = 0
    public var windowOuterGap: Int = 0
    public var windowAlmostMaximizePercent: Double = 0.9

    // Calculator
    public var calculatorEnabled: Bool = true
    public var calculatorSaveHistory: Bool = true

    // File Search
    public var fileSearchPaths: [String] = [
        NSHomeDirectory() + "/Desktop",
        NSHomeDirectory() + "/Documents",
        NSHomeDirectory() + "/Downloads"
    ]

    // Script Commands
    public var scriptCommandDirectories: [String] = [
        NSHomeDirectory() + "/.config/keycast/scripts"
    ]

    // Custom Hotkeys & Aliases per command ID
    public var commandAliases: [String: String] = [:]
    public var commandHotkeys: [String: HotkeyConfig] = [:]
    public var disabledCommandIDs: Set<String> = []
    public var favoriteCommandIDs: [String] = []
}

// MARK: - Clipboard Entry
public enum ClipboardContentType: String, Codable, CaseIterable {
    case text
    case link
    case color
    case image
    case file
}

public struct ClipboardEntry: Identifiable, Codable, Equatable {
    public var id: UUID
    public var contentType: ClipboardContentType
    public var text: String?
    public var imageFileName: String?
    public var filePaths: [String]?
    public var sourceAppName: String?
    public var sourceBundleID: String?
    public var createdAt: Date
    public var lastCopiedAt: Date
    public var copyCount: Int
    public var isPinned: Bool
    public var characterCount: Int
    public var wordCount: Int

    public init(
        id: UUID = UUID(),
        contentType: ClipboardContentType,
        text: String? = nil,
        imageFileName: String? = nil,
        filePaths: [String]? = nil,
        sourceAppName: String? = nil,
        sourceBundleID: String? = nil,
        createdAt: Date = Date(),
        lastCopiedAt: Date = Date(),
        copyCount: Int = 1,
        isPinned: Bool = false
    ) {
        self.id = id
        self.contentType = contentType
        self.text = text
        self.imageFileName = imageFileName
        self.filePaths = filePaths
        self.sourceAppName = sourceAppName
        self.sourceBundleID = sourceBundleID
        self.createdAt = createdAt
        self.lastCopiedAt = lastCopiedAt
        self.copyCount = copyCount
        self.isPinned = isPinned
        let t = text ?? ""
        self.characterCount = t.count
        self.wordCount = t.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).count
    }

    public var previewTitle: String {
        switch contentType {
        case .text, .link, .color:
            let trimmed = (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let singleLine = trimmed.replacingOccurrences(of: "\n", with: " ")
            return singleLine.isEmpty ? "(Empty)" : String(singleLine.prefix(120))
        case .image:
            return "Image (\(imageFileName ?? "Clipboard Image"))"
        case .file:
            if let paths = filePaths, let first = paths.first {
                let name = URL(fileURLWithPath: first).lastPathComponent
                return paths.count > 1 ? "\(name) + \(paths.count - 1) more" : name
            }
            return "File"
        }
    }
}

// MARK: - Notes (Free Plan: Max 5 Notes)
public struct KeyCastNote: Identifiable, Codable, Equatable {
    public var id: UUID
    public var title: String
    public var body: String
    public var isPinned: Bool
    public var createdAt: Date
    public var updatedAt: Date

    public init(id: UUID = UUID(), title: String = "Untitled Note", body: String = "", isPinned: Bool = false, createdAt: Date = Date(), updatedAt: Date = Date()) {
        self.id = id
        self.title = title
        self.body = body
        self.isPinned = isPinned
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public var displayTitle: String {
        let firstLine = body.split(separator: "\n", maxSplits: 1).first.map(String.init) ?? ""
        let cleaned = firstLine.replacingOccurrences(of: "#", with: "").trimmingCharacters(in: .whitespaces)
        return cleaned.isEmpty ? (title.isEmpty ? "Untitled Note" : title) : String(cleaned.prefix(60))
    }
}

// MARK: - Snippets
public struct KeyCastSnippet: Identifiable, Codable, Equatable {
    public var id: UUID
    public var name: String
    public var keyword: String
    public var content: String
    public var createdAt: Date
    public var updatedAt: Date

    public init(id: UUID = UUID(), name: String, keyword: String = "", content: String, createdAt: Date = Date(), updatedAt: Date = Date()) {
        self.id = id
        self.name = name
        self.keyword = keyword
        self.content = content
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

// MARK: - Quicklinks
public struct KeyCastQuicklink: Identifiable, Codable, Equatable {
    public var id: UUID
    public var name: String
    public var link: String
    public var openWithAppPath: String?
    public var iconName: String
    public var createdAt: Date

    public init(id: UUID = UUID(), name: String, link: String, openWithAppPath: String? = nil, iconName: String = "link", createdAt: Date = Date()) {
        self.id = id
        self.name = name
        self.link = link
        self.openWithAppPath = openWithAppPath
        self.iconName = iconName
        self.createdAt = createdAt
    }

    public var hasQueryPlaceholder: Bool {
        link.contains("{query}") || link.contains("{argument}")
    }
}

// MARK: - Calculator History
public struct CalculatorHistoryItem: Identifiable, Codable, Equatable {
    public var id: UUID
    public var expression: String
    public var result: String
    public var kind: String
    public var timestamp: Date

    public init(id: UUID = UUID(), expression: String, result: String, kind: String = "Math", timestamp: Date = Date()) {
        self.id = id
        self.expression = expression
        self.result = result
        self.kind = kind
        self.timestamp = timestamp
    }
}

// MARK: - Frecency Record
public struct FrecencyRecord: Codable {
    public var count: Int
    public var lastUsed: Date
}

// MARK: - Installed Extension
public struct InstalledExtension: Identifiable, Codable, Equatable {
    public var id: String
    public var name: String
    public var title: String
    public var description: String
    public var author: String
    public var categories: [String]
    public var commands: [ExtensionCommandDef]
    public var installedAt: Date
    public var sourceURL: String?
    public var localPath: String?
}

public struct ExtensionCommandDef: Identifiable, Codable, Equatable {
    public var id: String { name }
    public var name: String
    public var title: String
    public var description: String
    public var mode: String // "view", "no-view", "menu-bar"
}

// MARK: - Script Command
public struct ScriptCommand: Identifiable, Equatable {
    public var id: String { filePath }
    public var filePath: String
    public var title: String
    public var packageName: String
    public var mode: String // "fullOutput", "compact", "silent", "inline"
    public var icon: String?
    public var needsArgument: Bool
    public var argumentPlaceholder: String?
}

// MARK: - Root Search Item
public enum CommandCategory: String, CaseIterable {
    case application = "Application"
    case systemSetting = "System Setting"
    case clipboard = "Clipboard History"
    case windowManagement = "Window Management"
    case systemAction = "System"
    case utility = "Utility"
    case quicklink = "Quicklink"
    case snippet = "Snippet"
    case note = "Note"
    case scriptCommand = "Script Command"
    case extensionCommand = "Extension"
    case settings = "KeyCast"
}

public enum LauncherRoute: Equatable {
    case root
    case clipboardHistory
    case emojiPicker
    case fileSearch
    case notes
    case snippets
    case quicklinks
    case calculatorHistory
    case windowSwitcher
    case menuBarSearch
    case dictionary
    case calendar
    case contacts
    case screenshots
    case focusTimer
    case typingPractice
    case scriptCommands
    case extensionStore
    case appleShortcuts
    case quicklinkPrompt(KeyCastQuicklink)
    case scriptPrompt(ScriptCommand)
}

public struct RootCommandItem: Identifiable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let category: CommandCategory
    public let keywords: [String]
    public let sfSymbol: String?
    public let appPath: String?
    public let action: () -> Void
    public let secondaryActions: [ContextualAction]

    public init(
        id: String,
        title: String,
        subtitle: String,
        category: CommandCategory,
        keywords: [String] = [],
        sfSymbol: String? = nil,
        appPath: String? = nil,
        secondaryActions: [ContextualAction] = [],
        action: @escaping () -> Void
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.category = category
        self.keywords = keywords
        self.sfSymbol = sfSymbol
        self.appPath = appPath
        self.secondaryActions = secondaryActions
        self.action = action
    }
}

public struct ContextualAction: Identifiable {
    public let id = UUID()
    public let title: String
    public let shortcutHint: String
    public let sfSymbol: String
    public let isDestructive: Bool
    public let handler: () -> Void

    public init(title: String, shortcutHint: String = "", sfSymbol: String = "bolt", isDestructive: Bool = false, handler: @escaping () -> Void) {
        self.title = title
        self.shortcutHint = shortcutHint
        self.sfSymbol = sfSymbol
        self.isDestructive = isDestructive
        self.handler = handler
    }
}
