import Foundation
import AppKit
import IOKit.pwr_mgt

/// Implements all Free-tier Raycast System Actions using native macOS APIs.
public final class SystemActionsService: ObservableObject {
    public static let shared = SystemActionsService()

    @Published public private(set) var isKeepAwakeActive: Bool = false
    @Published public private(set) var keepAwakeEndDate: Date? = nil

    private var assertionID: IOPMAssertionID = 0
    private var keepAwakeTimer: Timer?

    // MARK: - Keep Awake (Caffeinate)
    public func toggleKeepAwake(minutes: Int? = nil) {
        if isKeepAwakeActive {
            stopKeepAwake()
        } else {
            startKeepAwake(minutes: minutes)
        }
    }

    public func startKeepAwake(minutes: Int? = nil) {
        stopKeepAwake()
        let reason = "KeyCast Keep Computer Awake" as CFString
        let result = IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            reason,
            &assertionID
        )
        if result == kIOReturnSuccess {
            isKeepAwakeActive = true
            if let mins = minutes {
                keepAwakeEndDate = Date().addingTimeInterval(TimeInterval(mins * 60))
                keepAwakeTimer = Timer.scheduledTimer(withTimeInterval: TimeInterval(mins * 60), repeats: false) { [weak self] _ in
                    self?.stopKeepAwake()
                }
                HUDController.shared.show(message: "Keeping Awake for \(mins)m", symbol: "cup.and.saucer.fill")
            } else {
                keepAwakeEndDate = nil
                HUDController.shared.show(message: "Keeping Computer Awake", symbol: "cup.and.saucer.fill")
            }
        }
    }

    public func stopKeepAwake() {
        keepAwakeTimer?.invalidate()
        keepAwakeTimer = nil
        if isKeepAwakeActive {
            IOPMAssertionRelease(assertionID)
            assertionID = 0
            isKeepAwakeActive = false
            keepAwakeEndDate = nil
            HUDController.shared.show(message: "Stopped Keeping Awake", symbol: "moon.zzz")
        }
    }

    // MARK: - Appearance, Hidden Files, Stage Manager
    public func toggleSystemAppearance() {
        runAppleScript(#"tell application "System Events" to tell appearance preferences to set dark mode to not dark mode"#)
        HUDController.shared.show(message: "Toggled Appearance", symbol: "circle.lefthalf.filled")
    }

    public func toggleHiddenFiles() {
        let current = UserDefaults(suiteName: "com.apple.finder")?.bool(forKey: "AppleShowAllFiles") ?? false
        let next = !current
        runProcess("/usr/bin/defaults", ["write", "com.apple.finder", "AppleShowAllFiles", "-bool", next ? "true" : "false"])
        runProcess("/usr/bin/killall", ["Finder"])
        HUDController.shared.show(message: next ? "Showing Hidden Files" : "Hiding Hidden Files", symbol: "eye")
    }

    public func toggleStageManager() {
        let current = UserDefaults(suiteName: "com.apple.WindowManager")?.bool(forKey: "GloballyEnabled") ?? false
        let next = !current
        runProcess("/usr/bin/defaults", ["write", "com.apple.WindowManager", "GloballyEnabled", "-bool", next ? "true" : "false"])
        HUDController.shared.show(message: next ? "Stage Manager On" : "Stage Manager Off", symbol: "squares.leading.rectangle")
    }

    // MARK: - Trash & Disks
    public func openTrash() {
        let trashURL = FileManager.default.urls(for: .trashDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory() + "/.Trash")
        NSWorkspace.shared.open(trashURL)
    }

    public func emptyTrash() {
        runAppleScript(#"tell application "Finder" to empty trash"#)
        HUDController.shared.show(message: "Emptied Trash", symbol: "trash")
    }

    public func ejectAllDisks() {
        let keys: [URLResourceKey] = [.volumeIsEjectableKey, .volumeIsRemovableKey]
        let urls = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: keys, options: [.skipHiddenVolumes]) ?? []
        var count = 0
        for url in urls {
            if let vals = try? url.resourceValues(forKeys: Set(keys)),
               (vals.volumeIsEjectable == true || vals.volumeIsRemovable == true) {
                try? NSWorkspace.shared.unmountAndEjectDevice(at: url)
                count += 1
            }
        }
        HUDController.shared.show(message: count > 0 ? "Ejected \(count) Disk(s)" : "No Ejectable Disks", symbol: "eject")
    }

    // MARK: - Power & Lock
    public func lockScreen() {
        runProcess("/usr/bin/pmset", ["displaysleepnow"])
    }

    public func sleepDisplays() {
        runProcess("/usr/bin/pmset", ["displaysleepnow"])
    }

    public func sleepMac() {
        runAppleScript(#"tell application "System Events" to sleep"#)
    }

    public func showScreenSaver() {
        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Library/CoreServices/ScreenSaverEngine.app"))
    }

    public func restartMac() {
        confirmAction(title: "Restart Mac?", message: "Are you sure you want to restart your Mac?") {
            self.runAppleScript(#"tell application "System Events" to restart"#)
        }
    }

    public func shutDownMac() {
        confirmAction(title: "Shut Down Mac?", message: "Are you sure you want to shut down your Mac?") {
            self.runAppleScript(#"tell application "System Events" to shut down"#)
        }
    }

    public func logOut() {
        confirmAction(title: "Log Out?", message: "Are you sure you want to log out of your macOS session?") {
            self.runAppleScript(#"tell application "System Events" to log out"#)
        }
    }

    // MARK: - Volume & Media
    public func setVolume(_ percent: Int) {
        let clamped = max(0, min(100, percent))
        runAppleScript("set volume output volume \(clamped)")
        HUDController.shared.show(message: "Volume \(clamped)%", symbol: clamped == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill")
    }

    public func adjustVolume(delta: Int) {
        let script = """
        set cur to output volume of (get volume settings)
        set nxt to cur + (\(delta))
        if nxt > 100 then set nxt to 100
        if nxt < 0 then set nxt to 0
        set volume output volume nxt
        """
        runAppleScript(script)
    }

    public func toggleMute() {
        let script = """
        set m to output muted of (get volume settings)
        set volume output muted (not m)
        """
        runAppleScript(script)
        HUDController.shared.show(message: "Toggled Mute", symbol: "speaker.slash")
    }

    public func sendMediaKey(_ keyCode: Int32) {
        // NX_KEYTYPE_PLAY = 16, NX_KEYTYPE_NEXT = 17, NX_KEYTYPE_PREVIOUS = 18
        func post(down: Bool) {
            let flags = NSEvent.ModifierFlags(rawValue: down ? 0xa00 : 0xb00)
            let data1 = Int((keyCode << 16) | (down ? 0xa00 : 0xb00))
            if let ev = NSEvent.otherEvent(
                with: .systemDefined,
                location: .zero,
                modifierFlags: flags,
                timestamp: 0,
                windowNumber: 0,
                context: nil,
                subtype: 8,
                data1: data1,
                data2: -1
            ) {
                ev.cgEvent?.post(tap: .cghidEventTap)
            }
        }
        post(down: true)
        post(down: false)
    }

    // MARK: - Apps & Desktop
    public func showDesktop() {
        let url = URL(fileURLWithPath: "/System/Applications/Mission Control.app")
        NSWorkspace.shared.open(url)
    }

    public func hideAllAppsExceptFrontmost() {
        let front = LauncherWindowController.shared.previousFrontmostApp
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular {
            if app != front && app.bundleIdentifier != Bundle.main.bundleIdentifier {
                app.hide()
            }
        }
        HUDController.shared.show(message: "Hid Other Apps", symbol: "eye.slash")
    }

    public func unhideAllApps() {
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular {
            app.unhide()
        }
        HUDController.shared.show(message: "Unhid All Apps", symbol: "eye")
    }

    public func quitAllApps(exceptFrontmost: Bool) {
        let front = LauncherWindowController.shared.previousFrontmostApp
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular {
            if app.bundleIdentifier == Bundle.main.bundleIdentifier || app.bundleIdentifier == "com.apple.finder" {
                continue
            }
            if exceptFrontmost && app == front { continue }
            app.terminate()
        }
        HUDController.shared.show(message: exceptFrontmost ? "Quit Other Apps" : "Quit All Apps", symbol: "xmark.circle")
    }

    public func restartFrontmostApp() {
        guard let front = LauncherWindowController.shared.previousFrontmostApp,
              let url = front.bundleURL else { return }
        front.terminate()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    public func toggleWiFi() {
        DispatchQueue.global(qos: .userInitiated).async {
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/sbin/networksetup")
            proc.arguments = ["-getairportpower", "en0"]
            let pipe = Pipe()
            proc.standardOutput = pipe
            try? proc.run()
            proc.waitUntilExit()
            let out = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            let isOn = out.contains("On")
            self.runProcess("/usr/sbin/networksetup", ["-setairportpower", "en0", isOn ? "off" : "on"])
            DispatchQueue.main.async {
                HUDController.shared.show(message: isOn ? "Wi-Fi Turned Off" : "Wi-Fi Turned On", symbol: "wifi")
            }
        }
    }

    public func toggleBluetooth() {
        let blueutilPaths = ["/opt/homebrew/bin/blueutil", "/usr/local/bin/blueutil"]
        if let path = blueutilPaths.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) {
            DispatchQueue.global(qos: .userInitiated).async {
                let check = Process()
                check.executableURL = URL(fileURLWithPath: path)
                check.arguments = ["--power"]
                let pipe = Pipe()
                check.standardOutput = pipe
                try? check.run()
                check.waitUntilExit()
                let out = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "1"
                let next = (out == "1") ? "0" : "1"
                self.runProcess(path, ["--power", next])
                DispatchQueue.main.async {
                    HUDController.shared.show(message: next == "1" ? "Bluetooth Turned On" : "Bluetooth Turned Off", symbol: "wave.3.right")
                }
            }
        } else {
            if let url = URL(string: "x-apple.systempreferences:com.apple.BluetoothSettings") {
                NSWorkspace.shared.open(url)
                HUDController.shared.show(message: "Opened Bluetooth Settings", symbol: "wave.3.right")
            }
        }
    }

    public func showConfetti() {
        ConfettiController.shared.burst()
    }

    // MARK: - Helpers
    private func confirmAction(title: String, message: String, onConfirm: @escaping () -> Void) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Confirm")
        alert.addButton(withTitle: "Cancel")
        if alert.runModal() == .alertFirstButtonReturn {
            onConfirm()
        }
    }

    private func runAppleScript(_ source: String) {
        DispatchQueue.global(qos: .userInitiated).async {
            var error: NSDictionary?
            if let script = NSAppleScript(source: source) {
                script.executeAndReturnError(&error)
            }
        }
    }

    private func runProcess(_ path: String, _ args: [String]) {
        DispatchQueue.global(qos: .userInitiated).async {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: path)
            p.arguments = args
            try? p.run()
            p.waitUntilExit()
        }
    }
}
