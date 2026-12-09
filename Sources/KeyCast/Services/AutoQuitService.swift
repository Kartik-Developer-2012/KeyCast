import Foundation
import AppKit

public struct AutoQuitRule: Identifiable, Codable, Equatable {
    public var id: String { bundleIdentifier }
    public var bundleIdentifier: String
    public var appName: String
    public var timeoutMinutes: Int
    public var isEnabled: Bool

    public init(bundleIdentifier: String, appName: String, timeoutMinutes: Int = 15, isEnabled: Bool = true) {
        self.bundleIdentifier = bundleIdentifier
        self.appName = appName
        self.timeoutMinutes = timeoutMinutes
        self.isEnabled = isEnabled
    }
}

/// Automatically quits configured background apps after an idle timeout.
public final class AutoQuitService: ObservableObject {
    public static let shared = AutoQuitService()

    @Published public private(set) var rules: [AutoQuitRule] = []
    private var lastActiveAt: [String: Date] = [:]
    private var timer: Timer?
    private let fileName = "auto_quit_rules.json"

    private init() {
        self.rules = PersistenceStore.shared.load([AutoQuitRule].self, from: fileName, defaultValue: [])
    }

    public func startMonitoring() {
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            if let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
               let bid = app.bundleIdentifier {
                self?.lastActiveAt[bid] = Date()
            }
        }

        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            self?.checkIdleApps()
        }
    }

    public func addRule(bundleIdentifier: String, appName: String, timeoutMinutes: Int = 15) {
        rules.removeAll { $0.bundleIdentifier == bundleIdentifier }
        rules.append(AutoQuitRule(bundleIdentifier: bundleIdentifier, appName: appName, timeoutMinutes: timeoutMinutes))
        save()
    }

    public func toggleRule(_ rule: AutoQuitRule) {
        guard let idx = rules.firstIndex(where: { $0.id == rule.id }) else { return }
        rules[idx].isEnabled.toggle()
        save()
    }

    public func deleteRule(_ rule: AutoQuitRule) {
        rules.removeAll { $0.id == rule.id }
        save()
    }

    private func checkIdleApps() {
        let frontBID = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        let now = Date()
        for rule in rules where rule.isEnabled {
            if rule.bundleIdentifier == frontBID {
                lastActiveAt[rule.bundleIdentifier] = now
                continue
            }
            let running = NSRunningApplication.runningApplications(withBundleIdentifier: rule.bundleIdentifier)
            guard !running.isEmpty else { continue }
            let last = lastActiveAt[rule.bundleIdentifier] ?? now
            if lastActiveAt[rule.bundleIdentifier] == nil {
                lastActiveAt[rule.bundleIdentifier] = now
                continue
            }
            if now.timeIntervalSince(last) >= TimeInterval(rule.timeoutMinutes * 60) {
                for app in running {
                    app.terminate()
                }
                lastActiveAt.removeValue(forKey: rule.bundleIdentifier)
            }
        }
    }

    private func save() {
        PersistenceStore.shared.saveAsync(rules, to: fileName)
    }
}
