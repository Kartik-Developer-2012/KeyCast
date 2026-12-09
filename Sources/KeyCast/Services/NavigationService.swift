import Foundation
import AppKit
import ApplicationServices

public struct OpenWindowItem: Identifiable {
    public let id: String
    public let pid: pid_t
    public let appName: String
    public let windowTitle: String
    public let bundleURL: URL?
    public let windowNumber: Int
}

public struct MenuBarItemEntry: Identifiable {
    public let id = UUID()
    public let path: String
    public let title: String
    public let shortcut: String
    public let element: AXUIElement
}

/// Implements Raycast's Navigation package: Switch Windows & Search Menu Bar Items.
public final class NavigationService {
    public static let shared = NavigationService()

    public func listOpenWindows() -> [OpenWindowItem] {
        guard let infoList = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else {
            return []
        }
        let myPID = ProcessInfo.processInfo.processIdentifier
        var results: [OpenWindowItem] = []

        for info in infoList {
            guard let layer = info[kCGWindowLayer as String] as? Int, layer == 0,
                  let pid = info[kCGWindowOwnerPID as String] as? pid_t, pid != myPID,
                  let ownerName = info[kCGWindowOwnerName as String] as? String,
                  let windowNum = info[kCGWindowNumber as String] as? Int else {
                continue
            }
            let title = (info[kCGWindowName as String] as? String) ?? ""
            let bounds = info[kCGWindowBounds as String] as? [String: Any]
            let w = (bounds?["Width"] as? Double) ?? 0
            let h = (bounds?["Height"] as? Double) ?? 0
            if w < 50 || h < 50 { continue }

            let app = NSRunningApplication(processIdentifier: pid)
            results.append(OpenWindowItem(
                id: "\(pid)-\(windowNum)",
                pid: pid,
                appName: ownerName,
                windowTitle: title.isEmpty ? ownerName : title,
                bundleURL: app?.bundleURL,
                windowNumber: windowNum
            ))
        }
        return results
    }

    public func focusWindow(_ item: OpenWindowItem) {
        guard let app = NSRunningApplication(processIdentifier: item.pid) else { return }
        app.activate(options: [.activateAllWindows])

        if WindowManagementService.checkAccessibility(prompt: false) {
            let axApp = AXUIElementCreateApplication(item.pid)
            var windowsRef: CFTypeRef?
            if AXUIElementCopyAttributeValue(axApp, kAXWindowsAttribute as CFString, &windowsRef) == .success,
               let windows = windowsRef as? [AXUIElement] {
                for w in windows {
                    var titleRef: CFTypeRef?
                    AXUIElementCopyAttributeValue(w, kAXTitleAttribute as CFString, &titleRef)
                    if (titleRef as? String) == item.windowTitle {
                        AXUIElementPerformAction(w, kAXRaiseAction as CFString)
                        break
                    }
                }
            }
        }
    }

    public func listMenuBarItems(for app: NSRunningApplication?) -> [MenuBarItemEntry] {
        guard let app = app, WindowManagementService.checkAccessibility(prompt: true) else { return [] }
        let axApp = AXUIElementCreateApplication(app.processIdentifier)
        var menuBarRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(axApp, kAXMenuBarAttribute as CFString, &menuBarRef) == .success,
              let menuBar = menuBarRef else {
            return []
        }

        var items: [MenuBarItemEntry] = []
        traverseMenu(element: menuBar as! AXUIElement, prefix: [], into: &items, depth: 0)
        return items
    }

    private func traverseMenu(element: AXUIElement, prefix: [String], into items: inout [MenuBarItemEntry], depth: Int) {
        if depth > 4 || items.count > 250 { return }
        var childrenRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &childrenRef) == .success,
              let children = childrenRef as? [AXUIElement] else {
            return
        }

        for child in children {
            var titleRef: CFTypeRef?
            AXUIElementCopyAttributeValue(child, kAXTitleAttribute as CFString, &titleRef)
            let title = (titleRef as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if title == "Apple" { continue }

            var enabledRef: CFTypeRef?
            AXUIElementCopyAttributeValue(child, kAXEnabledAttribute as CFString, &enabledRef)
            let enabled = (enabledRef as? Bool) ?? true

            var subChildrenRef: CFTypeRef?
            let hasSub = AXUIElementCopyAttributeValue(child, kAXChildrenAttribute as CFString, &subChildrenRef) == .success
                && ((subChildrenRef as? [AXUIElement])?.isEmpty == false)

            if !title.isEmpty && !hasSub && enabled && depth >= 2 {
                let path = (prefix + [title]).joined(separator: " → ")
                var cmdCharRef: CFTypeRef?
                AXUIElementCopyAttributeValue(child, kAXMenuItemCmdCharAttribute as CFString, &cmdCharRef)
                let cmdChar = (cmdCharRef as? String) ?? ""
                items.append(MenuBarItemEntry(path: path, title: title, shortcut: cmdChar.isEmpty ? "" : "⌘\(cmdChar)", element: child))
            }

            if hasSub {
                let nextPrefix = title.isEmpty ? prefix : (prefix + [title])
                traverseMenu(element: child, prefix: nextPrefix, into: &items, depth: depth + 1)
            }
        }
    }

    public func pressMenuItem(_ entry: MenuBarItemEntry) {
        AXUIElementPerformAction(entry.element, kAXPressAction as CFString)
    }
}
