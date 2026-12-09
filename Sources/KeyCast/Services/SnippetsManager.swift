import Foundation
import AppKit

/// Manages Snippets (search, create, edit, delete, import/export, placeholder expansion, paste).
/// Note: Background auto-expansion ("Auto Snippet") is Pro-only in Raycast and is intentionally excluded.
public final class SnippetsManager: ObservableObject {
    public static let shared = SnippetsManager()

    @Published public private(set) var snippets: [KeyCastSnippet] = []
    private let fileName = "snippets.json"

    private init() {
        self.snippets = PersistenceStore.shared.load([KeyCastSnippet].self, from: fileName, defaultValue: [])
    }

    public func addSnippet(name: String, keyword: String, content: String) {
        let s = KeyCastSnippet(name: name, keyword: keyword, content: content)
        snippets.insert(s, at: 0)
        save()
    }

    public func updateSnippet(_ snippet: KeyCastSnippet) {
        guard let idx = snippets.firstIndex(where: { $0.id == snippet.id }) else { return }
        var updated = snippet
        updated.updatedAt = Date()
        snippets[idx] = updated
        save()
    }

    public func deleteSnippet(_ snippet: KeyCastSnippet) {
        snippets.removeAll { $0.id == snippet.id }
        save()
    }

    public func expandPlaceholders(in content: String) -> String {
        var result = content
        let df = DateFormatter()
        df.dateStyle = .medium
        df.timeStyle = .none
        let tf = DateFormatter()
        tf.dateStyle = .none
        tf.timeStyle = .short
        let dtf = DateFormatter()
        dtf.dateStyle = .medium
        dtf.timeStyle = .short

        result = result.replacingOccurrences(of: "{date}", with: df.string(from: Date()))
        result = result.replacingOccurrences(of: "{time}", with: tf.string(from: Date()))
        result = result.replacingOccurrences(of: "{datetime}", with: dtf.string(from: Date()))
        result = result.replacingOccurrences(of: "{uuid}", with: UUID().uuidString)
        if result.contains("{clipboard}") {
            let clip = NSPasteboard.general.string(forType: .string) ?? ""
            result = result.replacingOccurrences(of: "{clipboard}", with: clip)
        }
        return result
    }

    public func pasteSnippet(_ snippet: KeyCastSnippet, pasteDirectly: Bool = true) {
        let expanded = expandPlaceholders(in: snippet.content)
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(expanded, forType: .string)
        if pasteDirectly {
            LauncherWindowController.shared.hideAndPasteToPreviousApp()
        } else {
            HUDController.shared.show(message: "Snippet Copied", symbol: "text.badge.checkmark")
        }
    }

    public func exportJSON(to url: URL) throws {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        enc.dateEncodingStrategy = .iso8601
        let data = try enc.encode(snippets)
        try data.write(to: url, options: .atomic)
    }

    public func importJSON(from url: URL) throws -> Int {
        let data = try Data(contentsOf: url)
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        let imported = try dec.decode([KeyCastSnippet].self, from: data)
        snippets.append(contentsOf: imported)
        save()
        return imported.count
    }

    private func save() {
        PersistenceStore.shared.saveAsync(snippets, to: fileName)
    }
}
