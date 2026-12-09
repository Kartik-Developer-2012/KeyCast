import Foundation
import AppKit

/// Manages Quicklinks and built-in Web Searches with {query} / {argument} substitution.
public final class QuicklinksManager: ObservableObject {
    public static let shared = QuicklinksManager()

    @Published public private(set) var quicklinks: [KeyCastQuicklink] = []
    private let fileName = "quicklinks.json"

    public static let builtInWebSearches: [KeyCastQuicklink] = [
        KeyCastQuicklink(id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!, name: "Google Search", link: "https://www.google.com/search?q={query}", iconName: "magnifyingglass"),
        KeyCastQuicklink(id: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!, name: "DuckDuckGo Search", link: "https://duckduckgo.com/?q={query}", iconName: "magnifyingglass.circle"),
        KeyCastQuicklink(id: UUID(uuidString: "00000000-0000-0000-0000-000000000003")!, name: "Bing Search", link: "https://www.bing.com/search?q={query}", iconName: "globe")
    ]

    private init() {
        self.quicklinks = PersistenceStore.shared.load([KeyCastQuicklink].self, from: fileName, defaultValue: [])
    }

    public func addQuicklink(name: String, link: String, openWithAppPath: String? = nil, iconName: String = "link") {
        let ql = KeyCastQuicklink(name: name, link: link, openWithAppPath: openWithAppPath, iconName: iconName)
        quicklinks.insert(ql, at: 0)
        save()
    }

    public func updateQuicklink(_ ql: KeyCastQuicklink) {
        guard let idx = quicklinks.firstIndex(where: { $0.id == ql.id }) else { return }
        quicklinks[idx] = ql
        save()
    }

    public func deleteQuicklink(_ ql: KeyCastQuicklink) {
        quicklinks.removeAll { $0.id == ql.id }
        save()
    }

    public func open(_ ql: KeyCastQuicklink, query: String = "") {
        let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query
        var resolved = ql.link
            .replacingOccurrences(of: "{query}", with: encoded)
            .replacingOccurrences(of: "{argument}", with: encoded)
        if !resolved.contains("://") && !resolved.hasPrefix("/") && !resolved.hasPrefix("~") {
            resolved = "https://" + resolved
        }
        let expandedPath = (resolved as NSString).expandingTildeInPath
        let url: URL
        if expandedPath.hasPrefix("/") && FileManager.default.fileExists(atPath: expandedPath) {
            url = URL(fileURLWithPath: expandedPath)
        } else if let u = URL(string: resolved) {
            url = u
        } else {
            HUDController.shared.show(message: "Invalid Quicklink URL", symbol: "exclamationmark.triangle")
            return
        }

        if let appPath = ql.openWithAppPath, !appPath.isEmpty {
            let appURL = URL(fileURLWithPath: appPath)
            NSWorkspace.shared.open([url], withApplicationAt: appURL, configuration: NSWorkspace.OpenConfiguration())
        } else {
            NSWorkspace.shared.open(url)
        }
    }

    public func exportJSON(to url: URL) throws {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        enc.dateEncodingStrategy = .iso8601
        let data = try enc.encode(quicklinks)
        try data.write(to: url, options: .atomic)
    }

    public func importJSON(from url: URL) throws -> Int {
        let data = try Data(contentsOf: url)
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        let imported = try dec.decode([KeyCastQuicklink].self, from: data)
        quicklinks.append(contentsOf: imported)
        save()
        return imported.count
    }

    private func save() {
        PersistenceStore.shared.saveAsync(quicklinks, to: fileName)
    }
}
