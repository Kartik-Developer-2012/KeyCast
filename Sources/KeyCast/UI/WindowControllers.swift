import Foundation
import AppKit
import SwiftUI
import QuartzCore

// MARK: - Floating Launcher Panel
private final class KeyCastPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

public final class LauncherWindowController: NSObject, NSWindowDelegate {
    public static let shared = LauncherWindowController()

    private var panel: KeyCastPanel?
    public private(set) var previousFrontmostApp: NSRunningApplication?

    public func toggle() {
        if let p = panel, p.isVisible {
            hide()
        } else {
            show()
        }
    }

    public func openRoute(_ route: LauncherRoute) {
        AppState.shared.navigate(to: route)
        show()
    }

    public func show() {
        if let front = NSWorkspace.shared.frontmostApplication,
           front.bundleIdentifier != Bundle.main.bundleIdentifier {
            previousFrontmostApp = front
        }

        if panel == nil {
            createPanel()
        }
        guard let panel = panel else { return }

        // Position centered horizontally, upper-third vertically on active screen
        let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main ?? NSScreen.screens[0]
        let width: CGFloat = 750
        let isCompactBar = AppState.shared.settings.windowMode == .compact
            && AppState.shared.currentRoute == .root
            && AppState.shared.searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let height: CGFloat = isCompactBar ? 64 : 480
        let x = screen.frame.midX - width / 2
        let topY = screen.frame.midY + 240
        panel.setFrame(NSRect(x: x, y: topY - height, width: width, height: height), display: true)

        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }

    public func updateLayoutHeight(isCompactBar: Bool) {
        guard let panel = panel, panel.isVisible else { return }
        let targetHeight: CGFloat = isCompactBar ? 64 : 480
        if abs(panel.frame.height - targetHeight) < 1 { return }
        var frame = panel.frame
        let topY = frame.maxY
        frame.size.height = targetHeight
        frame.origin.y = topY - targetHeight
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.14
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().setFrame(frame, display: true)
        }
    }

    public func hide() {
        panel?.orderOut(nil)
        if AppState.shared.settings.clearSearchOnClose {
            AppState.shared.popToRoot()
        }
    }

    public func hideAndPasteToPreviousApp() {
        let targetApp = previousFrontmostApp
        hide()
        targetApp?.activate(options: [])
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            if WindowManagementService.checkAccessibility(prompt: false) {
                let src = CGEventSource(stateID: .hidSystemState)
                let vKey: CGKeyCode = 9 // 'v'
                let down = CGEvent(keyboardEventSource: src, virtualKey: vKey, keyDown: true)
                down?.flags = .maskCommand
                let up = CGEvent(keyboardEventSource: src, virtualKey: vKey, keyDown: false)
                up?.flags = .maskCommand
                down?.post(tap: .cghidEventTap)
                up?.post(tap: .cghidEventTap)
            } else {
                HUDController.shared.show(message: "Copied (Grant Accessibility for Auto-Paste)", symbol: "doc.on.clipboard")
            }
        }
    }

    private func createPanel() {
        let p = KeyCastPanel(
            contentRect: NSRect(x: 0, y: 0, width: 750, height: 480),
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false
        )
        p.isFloatingPanel = true
        p.level = .floating
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.isMovableByWindowBackground = true
        p.backgroundColor = .clear
        p.isOpaque = false
        p.hasShadow = true
        p.delegate = self

        let rootContainer: NSView
        if #available(macOS 26.0, *) {
            let glass = NSGlassEffectView()
            glass.cornerRadius = 18
            glass.tintColor = NSColor(calibratedRed: 0.04, green: 0.04, blue: 0.05, alpha: 0.68)
            rootContainer = glass
        } else {
            let vev = NSVisualEffectView()
            vev.material = .hudWindow
            vev.state = .active
            vev.blendingMode = .behindWindow
            vev.appearance = NSAppearance(named: .darkAqua)
            vev.wantsLayer = true
            vev.layer?.cornerRadius = 18
            vev.layer?.masksToBounds = true
            vev.layer?.backgroundColor = NSColor(calibratedRed: 0.06, green: 0.06, blue: 0.08, alpha: 0.55).cgColor
            rootContainer = vev
        }

        let hosting = NSHostingView(rootView: LauncherRootView().environmentObject(AppState.shared))
        hosting.translatesAutoresizingMaskIntoConstraints = false
        rootContainer.addSubview(hosting)
        NSLayoutConstraint.activate([
            hosting.leadingAnchor.constraint(equalTo: rootContainer.leadingAnchor),
            hosting.trailingAnchor.constraint(equalTo: rootContainer.trailingAnchor),
            hosting.topAnchor.constraint(equalTo: rootContainer.topAnchor),
            hosting.bottomAnchor.constraint(equalTo: rootContainer.bottomAnchor)
        ])

        p.contentView = rootContainer
        self.panel = p
    }

    public func windowDidResignKey(_ notification: Notification) {
        if panel?.isVisible == true {
            hide()
        }
    }
}

// MARK: - HUD Notification Pill
public final class HUDController {
    public static let shared = HUDController()
    private var window: NSWindow?
    private var hideWorkItem: DispatchWorkItem?

    public func show(message: String, symbol: String = "checkmark.circle.fill") {
        DispatchQueue.main.async {
            self.hideWorkItem?.cancel()
            if self.window == nil {
                let w = NSWindow(
                    contentRect: NSRect(x: 0, y: 0, width: 280, height: 44),
                    styleMask: [.borderless],
                    backing: .buffered,
                    defer: false
                )
                w.level = .statusBar
                w.isOpaque = false
                w.backgroundColor = .clear
                w.ignoresMouseEvents = true
                w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
                self.window = w
            }
            guard let w = self.window else { return }
            let view = HStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.system(size: 14, weight: .semibold))
                Text(message)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.ultraThickMaterial, in: Capsule())
            .overlay(Capsule().stroke(Color.primary.opacity(0.12), lineWidth: 0.5))

            let hosting = NSHostingView(rootView: view)
            let size = hosting.fittingSize
            let screen = NSScreen.main ?? NSScreen.screens[0]
            w.setFrame(NSRect(x: screen.frame.midX - size.width / 2, y: screen.visibleFrame.minY + 60, width: max(160, size.width), height: 42), display: true)
            w.contentView = hosting
            w.alphaValue = 1
            w.orderFrontRegardless()

            let work = DispatchWorkItem { [weak w] in
                NSAnimationContext.runAnimationGroup { ctx in
                    ctx.duration = 0.25
                    w?.animator().alphaValue = 0
                } completionHandler: {
                    w?.orderOut(nil)
                }
            }
            self.hideWorkItem = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.6, execute: work)
        }
    }
}

// MARK: - Confetti Overlay
public final class ConfettiController {
    public static let shared = ConfettiController()
    private var window: NSWindow?

    public func burst() {
        DispatchQueue.main.async {
            let screen = NSScreen.main ?? NSScreen.screens[0]
            let w = NSWindow(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
            w.level = .screenSaver
            w.backgroundColor = .clear
            w.isOpaque = false
            w.ignoresMouseEvents = true

            let hostView = NSView(frame: screen.frame)
            hostView.wantsLayer = true

            let emitter = CAEmitterLayer()
            emitter.emitterPosition = CGPoint(x: screen.frame.width / 2, y: screen.frame.height + 10)
            emitter.emitterShape = .line
            emitter.emitterSize = CGSize(width: screen.frame.width, height: 2)

            let colors: [NSColor] = [.systemRed, .systemBlue, .systemGreen, .systemYellow, .systemPink, .systemPurple, .systemOrange]
            emitter.emitterCells = colors.map { color in
                let cell = CAEmitterCell()
                cell.birthRate = 22
                cell.lifetime = 3.5
                cell.velocity = 280
                cell.velocityRange = 120
                cell.emissionLongitude = .pi
                cell.emissionRange = .pi / 4
                cell.spin = 3.5
                cell.spinRange = 2.0
                cell.scale = 0.45
                cell.color = color.cgColor
                let img = NSImage(size: NSSize(width: 14, height: 8))
                img.lockFocus()
                NSColor.white.setFill()
                NSBezierPath(rect: NSRect(x: 0, y: 0, width: 14, height: 8)).fill()
                img.unlockFocus()
                cell.contents = img.cgImage(forProposedRect: nil, context: nil, hints: nil)
                return cell
            }

            hostView.layer?.addSublayer(emitter)
            w.contentView = hostView
            w.orderFrontRegardless()
            self.window = w

            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                emitter.birthRate = 0
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 4.2) {
                w.orderOut(nil)
                self.window = nil
            }
        }
    }
}

// MARK: - Settings Window Controller
public final class SettingsWindowController {
    public static let shared = SettingsWindowController()
    private var window: NSWindow?

    public func show() {
        if window == nil {
            let w = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 820, height: 560),
                styleMask: [.titled, .closable, .miniaturizable, .resizable],
                backing: .buffered,
                defer: false
            )
            w.title = "KeyCast Settings"
            w.center()
            w.isReleasedWhenClosed = false
            w.backgroundColor = NSColor(calibratedRed: 0.078, green: 0.078, blue: 0.086, alpha: 1.0)
            w.titlebarAppearsTransparent = true
            w.contentView = NSHostingView(rootView: SettingsView().environmentObject(AppState.shared))
            self.window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

// MARK: - Floating Notes Window Controller
public final class NotesWindowController {
    public static let shared = NotesWindowController()
    private var window: NSWindow?

    public func show(selecting noteID: UUID? = nil) {
        if window == nil {
            let w = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 640, height: 440),
                styleMask: [.titled, .closable, .miniaturizable, .resizable],
                backing: .buffered,
                defer: false
            )
            w.title = "KeyCast Notes"
            w.level = .floating
            w.center()
            w.isReleasedWhenClosed = false
            w.contentView = NSHostingView(rootView: NotesStandaloneView(initialNoteID: noteID))
            self.window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}
