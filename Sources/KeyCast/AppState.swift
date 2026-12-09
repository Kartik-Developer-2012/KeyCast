import Foundation
import AppKit
import Combine
import ServiceManagement

/// Central coordinator for KeyCast state, hotkeys, and unified root search commands.
public final class AppState: ObservableObject {
    public static let shared = AppState()

    @Published public var settings: KeyCastSettings {
        didSet {
            PersistenceStore.shared.saveAsync(settings, to: settingsFile)
            applyAppearance()
        }
    }

    @Published public var currentRoute: LauncherRoute = .root
    @Published public var searchText: String = ""
    @Published public var selectedIndex: Int = 0
    @Published public var showActionPanel: Bool = false

    // Keyboard navigation subjects for sub-views (Up/Down = +1/-1, Return = activate)
    public let navMoveSubject = PassthroughSubject<Int, Never>()
    public let navActivateSubject = PassthroughSubject<Void, Never>()

    // Focus Timer state (Free Raycast Focus)
    @Published public var focusIsRunning: Bool = false
    @Published public var focusRemainingSeconds: Int = 25 * 60
    @Published public var focusLabel: String = "Deep Work"
    private var focusTimer: Timer?

    private let settingsFile = "settings.json"
    private var hotkeyIDs: [UInt32] = []
    private var cancellables = Set<AnyCancellable>()

    private init() {
        self.settings = PersistenceStore.shared.load(KeyCastSettings.self, from: settingsFile, defaultValue: KeyCastSettings())
        applyAppearance()
    }

    public func bootstrap() {
        ApplicationDiscoveryService.shared.refresh()
        ClipboardManager.shared.startMonitoring()
        AutoQuitService.shared.startMonitoring()
        ScriptCommandsService.shared.reload()
        registerHotkeys()
    }

    public func applyAppearance() {
        DispatchQueue.main.async {
            switch self.settings.appearance {
            case .system:
                NSApp.appearance = nil
            case .light:
                NSApp.appearance = NSAppearance(named: .aqua)
            case .dark:
                NSApp.appearance = NSAppearance(named: .darkAqua)
            }
        }
    }

    public func registerHotkeys() {
        for id in hotkeyIDs {
            HotkeyManager.shared.unregister(id: id)
        }
        hotkeyIDs.removeAll()

        if let id = HotkeyManager.shared.register(config: settings.launcherHotkey, callback: {
            LauncherWindowController.shared.toggle()
        }) {
            hotkeyIDs.append(id)
        }

        if let id = HotkeyManager.shared.register(config: settings.clipboardHotkey, callback: {
            LauncherWindowController.shared.openRoute(.clipboardHistory)
        }) {
            hotkeyIDs.append(id)
        }

        if let id = HotkeyManager.shared.register(config: settings.notesHotkey, callback: {
            NotesWindowController.shared.show()
        }) {
            hotkeyIDs.append(id)
        }

        if let id = HotkeyManager.shared.register(config: settings.dictationHotkey, callback: {
            LauncherWindowController.shared.hide()
            DictationService.shared.toggleDictation()
        }) {
            hotkeyIDs.append(id)
        }

        for (cmdID, cfg) in settings.commandHotkeys {
            if let id = HotkeyManager.shared.register(config: cfg, callback: { [weak self] in
                if let cmd = self?.allRootCommands().first(where: { $0.id == cmdID }) {
                    cmd.action()
                }
            }) {
                hotkeyIDs.append(id)
            }
        }
    }

    public func setLaunchAtLogin(_ enabled: Bool) {
        settings.launchAtLogin = enabled
        if #available(macOS 13.0, *) {
            do {
                if enabled {
                    try SMAppService.mainApp.register()
                } else {
                    try SMAppService.mainApp.unregister()
                }
            } catch {
                NSLog("KeyCast SMAppService error: %@", error.localizedDescription)
            }
        }
    }

    // MARK: - Focus Timer
    public func startFocusTimer(minutes: Int = 25, label: String = "Deep Work") {
        focusTimer?.invalidate()
        focusLabel = label
        focusRemainingSeconds = minutes * 60
        focusIsRunning = true
        focusTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            if self.focusRemainingSeconds > 0 {
                self.focusRemainingSeconds -= 1
            } else {
                self.stopFocusTimer()
                HUDController.shared.show(message: "Focus Session Complete!", symbol: "checkmark.seal.fill")
            }
        }
    }

    public func stopFocusTimer() {
        focusTimer?.invalidate()
        focusTimer = nil
        focusIsRunning = false
    }

    // MARK: - Root Commands Builder
    public func allRootCommands() -> [RootCommandItem] {
        var items: [RootCommandItem] = []

        // 1. Core Utilities & Sub-views
        items.append(RootCommandItem(
            id: "builtin.clipboardHistory",
            title: "Clipboard History",
            subtitle: "Search and restore copied text, links, images, and files",
            category: .clipboard,
            keywords: ["clipboard", "paste", "copy", "history"],
            sfSymbol: "doc.on.clipboard",
            secondaryActions: [
                ContextualAction(title: "Clear Unpinned History", sfSymbol: "trash", isDestructive: true) {
                    ClipboardManager.shared.clearUnpinned()
                    HUDController.shared.show(message: "Cleared Unpinned History", symbol: "trash")
                }
            ]
        ) { [weak self] in
            self?.navigate(to: .clipboardHistory)
        })

        items.append(RootCommandItem(
            id: "builtin.pasteSequentially",
            title: "Paste Sequentially",
            subtitle: "Paste clipboard history items one by one in order",
            category: .clipboard,
            keywords: ["clipboard", "sequence", "paste"],
            sfSymbol: "list.number"
        ) {
            ClipboardManager.shared.pasteNextSequentially()
        })

        items.append(RootCommandItem(
            id: "builtin.resetPasteSequence",
            title: "Reset Paste Sequence",
            subtitle: "Restart sequential pasting from the latest item",
            category: .clipboard,
            keywords: ["clipboard", "sequence", "reset"],
            sfSymbol: "arrow.counterclockwise"
        ) {
            ClipboardManager.shared.resetPasteSequence()
        })

        items.append(RootCommandItem(
            id: "builtin.emojiPicker",
            title: "Search Emoji & Symbols",
            subtitle: "Find and paste emojis, arrows, and symbols",
            category: .utility,
            keywords: ["emoji", "symbol", "smiley", "unicode"],
            sfSymbol: "face.smiling"
        ) { [weak self] in self?.navigate(to: .emojiPicker) })

        items.append(RootCommandItem(
            id: "builtin.fileSearch",
            title: "Search Files",
            subtitle: "Find files and folders across your Mac",
            category: .utility,
            keywords: ["file", "finder", "spotlight", "document", "folder"],
            sfSymbol: "doc.text.magnifyingglass"
        ) { [weak self] in self?.navigate(to: .fileSearch) })

        items.append(RootCommandItem(
            id: "builtin.notes",
            title: "KeyCast Notes",
            subtitle: "Floating quick notes (Free plan: \(NotesManager.shared.notes.count)/\(KeyCastFreeLimits.maxFreeNotes) notes)",
            category: .note,
            keywords: ["notes", "memo", "markdown", "scratchpad"],
            sfSymbol: "note.text",
            secondaryActions: [
                ContextualAction(title: "Open Floating Notes Window", shortcutHint: "⌘⌥N", sfSymbol: "macwindow") {
                    LauncherWindowController.shared.hide()
                    NotesWindowController.shared.show()
                }
            ]
        ) { [weak self] in self?.navigate(to: .notes) })

        items.append(RootCommandItem(
            id: "builtin.snippets",
            title: "Search Snippets",
            subtitle: "Insert reusable text snippets with dynamic placeholders",
            category: .snippet,
            keywords: ["snippet", "template", "text", "paste"],
            sfSymbol: "text.badge.plus"
        ) { [weak self] in self?.navigate(to: .snippets) })

        items.append(RootCommandItem(
            id: "builtin.quicklinks",
            title: "Search Quicklinks",
            subtitle: "Open bookmarked URLs and parameterized web searches",
            category: .quicklink,
            keywords: ["quicklink", "bookmark", "url", "link"],
            sfSymbol: "link"
        ) { [weak self] in self?.navigate(to: .quicklinks) })

        items.append(RootCommandItem(
            id: "builtin.calculatorHistory",
            title: "Calculator History",
            subtitle: "View past calculations and unit conversions",
            category: .utility,
            keywords: ["calculator", "math", "history", "convert"],
            sfSymbol: "function"
        ) { [weak self] in self?.navigate(to: .calculatorHistory) })

        items.append(RootCommandItem(
            id: "builtin.switchWindows",
            title: "Switch Windows",
            subtitle: "Jump to any open application window",
            category: .utility,
            keywords: ["window", "switch", "tab", "focus"],
            sfSymbol: "macwindow.on.rectangle"
        ) { [weak self] in self?.navigate(to: .windowSwitcher) })

        items.append(RootCommandItem(
            id: "builtin.searchMenuItems",
            title: "Search Menu Bar Items",
            subtitle: "Trigger menu bar actions in the frontmost app",
            category: .utility,
            keywords: ["menu", "menubar", "command", "action"],
            sfSymbol: "menubar.rectangle"
        ) { [weak self] in self?.navigate(to: .menuBarSearch) })

        items.append(RootCommandItem(
            id: "builtin.defineWord",
            title: "Define Word",
            subtitle: "Look up definitions in macOS Dictionary",
            category: .utility,
            keywords: ["dictionary", "define", "meaning", "word"],
            sfSymbol: "book.closed"
        ) { [weak self] in self?.navigate(to: .dictionary) })

        items.append(RootCommandItem(
            id: "builtin.calendar",
            title: "My Schedule",
            subtitle: "View upcoming Calendar events and join meetings",
            category: .utility,
            keywords: ["calendar", "schedule", "meeting", "event"],
            sfSymbol: "calendar"
        ) { [weak self] in self?.navigate(to: .calendar) })

        items.append(RootCommandItem(
            id: "builtin.contacts",
            title: "Search Contacts",
            subtitle: "Find contacts and copy email or phone",
            category: .utility,
            keywords: ["contacts", "email", "phone", "person"],
            sfSymbol: "person.crop.circle"
        ) { [weak self] in self?.navigate(to: .contacts) })

        items.append(RootCommandItem(
            id: "builtin.screenshots",
            title: "Search Screenshots",
            subtitle: "Find and copy recent screenshots",
            category: .utility,
            keywords: ["screenshot", "capture", "image"],
            sfSymbol: "camera.viewfinder"
        ) { [weak self] in self?.navigate(to: .screenshots) })

        items.append(RootCommandItem(
            id: "builtin.focusTimer",
            title: focusIsRunning ? "Focus Timer (Running)" : "Start Focus Session",
            subtitle: "Stay focused with a Pomodoro / deep work timer",
            category: .utility,
            keywords: ["focus", "pomodoro", "timer", "work"],
            sfSymbol: "timer"
        ) { [weak self] in self?.navigate(to: .focusTimer) })

        items.append(RootCommandItem(
            id: "builtin.typingPractice",
            title: "Start Typing Practice",
            subtitle: "Measure your WPM and typing accuracy",
            category: .utility,
            keywords: ["typing", "wpm", "practice", "speed"],
            sfSymbol: "keyboard"
        ) { [weak self] in self?.navigate(to: .typingPractice) })

        items.append(RootCommandItem(
            id: "builtin.appleShortcuts",
            title: "Run Apple Shortcut",
            subtitle: "Browse and run macOS Shortcuts",
            category: .utility,
            keywords: ["shortcuts", "automation", "siri"],
            sfSymbol: "square.stack.3d.up"
        ) { [weak self] in self?.navigate(to: .appleShortcuts) })

        items.append(RootCommandItem(
            id: "builtin.scriptCommands",
            title: "Search Script Commands",
            subtitle: "Run custom shell, Python, or AppleScript commands",
            category: .scriptCommand,
            keywords: ["script", "shell", "bash", "python"],
            sfSymbol: "terminal"
        ) { [weak self] in self?.navigate(to: .scriptCommands) })

        items.append(RootCommandItem(
            id: "builtin.extensionStore",
            title: "Extension Store",
            subtitle: "Browse, install, and manage free community extensions",
            category: .extensionCommand,
            keywords: ["store", "extensions", "plugins", "install"],
            sfSymbol: "puzzlepiece.extension"
        ) { [weak self] in self?.navigate(to: .extensionStore) })

        items.append(RootCommandItem(
            id: "builtin.dictation",
            title: "Start Dictation",
            subtitle: "Voice-to-text dictation (⌥D)",
            category: .utility,
            keywords: ["dictate", "voice", "speech", "mic", "microphone", "whisper", "transcribe"],
            sfSymbol: "waveform"
        ) {
            let target = LauncherWindowController.shared.previousFrontmostApp
            LauncherWindowController.shared.hide()
            DictationService.shared.startDictation(targetApp: target)
        })

        items.append(RootCommandItem(
            id: "builtin.settings",
            title: "KeyCast Settings",
            subtitle: "Configure shortcuts, appearance, clipboard, and features",
            category: .settings,
            keywords: ["preferences", "settings", "config", "options"],
            sfSymbol: "gearshape"
        ) {
            LauncherWindowController.shared.hide()
            SettingsWindowController.shared.show()
        })

        // 2. Installed Applications
        for app in ApplicationDiscoveryService.shared.apps {
            let isRunning = ApplicationDiscoveryService.shared.isRunning(bundleIdentifier: app.bundleIdentifier)
            var actions: [ContextualAction] = [
                ContextualAction(title: "Show in Finder", shortcutHint: "⌘⇧F", sfSymbol: "folder") {
                    FileSearchService.shared.revealInFinder(app.path)
                },
                ContextualAction(title: "Copy Path", shortcutHint: "⌘⇧C", sfSymbol: "doc.on.doc") {
                    let pb = NSPasteboard.general
                    pb.clearContents()
                    pb.setString(app.path, forType: .string)
                    HUDController.shared.show(message: "Copied App Path", symbol: "doc.on.doc")
                }
            ]
            if isRunning {
                actions.append(ContextualAction(title: "Quit Application", shortcutHint: "⌘Q", sfSymbol: "xmark.circle", isDestructive: true) {
                    ApplicationDiscoveryService.shared.quitApp(bundleIdentifier: app.bundleIdentifier)
                })
            }
            items.append(RootCommandItem(
                id: "app.\(app.path)",
                title: app.name,
                subtitle: isRunning ? "Running Application" : "Application",
                category: .application,
                keywords: [app.bundleIdentifier ?? ""],
                appPath: app.path,
                secondaryActions: actions
            ) {
                LauncherWindowController.shared.hide()
                ApplicationDiscoveryService.shared.launchApp(at: app.path)
            })
        }

        // 3. System Settings Panes
        for pane in ApplicationDiscoveryService.systemSettingsPanes {
            items.append(RootCommandItem(
                id: "syspref.\(pane.title)",
                title: pane.title,
                subtitle: "System Settings",
                category: .systemSetting,
                keywords: pane.keywords,
                sfSymbol: pane.symbol
            ) {
                LauncherWindowController.shared.hide()
                if let url = URL(string: pane.url) {
                    NSWorkspace.shared.open(url)
                }
            })
        }

        // 4. Window Management (All Free Built-in Commands)
        for action in WindowAction.allCases {
            items.append(RootCommandItem(
                id: "wm.\(action.rawValue)",
                title: action.rawValue,
                subtitle: "Window Management",
                category: .windowManagement,
                keywords: ["window", "resize", "move", "snap", action.rawValue.lowercased()],
                sfSymbol: action.sfSymbol
            ) {
                LauncherWindowController.shared.hide()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                    WindowManagementService.shared.perform(action)
                }
            })
        }

        // 5. System Actions (All Free Built-in Commands)
        let sys = SystemActionsService.shared
        let systemCommands: [(String, String, String, [String], () -> Void)] = [
            ("sys.keepAwake", sys.isKeepAwakeActive ? "Stop Keeping Computer Awake" : "Keep Computer Awake", "Prevent Mac from sleeping", ["caffeinate", "awake", "sleep"], { sys.toggleKeepAwake() }),
            ("sys.keepAwake30", "Keep Awake for 30 Minutes", "Prevent sleep for 30 minutes", ["caffeinate", "30m"], { sys.startKeepAwake(minutes: 30) }),
            ("sys.keepAwake60", "Keep Awake for 1 Hour", "Prevent sleep for 1 hour", ["caffeinate", "1h"], { sys.startKeepAwake(minutes: 60) }),
            ("sys.toggleAppearance", "Toggle System Appearance", "Switch between Light and Dark mode", ["dark", "light", "theme"], { sys.toggleSystemAppearance() }),
            ("sys.toggleHiddenFiles", "Toggle Hidden Files", "Show or hide hidden files in Finder", ["dotfiles", "finder"], { sys.toggleHiddenFiles() }),
            ("sys.toggleStageManager", "Toggle Stage Manager", "Enable or disable macOS Stage Manager", ["stage", "windows"], { sys.toggleStageManager() }),
            ("sys.openTrash", "Open Trash", "Open Trash folder in Finder", ["bin", "trash"], { LauncherWindowController.shared.hide(); sys.openTrash() }),
            ("sys.emptyTrash", "Empty Trash", "Permanently delete items in Trash", ["bin", "clear"], { sys.emptyTrash() }),
            ("sys.ejectDisks", "Eject All Disks", "Unmount all removable drives and DMGs", ["unmount", "usb", "dmg"], { sys.ejectAllDisks() }),
            ("sys.lockScreen", "Lock Screen", "Lock your Mac display immediately", ["lock", "security"], { LauncherWindowController.shared.hide(); sys.lockScreen() }),
            ("sys.sleep", "Sleep", "Put your Mac to sleep", ["sleep", "power"], { LauncherWindowController.shared.hide(); sys.sleepMac() }),
            ("sys.sleepDisplays", "Sleep Displays", "Turn off displays without sleeping Mac", ["display", "monitor"], { LauncherWindowController.shared.hide(); sys.sleepDisplays() }),
            ("sys.screenSaver", "Show Screen Saver", "Start macOS Screen Saver", ["screensaver"], { LauncherWindowController.shared.hide(); sys.showScreenSaver() }),
            ("sys.restart", "Restart", "Restart your Mac", ["reboot", "power"], { sys.restartMac() }),
            ("sys.shutDown", "Shut Down", "Shut down your Mac", ["power off"], { sys.shutDownMac() }),
            ("sys.logOut", "Log Out", "Log out of your macOS account", ["sign out"], { sys.logOut() }),
            ("sys.vol0", "Set Volume to 0%", "Mute output volume", ["sound", "audio"], { sys.setVolume(0) }),
            ("sys.vol25", "Set Volume to 25%", "Set output volume to 25%", ["sound", "audio"], { sys.setVolume(25) }),
            ("sys.vol50", "Set Volume to 50%", "Set output volume to 50%", ["sound", "audio"], { sys.setVolume(50) }),
            ("sys.vol75", "Set Volume to 75%", "Set output volume to 75%", ["sound", "audio"], { sys.setVolume(75) }),
            ("sys.vol100", "Set Volume to 100%", "Set output volume to maximum", ["sound", "audio"], { sys.setVolume(100) }),
            ("sys.volUp", "Turn Volume Up", "Increase volume by 10%", ["sound", "louder"], { sys.adjustVolume(delta: 10) }),
            ("sys.volDown", "Turn Volume Down", "Decrease volume by 10%", ["sound", "quieter"], { sys.adjustVolume(delta: -10) }),
            ("sys.mute", "Toggle Mute", "Mute or unmute system audio", ["sound", "silent"], { sys.toggleMute() }),
            ("sys.playPause", "Play / Pause", "Toggle media playback", ["music", "spotify", "media"], { sys.sendMediaKey(16) }),
            ("sys.nextTrack", "Next Track", "Skip to next media track", ["music", "skip"], { sys.sendMediaKey(17) }),
            ("sys.prevTrack", "Previous Track", "Go to previous media track", ["music", "back"], { sys.sendMediaKey(18) }),
            ("sys.hideOtherApps", "Hide All Apps Except Frontmost", "Hide background applications", ["clean", "focus"], { LauncherWindowController.shared.hide(); sys.hideAllAppsExceptFrontmost() }),
            ("sys.unhideApps", "Unhide All Hidden Apps", "Show all hidden applications", ["show"], { sys.unhideAllApps() }),
            ("sys.quitAll", "Quit All Apps", "Terminate all open applications", ["close", "quit"], { LauncherWindowController.shared.hide(); sys.quitAllApps(exceptFrontmost: false) }),
            ("sys.quitOthers", "Quit All Apps Except Frontmost", "Terminate all background applications", ["close", "quit"], { LauncherWindowController.shared.hide(); sys.quitAllApps(exceptFrontmost: true) }),
            ("sys.restartFrontApp", "Restart Frontmost App", "Quit and reopen the active app", ["relaunch"], { LauncherWindowController.shared.hide(); sys.restartFrontmostApp() }),
            ("sys.toggleWifi", "Toggle Wi-Fi", "Turn Wi-Fi on or off", ["network", "wireless"], { sys.toggleWiFi() }),
            ("sys.toggleBluetooth", "Toggle Bluetooth", "Turn Bluetooth on or off", ["bluetooth", "wireless"], { LauncherWindowController.shared.hide(); sys.toggleBluetooth() }),
            ("sys.confetti", "Confetti", "Celebrate with a confetti burst!", ["party", "celebration"], { LauncherWindowController.shared.hide(); sys.showConfetti() })
        ]

        for (id, title, sub, kw, fn) in systemCommands {
            items.append(RootCommandItem(
                id: id,
                title: title,
                subtitle: sub,
                category: .systemAction,
                keywords: kw,
                sfSymbol: "bolt.circle",
                action: fn
            ))
        }

        // 6. Quicklinks & Built-in Web Searches
        for ql in QuicklinksManager.shared.quicklinks + QuicklinksManager.builtInWebSearches {
            items.append(RootCommandItem(
                id: "ql.\(ql.id.uuidString)",
                title: ql.name,
                subtitle: ql.link,
                category: .quicklink,
                keywords: ["open", "web", "search"],
                sfSymbol: ql.iconName
            ) { [weak self] in
                if ql.hasQueryPlaceholder {
                    self?.navigate(to: .quicklinkPrompt(ql))
                } else {
                    LauncherWindowController.shared.hide()
                    QuicklinksManager.shared.open(ql)
                }
            })
        }

        // 7. Pinned Notes in Root Search
        for note in NotesManager.shared.notes where note.isPinned {
            items.append(RootCommandItem(
                id: "note.\(note.id.uuidString)",
                title: note.displayTitle,
                subtitle: "Pinned Note",
                category: .note,
                keywords: ["note", "pinned"],
                sfSymbol: "pin.fill"
            ) {
                LauncherWindowController.shared.hide()
                NotesWindowController.shared.show(selecting: note.id)
            })
        }

        // 8. Script Commands in Root Search
        for script in ScriptCommandsService.shared.scripts {
            items.append(RootCommandItem(
                id: "script.\(script.id)",
                title: script.title,
                subtitle: script.packageName,
                category: .scriptCommand,
                keywords: ["script"],
                sfSymbol: "terminal"
            ) { [weak self] in
                if script.needsArgument {
                    self?.navigate(to: .scriptPrompt(script))
                } else {
                    ScriptCommandsService.shared.runScript(script) { output, code in
                        HUDController.shared.show(message: output.isEmpty ? "Script finished (\(code))" : output, symbol: "terminal")
                    }
                }
            })
        }

        // 9. Installed Extension Commands in Root Search
        for ext in ExtensionStoreService.shared.installed {
            for cmd in ext.commands {
                items.append(RootCommandItem(
                    id: "ext.\(ext.id).\(cmd.name)",
                    title: cmd.title,
                    subtitle: "\(ext.title) • Extension",
                    category: .extensionCommand,
                    keywords: [ext.name, ext.author],
                    sfSymbol: "puzzlepiece.extension"
                ) { [weak self] in
                    self?.navigate(to: .extensionStore)
                })
            }
        }

        return items.filter { !settings.disabledCommandIDs.contains($0.id) }
    }

    public func navigate(to route: LauncherRoute) {
        currentRoute = route
        searchText = ""
        selectedIndex = 0
        showActionPanel = false
    }

    public func popToRoot() {
        currentRoute = .root
        searchText = ""
        selectedIndex = 0
        showActionPanel = false
    }
}
