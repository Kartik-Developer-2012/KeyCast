import AppKit
import SwiftUI

final class KeyCastAppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        AppState.shared.bootstrap()
        setupStatusBarItem()
        // Open launcher briefly on first launch so user sees it immediately
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            LauncherWindowController.shared.show()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        LauncherWindowController.shared.show()
        return true
    }

    private func setupStatusBarItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            button.image = NSImage(systemSymbolName: "k.square.fill", accessibilityDescription: "KeyCast")
            button.image?.isTemplate = true
        }
        let menu = NSMenu()
        menu.addItem(withTitle: "Open KeyCast", action: #selector(openLauncher), keyEquivalent: "")
        menu.addItem(withTitle: "Clipboard History", action: #selector(openClipboard), keyEquivalent: "")
        menu.addItem(withTitle: "KeyCast Notes", action: #selector(openNotes), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Settings...", action: #selector(openSettings), keyEquivalent: ",")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit KeyCast", action: #selector(quitApp), keyEquivalent: "q")
        item.menu = menu
        self.statusItem = item
    }

    @objc private func openLauncher() {
        LauncherWindowController.shared.openRoute(.root)
    }

    @objc private func openClipboard() {
        LauncherWindowController.shared.openRoute(.clipboardHistory)
    }

    @objc private func openNotes() {
        NotesWindowController.shared.show()
    }

    @objc private func openSettings() {
        SettingsWindowController.shared.show()
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}

let app = NSApplication.shared
let delegate = KeyCastAppDelegate()
app.delegate = delegate
app.run()
