import Foundation
import AppKit

public struct DiscoveredApp: Identifiable, Hashable {
    public let id: String // path
    public let name: String
    public let bundleIdentifier: String?
    public let path: String
    public let version: String?
}

/// Discovers installed macOS applications and System Settings panes.
public final class ApplicationDiscoveryService: ObservableObject {
    public static let shared = ApplicationDiscoveryService()

    @Published public private(set) var apps: [DiscoveredApp] = []
    private var iconCache: [String: NSImage] = [:]
    private let cacheLock = NSLock()

    private let searchDirectories: [String] = [
        "/Applications",
        "/Applications/Utilities",
        "/System/Applications",
        "/System/Applications/Utilities",
        NSHomeDirectory() + "/Applications",
        "/System/Library/CoreServices/Applications"
    ]

    public func refresh(completion: (() -> Void)? = nil) {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            var found: [DiscoveredApp] = []
            var seenPaths = Set<String>()
            let fm = FileManager.default

            for dir in self.searchDirectories {
                guard let entries = try? fm.contentsOfDirectory(atPath: dir) else { continue }
                for entry in entries {
                    if entry.hasSuffix(".app") {
                        let fullPath = (dir as NSString).appendingPathComponent(entry)
                        self.addAppIfValid(path: fullPath, seen: &seenPaths, into: &found)
                    } else {
                        let subDir = (dir as NSString).appendingPathComponent(entry)
                        var isDir: ObjCBool = false
                        if fm.fileExists(atPath: subDir, isDirectory: &isDir), isDir.boolValue, !entry.hasSuffix(".app") {
                            if let subEntries = try? fm.contentsOfDirectory(atPath: subDir) {
                                for sub in subEntries where sub.hasSuffix(".app") {
                                    let fullPath = (subDir as NSString).appendingPathComponent(sub)
                                    self.addAppIfValid(path: fullPath, seen: &seenPaths, into: &found)
                                }
                            }
                        }
                    }
                }
            }

            // Always include Finder
            let finderPath = "/System/Library/CoreServices/Finder.app"
            if fm.fileExists(atPath: finderPath) {
                self.addAppIfValid(path: finderPath, seen: &seenPaths, into: &found)
            }

            found.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            DispatchQueue.main.async {
                self.apps = found
                completion?()
            }
        }
    }

    private func addAppIfValid(path: String, seen: inout Set<String>, into found: inout [DiscoveredApp]) {
        guard !seen.contains(path) else { return }
        seen.insert(path)
        let url = URL(fileURLWithPath: path)
        let bundle = Bundle(url: url)
        let displayName = (bundle?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
            ?? (bundle?.object(forInfoDictionaryKey: "CFBundleName") as? String)
            ?? url.deletingPathExtension().lastPathComponent
        let bundleID = bundle?.bundleIdentifier
        let version = bundle?.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        found.append(DiscoveredApp(id: path, name: displayName, bundleIdentifier: bundleID, path: path, version: version))
    }

    public func icon(forAppPath path: String) -> NSImage {
        cacheLock.lock()
        if let cached = iconCache[path] {
            cacheLock.unlock()
            return cached
        }
        cacheLock.unlock()

        let img = NSWorkspace.shared.icon(forFile: path)
        img.size = NSSize(width: 32, height: 32)
        cacheLock.lock()
        iconCache[path] = img
        cacheLock.unlock()
        return img
    }

    public func launchApp(at path: String) {
        let url = URL(fileURLWithPath: path)
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: config) { _, error in
            if let error = error {
                NSLog("KeyCast failed to launch %@: %@", path, error.localizedDescription)
            }
        }
    }

    public func quitApp(bundleIdentifier: String?) {
        guard let bid = bundleIdentifier else { return }
        for app in NSRunningApplication.runningApplications(withBundleIdentifier: bid) {
            app.terminate()
        }
    }

    public func forceQuitApp(bundleIdentifier: String?) {
        guard let bid = bundleIdentifier else { return }
        for app in NSRunningApplication.runningApplications(withBundleIdentifier: bid) {
            app.forceTerminate()
        }
    }

    public func isRunning(bundleIdentifier: String?) -> Bool {
        guard let bid = bundleIdentifier else { return false }
        return !NSRunningApplication.runningApplications(withBundleIdentifier: bid).isEmpty
    }

    // MARK: - System Settings Panes
    public static let systemSettingsPanes: [(title: String, url: String, symbol: String, keywords: [String])] = [
        ("Wi-Fi Settings", "x-apple.systempreferences:com.apple.wifi-settings-extension", "wifi", ["network", "internet"]),
        ("Bluetooth Settings", "x-apple.systempreferences:com.apple.BluetoothSettings", "wave.3.right", ["devices", "audio"]),
        ("Network Settings", "x-apple.systempreferences:com.apple.Network-Settings.extension", "network", ["vpn", "ethernet", "dns"]),
        ("Notifications Settings", "x-apple.systempreferences:com.apple.Notifications-Settings.extension", "bell.badge", ["alerts"]),
        ("Sound Settings", "x-apple.systempreferences:com.apple.Sound-Settings.extension", "speaker.wave.3", ["audio", "volume", "mic"]),
        ("Focus Settings", "x-apple.systempreferences:com.apple.Focus-Settings.extension", "moon.fill", ["dnd", "do not disturb"]),
        ("Appearance Settings", "x-apple.systempreferences:com.apple.Appearance-Settings.extension", "circle.lefthalf.filled", ["dark mode", "light mode", "theme"]),
        ("Accessibility Settings", "x-apple.systempreferences:com.apple.Accessibility-Settings.extension", "accessibility", ["permissions", "voiceover"]),
        ("Privacy & Security Settings", "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension", "hand.raised.fill", ["permissions", "camera", "microphone", "screen recording"]),
        ("Desktop & Dock Settings", "x-apple.systempreferences:com.apple.Desktop-Settings.extension", "dock.rectangle", ["stage manager", "hot corners"]),
        ("Displays Settings", "x-apple.systempreferences:com.apple.Displays-Settings.extension", "display", ["monitor", "resolution", "brightness"]),
        ("Wallpaper Settings", "x-apple.systempreferences:com.apple.Wallpaper-Settings.extension", "photo", ["background"]),
        ("Battery Settings", "x-apple.systempreferences:com.apple.Battery-Settings.extension", "battery.100", ["power", "energy"]),
        ("Keyboard Settings", "x-apple.systempreferences:com.apple.Keyboard-Settings.extension", "keyboard", ["shortcuts", "input"]),
        ("Trackpad Settings", "x-apple.systempreferences:com.apple.Trackpad-Settings.extension", "hand.point.up.left", ["mouse", "gestures"]),
        ("Mouse Settings", "x-apple.systempreferences:com.apple.Mouse-Settings.extension", "computermouse", ["cursor", "scroll"]),
        ("Printers & Scanners Settings", "x-apple.systempreferences:com.apple.Print-Scan-Settings.extension", "printer", ["print"]),
        ("Users & Groups Settings", "x-apple.systempreferences:com.apple.Users-Groups-Settings.extension", "person.2", ["account"]),
        ("Login Items & Extensions Settings", "x-apple.systempreferences:com.apple.LoginItems-Settings.extension", "arrow.up.right.square", ["startup"]),
        ("Storage Settings", "x-apple.systempreferences:com.apple.settings.Storage", "internaldrive", ["disk", "space"]),
        ("Software Update Settings", "x-apple.systempreferences:com.apple.Software-Update-Settings.extension", "arrow.triangle.2.circlepath", ["macos", "upgrade"]),
        ("Date & Time Settings", "x-apple.systempreferences:com.apple.Date-Time-Settings.extension", "clock", ["timezone"]),
        ("Language & Region Settings", "x-apple.systempreferences:com.apple.Localization-Settings.extension", "globe", ["locale"])
    ]
}
