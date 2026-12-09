import Foundation
import AppKit

/// Discovers, parses, creates, and executes Raycast-compatible Script Commands (.sh, .py, .rb, .js, .applescript, .swift).
public final class ScriptCommandsService: ObservableObject {
    public static let shared = ScriptCommandsService()

    @Published public private(set) var scripts: [ScriptCommand] = []

    public func reload() {
        let dirs = AppState.shared.settings.scriptCommandDirectories
        DispatchQueue.global(qos: .userInitiated).async {
            var found: [ScriptCommand] = []
            let fm = FileManager.default
            let validExts = Set(["sh", "bash", "zsh", "py", "rb", "js", "applescript", "swift"])

            for dir in dirs {
                let expanded = (dir as NSString).expandingTildeInPath
                try? fm.createDirectory(atPath: expanded, withIntermediateDirectories: true)
                guard let entries = try? fm.contentsOfDirectory(atPath: expanded) else { continue }
                for entry in entries where !entry.hasPrefix(".") {
                    let full = (expanded as NSString).appendingPathComponent(entry)
                    let ext = (entry as NSString).pathExtension.lowercased()
                    guard validExts.contains(ext) else { continue }
                    if let parsed = Self.parseScript(at: full) {
                        found.append(parsed)
                    }
                }
            }
            found.sort { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
            DispatchQueue.main.async {
                self.scripts = found
            }
        }
    }

    public static func parseScript(at path: String) -> ScriptCommand? {
        guard let content = try? String(contentsOfFile: path, encoding: .utf8) else { return nil }
        let lines = content.split(separator: "\n").prefix(40)
        var title = URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
        var pkg = "Script Commands"
        var mode = "compact"
        var icon: String? = nil
        var needsArg = false
        var argPlaceholder: String? = nil

        for line in lines {
            let s = String(line)
            if let v = extractMeta(s, key: "@raycast.title") { title = v }
            else if let v = extractMeta(s, key: "@raycast.packageName") { pkg = v }
            else if let v = extractMeta(s, key: "@raycast.mode") { mode = v }
            else if let v = extractMeta(s, key: "@raycast.icon") { icon = v }
            else if s.contains("@raycast.argument1") {
                needsArg = true
                if let r = s.range(of: #""placeholder"\s*:\s*"([^"]+)""#, options: .regularExpression) {
                    let sub = String(s[r])
                    argPlaceholder = sub.split(separator: ":").last?.replacingOccurrences(of: "\"", with: "").trimmingCharacters(in: .whitespaces)
                }
            }
        }

        return ScriptCommand(
            filePath: path,
            title: title,
            packageName: pkg,
            mode: mode,
            icon: icon,
            needsArgument: needsArg,
            argumentPlaceholder: argPlaceholder
        )
    }

    private static func extractMeta(_ line: String, key: String) -> String? {
        guard let range = line.range(of: key) else { return nil }
        let rest = line[range.upperBound...].trimmingCharacters(in: .whitespaces)
        return rest.isEmpty ? nil : rest
    }

    public func runScript(_ script: ScriptCommand, argument: String? = nil, completion: @escaping (String, Int32) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let proc = Process()
            let ext = (script.filePath as NSString).pathExtension.lowercased()
            switch ext {
            case "py":
                proc.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
                proc.arguments = [script.filePath] + (argument.map { [$0] } ?? [])
            case "applescript":
                proc.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
                proc.arguments = [script.filePath] + (argument.map { [$0] } ?? [])
            default:
                proc.executableURL = URL(fileURLWithPath: "/bin/zsh")
                proc.arguments = [script.filePath] + (argument.map { [$0] } ?? [])
            }
            let outPipe = Pipe()
            let errPipe = Pipe()
            proc.standardOutput = outPipe
            proc.standardError = errPipe
            do {
                try proc.run()
                proc.waitUntilExit()
                let out = String(data: outPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
                let err = String(data: errPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
                let combined = (out + (err.isEmpty ? "" : "\n" + err)).trimmingCharacters(in: .whitespacesAndNewlines)
                DispatchQueue.main.async {
                    completion(combined, proc.terminationStatus)
                }
            } catch {
                DispatchQueue.main.async {
                    completion(error.localizedDescription, -1)
                }
            }
        }
    }

    public func createTemplateScript(title: String, mode: String = "compact") -> URL? {
        guard let firstDir = AppState.shared.settings.scriptCommandDirectories.first else { return nil }
        let expanded = (firstDir as NSString).expandingTildeInPath
        try? FileManager.default.createDirectory(atPath: expanded, withIntermediateDirectories: true)
        let slug = title.lowercased().replacingOccurrences(of: " ", with: "-")
        let url = URL(fileURLWithPath: expanded).appendingPathComponent("\(slug).sh")
        let content = """
        #!/bin/zsh

        # Required parameters:
        # @raycast.schemaVersion 1
        # @raycast.title \(title)
        # @raycast.mode \(mode)

        # Optional parameters:
        # @raycast.icon 🚀
        # @raycast.packageName KeyCast Scripts

        echo "Hello from \(title)!"
        """
        try? content.write(to: url, atomically: true, encoding: .utf8)
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        reload()
        return url
    }
}
