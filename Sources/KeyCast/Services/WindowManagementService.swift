import Foundation
import AppKit
import ApplicationServices

public enum WindowAction: String, CaseIterable, Identifiable {
    case maximize = "Maximize"
    case almostMaximize = "Almost Maximize"
    case reasonableSize = "Reasonable Size"
    case restore = "Restore"
    case center = "Center"
    case centerHalf = "Center Half"
    case leftHalf = "Left Half"
    case rightHalf = "Right Half"
    case topHalf = "Top Half"
    case bottomHalf = "Bottom Half"
    case maximizeHeight = "Maximize Height"
    case maximizeWidth = "Maximize Width"
    case firstThird = "First Third"
    case centerThird = "Center Third"
    case lastThird = "Last Third"
    case firstTwoThirds = "First Two Thirds"
    case centerTwoThirds = "Center Two Thirds"
    case lastTwoThirds = "Last Two Thirds"
    case topThird = "Top Third"
    case middleThird = "Middle Third"
    case bottomThird = "Bottom Third"
    case topTwoThirds = "Top Two Thirds"
    case bottomTwoThirds = "Bottom Two Thirds"
    case topLeftQuarter = "Top Left Quarter"
    case topRightQuarter = "Top Right Quarter"
    case bottomLeftQuarter = "Bottom Left Quarter"
    case bottomRightQuarter = "Bottom Right Quarter"
    case firstFourth = "First Fourth"
    case secondFourth = "Second Fourth"
    case thirdFourth = "Third Fourth"
    case lastFourth = "Last Fourth"
    case firstThreeFourths = "First Three Fourths"
    case centerThreeFourths = "Center Three Fourths"
    case lastThreeFourths = "Last Three Fourths"
    case topLeftSixth = "Top Left Sixth"
    case topCenterSixth = "Top Center Sixth"
    case topRightSixth = "Top Right Sixth"
    case bottomLeftSixth = "Bottom Left Sixth"
    case bottomCenterSixth = "Bottom Center Sixth"
    case bottomRightSixth = "Bottom Right Sixth"
    case makeLarger = "Make Larger"
    case makeSmaller = "Make Smaller"
    case nudgeLeft = "Nudge Left"
    case nudgeRight = "Nudge Right"
    case nudgeUp = "Nudge Up"
    case nudgeDown = "Nudge Down"
    case moveLeft = "Move Left"
    case moveRight = "Move Right"
    case moveTop = "Move Top"
    case moveBottom = "Move Bottom"
    case moveNextDisplay = "Move to Next Display"
    case movePreviousDisplay = "Move to Previous Display"
    case minimize = "Minimize"
    case minimizeOnDisplay = "Minimize on This Display"

    public var id: String { rawValue }

    public var sfSymbol: String {
        switch self {
        case .maximize, .almostMaximize, .reasonableSize: return "arrow.up.left.and.arrow.down.right"
        case .restore: return "arrow.uturn.backward.square"
        case .center, .centerHalf: return "rectangle.center.inset.filled"
        case .leftHalf: return "rectangle.lefthalf.filled"
        case .rightHalf: return "rectangle.righthalf.filled"
        case .topHalf: return "rectangle.tophalf.filled"
        case .bottomHalf: return "rectangle.bottomhalf.filled"
        case .maximizeHeight: return "arrow.up.and.down"
        case .maximizeWidth: return "arrow.left.and.right"
        case .minimize, .minimizeOnDisplay: return "minus.rectangle"
        case .moveNextDisplay, .movePreviousDisplay: return "display.2"
        default: return "uiwindow.split.2x1"
        }
    }
}

/// Manages macOS windows via AXUIElement using the same coordinate system as Raycast Free.
public final class WindowManagementService {
    public static let shared = WindowManagementService()

    private var savedFrames: [String: CGRect] = [:]

    public static func checkAccessibility(prompt: Bool) -> Bool {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: prompt] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    public func perform(_ action: WindowAction, targetApp: NSRunningApplication? = nil) {
        guard Self.checkAccessibility(prompt: true) else {
            HUDController.shared.show(message: "Grant Accessibility in System Settings", symbol: "hand.raised")
            return
        }

        if action == .minimizeOnDisplay {
            minimizeAllOnActiveDisplay()
            return
        }

        let app = targetApp ?? LauncherWindowController.shared.previousFrontmostApp ?? NSWorkspace.shared.frontmostApplication
        guard let app = app else {
            HUDController.shared.show(message: "No Active Window", symbol: "macwindow")
            return
        }

        let axApp = AXUIElementCreateApplication(app.processIdentifier)
        var focusedWindowRef: CFTypeRef?
        let err = AXUIElementCopyAttributeValue(axApp, kAXFocusedWindowAttribute as CFString, &focusedWindowRef)
        guard err == .success, let windowElement = focusedWindowRef else {
            HUDController.shared.show(message: "No Focused Window", symbol: "macwindow")
            return
        }
        let window = windowElement as! AXUIElement

        if action == .minimize {
            AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanTrue)
            return
        }

        guard let currentFrame = getFrame(of: window) else { return }
        let windowKey = "\(app.processIdentifier)-\(titleOf(window) ?? "main")"

        if action == .restore {
            if let prev = savedFrames[windowKey] {
                setFrame(prev, on: window)
            } else {
                HUDController.shared.show(message: "No Previous Frame", symbol: "arrow.uturn.backward")
            }
            return
        }

        // Save current frame before mutating
        if savedFrames[windowKey] == nil {
            savedFrames[windowKey] = currentFrame
        }

        let screens = NSScreen.screens
        guard !screens.isEmpty else { return }
        let primaryHeight = screens[0].frame.height

        // Convert AX top-left coordinates to Cocoa bottom-left to find the screen
        let currentScreen = screenForAXFrame(currentFrame, primaryHeight: primaryHeight) ?? NSScreen.main ?? screens[0]

        if action == .moveNextDisplay || action == .movePreviousDisplay {
            guard screens.count > 1, let idx = screens.firstIndex(of: currentScreen) else {
                HUDController.shared.show(message: "Single Display Connected", symbol: "display")
                return
            }
            let nextIdx = action == .moveNextDisplay ? (idx + 1) % screens.count : (idx - 1 + screens.count) % screens.count
            let destScreen = screens[nextIdx]
            let destAX = axVisibleFrame(for: destScreen, primaryHeight: primaryHeight)
            let srcAX = axVisibleFrame(for: currentScreen, primaryHeight: primaryHeight)
            let relX = (currentFrame.origin.x - srcAX.origin.x) / max(1, srcAX.width)
            let relY = (currentFrame.origin.y - srcAX.origin.y) / max(1, srcAX.height)
            let newW = min(currentFrame.width, destAX.width)
            let newH = min(currentFrame.height, destAX.height)
            let newX = destAX.origin.x + relX * destAX.width
            let newY = destAX.origin.y + relY * destAX.height
            setFrame(CGRect(x: newX, y: newY, width: newW, height: newH), on: window)
            return
        }

        let area = axVisibleFrame(for: currentScreen, primaryHeight: primaryHeight)
        let settings = AppState.shared.settings
        let outer = CGFloat(settings.windowOuterGap)
        let inner = CGFloat(settings.windowInnerGap)
        let usable = area.insetBy(dx: outer, dy: outer)

        let target = computeTargetFrame(
            action: action,
            current: currentFrame,
            usable: usable,
            innerGap: inner,
            almostPercent: CGFloat(settings.windowAlmostMaximizePercent)
        )
        savedFrames[windowKey] = currentFrame
        setFrame(target, on: window)
    }

    private func computeTargetFrame(action: WindowAction, current: CGRect, usable u: CGRect, innerGap g: CGFloat, almostPercent: CGFloat) -> CGRect {
        let halfW = (u.width - g) / 2.0
        let halfH = (u.height - g) / 2.0
        let thirdW = (u.width - 2 * g) / 3.0
        let thirdH = (u.height - 2 * g) / 3.0
        let fourthW = (u.width - 3 * g) / 4.0

        switch action {
        case .maximize:
            return u
        case .almostMaximize:
            let w = u.width * almostPercent
            let h = u.height * almostPercent
            return CGRect(x: u.midX - w / 2, y: u.midY - h / 2, width: w, height: h)
        case .reasonableSize:
            let w = min(1024, u.width * 0.6)
            let h = min(900, u.height * 0.6)
            return CGRect(x: u.midX - w / 2, y: u.midY - h / 2, width: w, height: h)
        case .center:
            return CGRect(x: u.midX - current.width / 2, y: u.midY - current.height / 2, width: current.width, height: current.height)
        case .centerHalf:
            let w = halfW
            return CGRect(x: u.midX - w / 2, y: u.minY, width: w, height: u.height)
        case .leftHalf:
            return CGRect(x: u.minX, y: u.minY, width: halfW, height: u.height)
        case .rightHalf:
            return CGRect(x: u.minX + halfW + g, y: u.minY, width: halfW, height: u.height)
        case .topHalf:
            return CGRect(x: u.minX, y: u.minY, width: u.width, height: halfH)
        case .bottomHalf:
            return CGRect(x: u.minX, y: u.minY + halfH + g, width: u.width, height: halfH)
        case .maximizeHeight:
            return CGRect(x: current.minX, y: u.minY, width: current.width, height: u.height)
        case .maximizeWidth:
            return CGRect(x: u.minX, y: current.minY, width: u.width, height: current.height)
        case .firstThird:
            return CGRect(x: u.minX, y: u.minY, width: thirdW, height: u.height)
        case .centerThird:
            return CGRect(x: u.minX + thirdW + g, y: u.minY, width: thirdW, height: u.height)
        case .lastThird:
            return CGRect(x: u.minX + 2 * (thirdW + g), y: u.minY, width: thirdW, height: u.height)
        case .firstTwoThirds:
            return CGRect(x: u.minX, y: u.minY, width: 2 * thirdW + g, height: u.height)
        case .centerTwoThirds:
            let w = 2 * thirdW + g
            return CGRect(x: u.midX - w / 2, y: u.minY, width: w, height: u.height)
        case .lastTwoThirds:
            let w = 2 * thirdW + g
            return CGRect(x: u.maxX - w, y: u.minY, width: w, height: u.height)
        case .topThird:
            return CGRect(x: u.minX, y: u.minY, width: u.width, height: thirdH)
        case .middleThird:
            return CGRect(x: u.minX, y: u.minY + thirdH + g, width: u.width, height: thirdH)
        case .bottomThird:
            return CGRect(x: u.minX, y: u.minY + 2 * (thirdH + g), width: u.width, height: thirdH)
        case .topTwoThirds:
            return CGRect(x: u.minX, y: u.minY, width: u.width, height: 2 * thirdH + g)
        case .bottomTwoThirds:
            let h = 2 * thirdH + g
            return CGRect(x: u.minX, y: u.maxY - h, width: u.width, height: h)
        case .topLeftQuarter:
            return CGRect(x: u.minX, y: u.minY, width: halfW, height: halfH)
        case .topRightQuarter:
            return CGRect(x: u.minX + halfW + g, y: u.minY, width: halfW, height: halfH)
        case .bottomLeftQuarter:
            return CGRect(x: u.minX, y: u.minY + halfH + g, width: halfW, height: halfH)
        case .bottomRightQuarter:
            return CGRect(x: u.minX + halfW + g, y: u.minY + halfH + g, width: halfW, height: halfH)
        case .firstFourth:
            return CGRect(x: u.minX, y: u.minY, width: fourthW, height: u.height)
        case .secondFourth:
            return CGRect(x: u.minX + fourthW + g, y: u.minY, width: fourthW, height: u.height)
        case .thirdFourth:
            return CGRect(x: u.minX + 2 * (fourthW + g), y: u.minY, width: fourthW, height: u.height)
        case .lastFourth:
            return CGRect(x: u.minX + 3 * (fourthW + g), y: u.minY, width: fourthW, height: u.height)
        case .firstThreeFourths:
            return CGRect(x: u.minX, y: u.minY, width: 3 * fourthW + 2 * g, height: u.height)
        case .centerThreeFourths:
            let w = 3 * fourthW + 2 * g
            return CGRect(x: u.midX - w / 2, y: u.minY, width: w, height: u.height)
        case .lastThreeFourths:
            let w = 3 * fourthW + 2 * g
            return CGRect(x: u.maxX - w, y: u.minY, width: w, height: u.height)
        case .topLeftSixth:
            return CGRect(x: u.minX, y: u.minY, width: thirdW, height: halfH)
        case .topCenterSixth:
            return CGRect(x: u.minX + thirdW + g, y: u.minY, width: thirdW, height: halfH)
        case .topRightSixth:
            return CGRect(x: u.minX + 2 * (thirdW + g), y: u.minY, width: thirdW, height: halfH)
        case .bottomLeftSixth:
            return CGRect(x: u.minX, y: u.minY + halfH + g, width: thirdW, height: halfH)
        case .bottomCenterSixth:
            return CGRect(x: u.minX + thirdW + g, y: u.minY + halfH + g, width: thirdW, height: halfH)
        case .bottomRightSixth:
            return CGRect(x: u.minX + 2 * (thirdW + g), y: u.minY + halfH + g, width: thirdW, height: halfH)
        case .makeLarger:
            let dw: CGFloat = 40
            let dh: CGFloat = 40
            return current.insetBy(dx: -dw, dy: -dh).intersection(u)
        case .makeSmaller:
            let newW = max(320, current.width - 80)
            let newH = max(240, current.height - 80)
            return CGRect(x: current.midX - newW / 2, y: current.midY - newH / 2, width: newW, height: newH)
        case .nudgeLeft:
            return current.offsetBy(dx: -30, dy: 0)
        case .nudgeRight:
            return current.offsetBy(dx: 30, dy: 0)
        case .nudgeUp:
            return current.offsetBy(dx: 0, dy: -30)
        case .nudgeDown:
            return current.offsetBy(dx: 0, dy: 30)
        case .moveLeft:
            return CGRect(x: u.minX, y: current.minY, width: current.width, height: current.height)
        case .moveRight:
            return CGRect(x: u.maxX - current.width, y: current.minY, width: current.width, height: current.height)
        case .moveTop:
            return CGRect(x: current.minX, y: u.minY, width: current.width, height: current.height)
        case .moveBottom:
            return CGRect(x: current.minX, y: u.maxY - current.height, width: current.width, height: current.height)
        case .restore, .minimize, .minimizeOnDisplay, .moveNextDisplay, .movePreviousDisplay:
            return current
        }
    }

    private func minimizeAllOnActiveDisplay() {
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular && app.bundleIdentifier != Bundle.main.bundleIdentifier {
            let axApp = AXUIElementCreateApplication(app.processIdentifier)
            var windowsRef: CFTypeRef?
            if AXUIElementCopyAttributeValue(axApp, kAXWindowsAttribute as CFString, &windowsRef) == .success,
               let windows = windowsRef as? [AXUIElement] {
                for w in windows {
                    AXUIElementSetAttributeValue(w, kAXMinimizedAttribute as CFString, kCFBooleanTrue)
                }
            }
        }
    }

    private func axVisibleFrame(for screen: NSScreen, primaryHeight: CGFloat) -> CGRect {
        let vf = screen.visibleFrame
        let axY = primaryHeight - vf.maxY
        return CGRect(x: vf.origin.x, y: axY, width: vf.width, height: vf.height)
    }

    private func screenForAXFrame(_ axFrame: CGRect, primaryHeight: CGFloat) -> NSScreen? {
        let center = CGPoint(x: axFrame.midX, y: primaryHeight - axFrame.midY)
        return NSScreen.screens.first { $0.frame.contains(center) }
    }

    private func getFrame(of window: AXUIElement) -> CGRect? {
        var posRef: CFTypeRef?
        var sizeRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, kAXPositionAttribute as CFString, &posRef) == .success,
              AXUIElementCopyAttributeValue(window, kAXSizeAttribute as CFString, &sizeRef) == .success else {
            return nil
        }
        var pos = CGPoint.zero
        var size = CGSize.zero
        AXValueGetValue(posRef as! AXValue, .cgPoint, &pos)
        AXValueGetValue(sizeRef as! AXValue, .cgSize, &size)
        return CGRect(origin: pos, size: size)
    }

    private func setFrame(_ frame: CGRect, on window: AXUIElement) {
        var origin = frame.origin
        var size = frame.size
        if let posVal = AXValueCreate(.cgPoint, &origin) {
            AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, posVal)
        }
        if let sizeVal = AXValueCreate(.cgSize, &size) {
            AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, sizeVal)
        }
    }

    private func titleOf(_ window: AXUIElement) -> String? {
        var ref: CFTypeRef?
        if AXUIElementCopyAttributeValue(window, kAXTitleAttribute as CFString, &ref) == .success {
            return ref as? String
        }
        return nil
    }
}
