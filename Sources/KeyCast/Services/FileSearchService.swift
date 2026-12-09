import Foundation
import AppKit

public struct FileSearchResult: Identifiable, Hashable {
    public let id: String // path
    public let name: String
    public let path: String
    public let isDirectory: Bool
    public let modifiedDate: Date?
    public let fileSize: Int64?
}

/// Searches files via Spotlight (NSMetadataQuery) with directory scan fallback, plus Screenshots discovery.
public final class FileSearchService: ObservableObject {
    public static let shared = FileSearchService()

    @Published public private(set) var results: [FileSearchResult] = []
    @Published public private(set) var isSearching: Bool = false

    private var metadataQuery: NSMetadataQuery?
    private var observer: NSObjectProtocol?

    public func search(query: String) {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        stopQuery()

        if q.isEmpty {
            loadRecentFiles()
            return
        }

        isSearching = true
        let mq = NSMetadataQuery()
        mq.predicate = NSPredicate(format: "kMDItemFSName CONTAINS[cd] %@", q)
        mq.searchScopes = [NSMetadataQueryUserHomeScope]
        mq.sortDescriptors = [NSSortDescriptor(key: kMDItemContentModificationDate as String, ascending: false)]

        observer = NotificationCenter.default.addObserver(forName: .NSMetadataQueryDidFinishGathering, object: mq, queue: .main) { [weak self] _ in
            guard let self = self else { return }
            mq.disableUpdates()
            var items: [FileSearchResult] = []
            let count = min(mq.resultCount, 80)
            for i in 0..<count {
                if let item = mq.result(at: i) as? NSMetadataItem,
                   let path = item.value(forAttribute: kMDItemPath as String) as? String {
                    let name = (item.value(forAttribute: kMDItemFSName as String) as? String) ?? URL(fileURLWithPath: path).lastPathComponent
                    let mod = item.value(forAttribute: kMDItemContentModificationDate as String) as? Date
                    let size = item.value(forAttribute: kMDItemFSSize as String) as? Int64
                    var isDir: ObjCBool = false
                    FileManager.default.fileExists(atPath: path, isDirectory: &isDir)
                    items.append(FileSearchResult(id: path, name: name, path: path, isDirectory: isDir.boolValue, modifiedDate: mod, fileSize: size))
                }
            }
            self.results = items
            self.isSearching = false
            self.stopQuery()
        }

        self.metadataQuery = mq
        mq.start()
    }

    public func loadRecentFiles() {
        isSearching = true
        let paths = AppState.shared.settings.fileSearchPaths
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var found: [FileSearchResult] = []
            let fm = FileManager.default
            for dir in paths {
                let expanded = (dir as NSString).expandingTildeInPath
                guard let entries = try? fm.contentsOfDirectory(atPath: expanded) else { continue }
                for entry in entries where !entry.hasPrefix(".") {
                    let full = (expanded as NSString).appendingPathComponent(entry)
                    let attrs = try? fm.attributesOfItem(atPath: full)
                    let mod = attrs?[.modificationDate] as? Date
                    let size = attrs?[.size] as? Int64
                    let isDir = (attrs?[.type] as? FileAttributeType) == .typeDirectory
                    found.append(FileSearchResult(id: full, name: entry, path: full, isDirectory: isDir, modifiedDate: mod, fileSize: size))
                }
            }
            found.sort { ($0.modifiedDate ?? .distantPast) > ($1.modifiedDate ?? .distantPast) }
            DispatchQueue.main.async {
                self?.results = Array(found.prefix(60))
                self?.isSearching = false
            }
        }
    }

    public func listScreenshots() -> [FileSearchResult] {
        let defaults = UserDefaults(suiteName: "com.apple.screencapture")
        let customDir = defaults?.string(forKey: "location") ?? (NSHomeDirectory() + "/Desktop")
        let expanded = (customDir as NSString).expandingTildeInPath
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(atPath: expanded) else { return [] }
        let exts = Set(["png", "jpg", "jpeg", "tiff", "heic"])
        var shots: [FileSearchResult] = []
        for entry in entries where !entry.hasPrefix(".") {
            let ext = (entry as NSString).pathExtension.lowercased()
            guard exts.contains(ext) else { continue }
            if entry.localizedCaseInsensitiveContains("screenshot") || entry.localizedCaseInsensitiveContains("screen shot") || entry.localizedCaseInsensitiveContains("cleanshot") {
                let full = (expanded as NSString).appendingPathComponent(entry)
                let attrs = try? fm.attributesOfItem(atPath: full)
                shots.append(FileSearchResult(
                    id: full,
                    name: entry,
                    path: full,
                    isDirectory: false,
                    modifiedDate: attrs?[.modificationDate] as? Date,
                    fileSize: attrs?[.size] as? Int64
                ))
            }
        }
        shots.sort { ($0.modifiedDate ?? .distantPast) > ($1.modifiedDate ?? .distantPast) }
        return shots
    }

    private func stopQuery() {
        if let obs = observer {
            NotificationCenter.default.removeObserver(obs)
            observer = nil
        }
        metadataQuery?.stop()
        metadataQuery = nil
    }

    public func openFile(_ path: String) {
        NSWorkspace.shared.open(URL(fileURLWithPath: path))
    }

    public func revealInFinder(_ path: String) {
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    }

    public func moveToTrash(_ path: String) -> Bool {
        do {
            try FileManager.default.trashItem(at: URL(fileURLWithPath: path), resultingItemURL: nil)
            results.removeAll { $0.path == path }
            return true
        } catch {
            return false
        }
    }
}
