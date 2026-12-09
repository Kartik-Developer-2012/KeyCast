import Foundation
import AppKit

public struct StoreExtensionSummary: Identifiable, Codable, Hashable {
    public var id: String { name }
    public let name: String
    public let title: String
    public let description: String
    public let author: String
    public let categories: [String]
}

/// Manages KeyCast Extensions: discovers public Raycast extensions from GitHub's raycast/extensions repo,
/// installs extension metadata/source locally, and scaffolds new custom extensions.
public final class ExtensionStoreService: ObservableObject {
    public static let shared = ExtensionStoreService()

    @Published public private(set) var installed: [InstalledExtension] = []
    @Published public private(set) var catalog: [StoreExtensionSummary] = []
    @Published public private(set) var isLoadingCatalog: Bool = false
    @Published public private(set) var catalogError: String? = nil

    private let installedFile = "installed_extensions.json"
    public let extensionsDirectory: URL

    private init() {
        self.extensionsDirectory = PersistenceStore.shared.baseDirectory.appendingPathComponent("extensions", isDirectory: true)
        try? FileManager.default.createDirectory(at: extensionsDirectory, withIntermediateDirectories: true)
        self.installed = PersistenceStore.shared.load([InstalledExtension].self, from: installedFile, defaultValue: [])
    }

    public func fetchPublicCatalog(query: String = "") {
        isLoadingCatalog = true
        catalogError = nil

        // Query GitHub API for raycast/extensions directory or search
        let urlString: String
        if query.trimmingCharacters(in: .whitespaces).isEmpty {
            urlString = "https://api.github.com/repos/raycast/extensions/contents/extensions"
        } else {
            let q = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query
            urlString = "https://api.github.com/search/code?q=\(q)+in:path+repo:raycast/extensions+filename:package.json&per_page=30"
        }

        guard let url = URL(string: urlString) else {
            isLoadingCatalog = false
            return
        }

        var req = URLRequest(url: url)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.timeoutInterval = 12

        URLSession.shared.dataTask(with: req) { [weak self] data, response, error in
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.isLoadingCatalog = false
                if let error = error {
                    self.catalogError = error.localizedDescription
                    return
                }
                guard let data = data else { return }
                do {
                    if query.trimmingCharacters(in: .whitespaces).isEmpty {
                        if let arr = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
                            let items = arr.prefix(120).compactMap { dict -> StoreExtensionSummary? in
                                guard let name = dict["name"] as? String, (dict["type"] as? String) == "dir" else { return nil }
                                return StoreExtensionSummary(
                                    name: name,
                                    title: name.replacingOccurrences(of: "-", with: " ").capitalized,
                                    description: "Public Raycast Store Extension (\(name))",
                                    author: "Raycast Community",
                                    categories: ["Community"]
                                )
                            }
                            self.catalog = items
                        } else if let errObj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                                  let msg = errObj["message"] as? String {
                            self.catalogError = msg
                        }
                    } else {
                        if let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                           let itemsArr = obj["items"] as? [[String: Any]] {
                            var seen = Set<String>()
                            let items = itemsArr.compactMap { item -> StoreExtensionSummary? in
                                guard let path = item["path"] as? String, path.hasPrefix("extensions/") else { return nil }
                                let parts = path.split(separator: "/")
                                guard parts.count >= 2 else { return nil }
                                let extName = String(parts[1])
                                guard !seen.contains(extName) else { return nil }
                                seen.insert(extName)
                                return StoreExtensionSummary(
                                    name: extName,
                                    title: extName.replacingOccurrences(of: "-", with: " ").capitalized,
                                    description: "Public Raycast Store Extension (\(extName))",
                                    author: "Raycast Community",
                                    categories: ["Community"]
                                )
                            }
                            self.catalog = items
                        }
                    }
                } catch {
                    self.catalogError = error.localizedDescription
                }
            }
        }.resume()
    }

    public func installExtension(_ summary: StoreExtensionSummary, completion: @escaping (Bool, String) -> Void) {
        let rawURLString = "https://raw.githubusercontent.com/raycast/extensions/main/extensions/\(summary.name)/package.json"
        guard let url = URL(string: rawURLString) else {
            completion(false, "Invalid extension URL")
            return
        }

        URLSession.shared.dataTask(with: url) { [weak self] data, _, error in
            DispatchQueue.main.async {
                guard let self = self else { return }
                if let error = error {
                    completion(false, error.localizedDescription)
                    return
                }
                guard let data = data,
                      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                    completion(false, "Could not parse extension package.json")
                    return
                }

                let title = (json["title"] as? String) ?? summary.title
                let desc = (json["description"] as? String) ?? summary.description
                let author = (json["author"] as? String) ?? summary.author
                let cats = (json["categories"] as? [String]) ?? summary.categories
                let rawCmds = (json["commands"] as? [[String: Any]]) ?? []
                let cmds = rawCmds.compactMap { c -> ExtensionCommandDef? in
                    guard let cname = c["name"] as? String, let ctitle = c["title"] as? String else { return nil }
                    return ExtensionCommandDef(
                        name: cname,
                        title: ctitle,
                        description: (c["description"] as? String) ?? "",
                        mode: (c["mode"] as? String) ?? "view"
                    )
                }

                let extDir = self.extensionsDirectory.appendingPathComponent(summary.name, isDirectory: true)
                try? FileManager.default.createDirectory(at: extDir, withIntermediateDirectories: true)
                try? data.write(to: extDir.appendingPathComponent("package.json"))

                let installedExt = InstalledExtension(
                    id: summary.name,
                    name: summary.name,
                    title: title,
                    description: desc,
                    author: author,
                    categories: cats,
                    commands: cmds,
                    installedAt: Date(),
                    sourceURL: "https://github.com/raycast/extensions/tree/main/extensions/\(summary.name)",
                    localPath: extDir.path
                )
                self.installed.removeAll { $0.id == installedExt.id }
                self.installed.insert(installedExt, at: 0)
                PersistenceStore.shared.saveAsync(self.installed, to: self.installedFile)
                completion(true, "Installed \(title) (\(cmds.count) commands)")
            }
        }.resume()
    }

    public func uninstallExtension(_ ext: InstalledExtension) {
        if let local = ext.localPath {
            try? FileManager.default.removeItem(atPath: local)
        }
        installed.removeAll { $0.id == ext.id }
        PersistenceStore.shared.saveAsync(installed, to: installedFile)
    }

    public func createLocalExtension(name: String, title: String, description: String) -> URL {
        let slug = name.lowercased().replacingOccurrences(of: " ", with: "-")
        let extDir = extensionsDirectory.appendingPathComponent(slug, isDirectory: true)
        let srcDir = extDir.appendingPathComponent("src", isDirectory: true)
        try? FileManager.default.createDirectory(at: srcDir, withIntermediateDirectories: true)

        let pkg: [String: Any] = [
            "name": slug,
            "title": title,
            "description": description,
            "author": NSUserName(),
            "categories": ["Productivity"],
            "commands": [
                [
                    "name": "index",
                    "title": title,
                    "description": description,
                    "mode": "view"
                ]
            ]
        ]
        if let data = try? JSONSerialization.data(withJSONObject: pkg, options: [.prettyPrinted]) {
            try? data.write(to: extDir.appendingPathComponent("package.json"))
        }

        let indexTSX = """
        import { List } from "@raycast/api";

        export default function Command() {
          return (
            <List>
              <List.Item title="\(title)" subtitle="Created with KeyCast" />
            </List>
          );
        }
        """
        try? indexTSX.write(to: srcDir.appendingPathComponent("index.tsx"), atomically: true, encoding: .utf8)

        let ext = InstalledExtension(
            id: slug,
            name: slug,
            title: title,
            description: description,
            author: NSUserName(),
            categories: ["Productivity"],
            commands: [ExtensionCommandDef(name: "index", title: title, description: description, mode: "view")],
            installedAt: Date(),
            sourceURL: nil,
            localPath: extDir.path
        )
        installed.removeAll { $0.id == ext.id }
        installed.insert(ext, at: 0)
        PersistenceStore.shared.saveAsync(installed, to: installedFile)
        return extDir
    }
}
