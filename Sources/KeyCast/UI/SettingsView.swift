import SwiftUI
import AppKit
import EventKit

private final class SettingsVM: ObservableObject {
    @Published var selectedTab: SettingsView.SettingsTab = .general
    @Published var sidebarSearch: String = ""
    @Published var history: [SettingsView.SettingsTab] = [.general]
    @Published var historyIndex: Int = 0

    func select(_ tab: SettingsView.SettingsTab) {
        guard tab != selectedTab else { return }
        if historyIndex < history.count - 1 {
            history = Array(history.prefix(historyIndex + 1))
        }
        history.append(tab)
        historyIndex = history.count - 1
        selectedTab = tab
    }

    var canGoBack: Bool { historyIndex > 0 }
    var canGoForward: Bool { historyIndex < history.count - 1 }

    func goBack() {
        guard canGoBack else { return }
        historyIndex -= 1
        selectedTab = history[historyIndex]
    }

    func goForward() {
        guard canGoForward else { return }
        historyIndex += 1
        selectedTab = history[historyIndex]
    }
}

private final class HotkeyRecorderVM: ObservableObject {
    @Published var isRecording = false
    var monitor: Any?
}

public struct SettingsView: View {
    @EnvironmentObject var appState: AppState
    @StateObject private var vm = SettingsVM()

    enum SettingsTab: String, CaseIterable, Identifiable {
        // Core
        case general = "General"
        case shortcuts = "Shortcuts"
        case advanced = "Advanced"
        case about = "About"
        // Extensions / Features
        case appleShortcuts = "Apple Shortcuts"
        case applications = "Applications"
        case calculator = "Calculator"
        case calendar = "Calendar"
        case clipboard = "Clipboard History"
        case contacts = "Contacts"
        case developer = "Developer"
        case dictionary = "Dictionary"
        case emoji = "Emoji & Symbols"
        case fileSearch = "File Search"
        case navigation = "Navigation"
        case notes = "Notes"
        case quicklinks = "Quicklinks"
        case screenshots = "Screenshots"
        case scriptCommands = "Script Commands"
        case snippets = "Snippets"
        case windowMgmt = "Window Management"

        var id: String { rawValue }

        var isCore: Bool {
            switch self {
            case .general, .shortcuts, .advanced, .about: return true
            default: return false
            }
        }

        var icon: String {
            switch self {
            case .general: return "gearshape.fill"
            case .shortcuts: return "command"
            case .advanced: return "wrench.and.screwdriver.fill"
            case .about: return "info.circle.fill"
            case .appleShortcuts: return "square.stack.3d.up.fill"
            case .applications: return "square.grid.2x2.fill"
            case .calculator: return "plus.forwardslash.minus"
            case .calendar: return "calendar"
            case .clipboard: return "doc.on.clipboard.fill"
            case .contacts: return "person.crop.circle.fill"
            case .developer: return "hammer.fill"
            case .dictionary: return "book.closed.fill"
            case .emoji: return "face.smiling.fill"
            case .fileSearch: return "doc.text.magnifyingglass"
            case .navigation: return "macwindow.on.rectangle"
            case .notes: return "note.text"
            case .quicklinks: return "link"
            case .screenshots: return "camera.viewfinder"
            case .scriptCommands: return "terminal.fill"
            case .snippets: return "text.badge.plus"
            case .windowMgmt: return "rectangle.split.2x2.fill"
            }
        }

        var badgeColor: Color {
            switch self {
            case .general, .advanced, .about: return .gray
            case .shortcuts: return .indigo
            case .appleShortcuts: return .pink
            case .applications: return .blue
            case .calculator: return .orange
            case .calendar: return .red
            case .clipboard: return .orange
            case .contacts: return .green
            case .developer: return .teal
            case .dictionary: return .brown
            case .emoji: return .yellow
            case .fileSearch: return .blue
            case .navigation: return .cyan
            case .notes: return .yellow
            case .quicklinks: return .cyan
            case .screenshots: return .purple
            case .scriptCommands: return .green
            case .snippets: return .pink
            case .windowMgmt: return .purple
            }
        }

        var hasWarning: Bool {
            switch self {
            case .windowMgmt:
                return !WindowManagementService.checkAccessibility(prompt: false)
            case .calendar:
                let s = EKEventStore.authorizationStatus(for: .event)
                return s != .fullAccess
            default:
                return false
            }
        }
    }

    private var coreTabs: [SettingsTab] {
        filterTabs(SettingsTab.allCases.filter(\.isCore))
    }

    private var featureTabs: [SettingsTab] {
        filterTabs(SettingsTab.allCases.filter { !$0.isCore })
    }

    private func filterTabs(_ tabs: [SettingsTab]) -> [SettingsTab] {
        let q = vm.sidebarSearch.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty { return tabs }
        return tabs.filter { $0.rawValue.localizedCaseInsensitiveContains(q) }
    }

    public var body: some View {
        HStack(spacing: 0) {
            // Left Sidebar
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                    TextField("Search settings...", text: $vm.sidebarSearch)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12.5))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(Color(red: 0.118, green: 0.118, blue: 0.125), in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.08), lineWidth: 0.5))
                .padding(.horizontal, 12)
                .padding(.top, 14)
                .padding(.bottom, 10)

                ScrollView {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(coreTabs) { tab in
                            sidebarRow(tab)
                        }

                        if !coreTabs.isEmpty && !featureTabs.isEmpty {
                            Rectangle()
                                .fill(Color.white.opacity(0.08))
                                .frame(height: 1)
                                .padding(.vertical, 8)
                                .padding(.horizontal, 12)
                        }

                        ForEach(featureTabs) { tab in
                            sidebarRow(tab)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.bottom, 16)
                }
            }
            .frame(width: 230)
            .background(Color(red: 0.094, green: 0.094, blue: 0.102))

            Rectangle()
                .fill(Color.white.opacity(0.08))
                .frame(width: 1)

            // Right Detail Area
            VStack(spacing: 0) {
                // Navigation Header Bar (< > Title)
                HStack(spacing: 12) {
                    HStack(spacing: 4) {
                        Button(action: { vm.goBack() }) {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 12, weight: .semibold))
                                .frame(width: 24, height: 24)
                                .background(Color.primary.opacity(0.06), in: Circle())
                        }
                        .buttonStyle(.plain)
                        .disabled(!vm.canGoBack)
                        .opacity(vm.canGoBack ? 1 : 0.4)

                        Button(action: { vm.goForward() }) {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .semibold))
                                .frame(width: 24, height: 24)
                                .background(Color.primary.opacity(0.06), in: Circle())
                        }
                        .buttonStyle(.plain)
                        .disabled(!vm.canGoForward)
                        .opacity(vm.canGoForward ? 1 : 0.4)
                    }

                    Text(vm.selectedTab.rawValue)
                        .font(.system(size: 15, weight: .semibold))

                    Spacer()
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)

                Divider()

                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        detailBody
                    }
                    .padding(24)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .background(Color(red: 0.078, green: 0.078, blue: 0.086))
        }
        .background(Color(red: 0.078, green: 0.078, blue: 0.086))
        .frame(width: 860, height: 600)
    }

    private func sidebarRow(_ tab: SettingsTab) -> some View {
        let active = vm.selectedTab == tab
        return Button(action: { vm.select(tab) }) {
            HStack(spacing: 9) {
                if tab.isCore {
                    Image(systemName: tab.icon)
                        .font(.system(size: 13))
                        .foregroundColor(active ? .white : Color(red: 0.557, green: 0.557, blue: 0.576))
                        .frame(width: 20, height: 20)
                } else {
                    PremiumIconBadge(symbol: tab.icon, color: tab.badgeColor, size: 20)
                }

                Text(tab.rawValue)
                    .font(.system(size: 13, weight: active ? .medium : .regular))
                    .foregroundColor(active ? .white : Color(red: 0.78, green: 0.78, blue: 0.80))
                    .lineLimit(1)

                Spacer()

                if tab.hasWarning {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 11))
                        .foregroundColor(.orange)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(active ? Color(red: 0.165, green: 0.165, blue: 0.176) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var detailBody: some View {
        switch vm.selectedTab {
        case .general: generalPane
        case .shortcuts: shortcutsPane
        case .advanced: advancedPane
        case .about: aboutPane
        case .clipboard: clipboardPane
        case .windowMgmt: windowMgmtPane
        case .calculator: calculatorPane
        case .fileSearch: fileSearchPane
        case .notes: notesPane
        case .snippets: snippetsPane
        case .quicklinks: quicklinksPane
        case .scriptCommands: scriptCommandsPane
        case .developer: developerPane
        case .calendar: calendarPane
        case .applications: applicationsPane
        default: genericFeaturePane(vm.selectedTab)
        }
    }

    // MARK: - General Pane (Matching Screenshot 1)
    private var generalPane: some View {
        VStack(alignment: .leading, spacing: 18) {
            SettingsCard {
                SettingsRow(title: "Open at Login") {
                    Toggle("", isOn: Binding(
                        get: { appState.settings.launchAtLogin },
                        set: { appState.setLaunchAtLogin($0) }
                    ))
                    .toggleStyle(.switch)
                    .labelsHidden()
                }
                Divider()
                SettingsRow(title: "Show In Menu Bar") {
                    Toggle("", isOn: $appState.settings.showInMenuBar)
                        .toggleStyle(.switch)
                        .labelsHidden()
                }
                Divider()
                SettingsRow(title: "Clear Search on Close") {
                    Toggle("", isOn: $appState.settings.clearSearchOnClose)
                        .toggleStyle(.switch)
                        .labelsHidden()
                }
                Divider()
                HotkeyRecorderRow(title: "KeyCast Hotkey", config: $appState.settings.launcherHotkey) {
                    appState.registerHotkeys()
                }
            }

            Text("Appearance")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.secondary)
                .padding(.top, 4)

            SettingsCard {
                SettingsRow(title: "Follow System Appearance") {
                    Toggle("", isOn: Binding(
                        get: { appState.settings.appearance == .system },
                        set: { appState.settings.appearance = $0 ? .system : .dark }
                    ))
                    .toggleStyle(.switch)
                    .labelsHidden()
                }
                Divider()
                SettingsRow(title: "Theme") {
                    Picker("", selection: $appState.settings.appearance) {
                        ForEach(AppearanceMode.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 160)
                }
                Divider()
                SettingsRow(title: "Interface Size", subtitle: "Adjust the size of the KeyCast interface") {
                    HStack(spacing: 4) {
                        sizeButton(.small, fontSize: 11)
                        sizeButton(.medium, fontSize: 13)
                        sizeButton(.large, fontSize: 15)
                    }
                    .padding(3)
                    .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 7))
                }
            }

            SettingsCard {
                HStack(alignment: .top, spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Window Mode")
                            .font(.system(size: 13, weight: .medium))
                        Text("Choose your preferred mode when opening KeyCast")
                            .font(.system(size: 11.5))
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    HStack(spacing: 12) {
                        windowModeCard(.compact)
                        windowModeCard(.standard)
                    }
                }
                .padding(14)
            }
        }
    }

    private func sizeButton(_ size: InterfaceSize, fontSize: CGFloat) -> some View {
        let active = appState.settings.interfaceSize == size
        return Button(action: { appState.settings.interfaceSize = size }) {
            Text("Aa")
                .font(.system(size: fontSize, weight: .medium))
                .frame(width: 28, height: 24)
                .background(active ? Color.primary.opacity(0.16) : Color.clear, in: RoundedRectangle(cornerRadius: 5))
        }
        .buttonStyle(.plain)
    }

    private func windowModeCard(_ mode: LauncherWindowMode) -> some View {
        let active = appState.settings.windowMode == mode
        return Button(action: { appState.settings.windowMode = mode }) {
            VStack(spacing: 6) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(
                            LinearGradient(
                                colors: mode == .compact
                                    ? [Color.gray.opacity(0.35), Color.black.opacity(0.55)]
                                    : [Color.blue.opacity(0.45), Color.indigo.opacity(0.6)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 112, height: 66)

                    if mode == .compact {
                        RoundedRectangle(cornerRadius: 5)
                            .fill(Color.black.opacity(0.65))
                            .frame(width: 82, height: 14)
                    } else {
                        RoundedRectangle(cornerRadius: 6)
                            .fill(Color.black.opacity(0.65))
                            .frame(width: 82, height: 42)
                    }
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(active ? KeyCastTheme.accent : Color.primary.opacity(0.14), lineWidth: active ? 2 : 1)
                )

                Text(mode.title)
                    .font(.system(size: 11.5, weight: active ? .semibold : .regular))
                    .foregroundColor(active ? .primary : .secondary)
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: - Shortcuts Pane
    private var shortcutsPane: some View {
        SettingsCard {
            HotkeyRecorderRow(title: "Toggle KeyCast Launcher", config: $appState.settings.launcherHotkey) {
                appState.registerHotkeys()
            }
            Divider()
            HotkeyRecorderRow(title: "Open Clipboard History", config: $appState.settings.clipboardHotkey) {
                appState.registerHotkeys()
            }
            Divider()
            HotkeyRecorderRow(title: "Open KeyCast Notes", config: $appState.settings.notesHotkey) {
                appState.registerHotkeys()
            }
            Divider()
            HotkeyRecorderRow(title: "Toggle Voice Dictation", config: $appState.settings.dictationHotkey) {
                appState.registerHotkeys()
            }
        }
    }

    // MARK: - Clipboard Pane
    private var clipboardPane: some View {
        VStack(alignment: .leading, spacing: 14) {
            SettingsCard {
                SettingsRow(title: "Enable Clipboard History") {
                    Toggle("", isOn: $appState.settings.clipboardEnabled).toggleStyle(.switch).labelsHidden()
                }
                Divider()
                SettingsRow(title: "Keep History For", subtitle: "Free plan supports up to 3 months") {
                    Picker("", selection: $appState.settings.clipboardRetention) {
                        ForEach(KeyCastFreeLimits.allowedRetentionDays) { r in
                            Text(r.title).tag(r)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 140)
                }
                Divider()
                SettingsRow(title: "Paste Directly to Active App") {
                    Toggle("", isOn: $appState.settings.clipboardPasteDirectly).toggleStyle(.switch).labelsHidden()
                }
                Divider()
                SettingsRow(title: "Ignore Password Managers & Concealed Data") {
                    Toggle("", isOn: $appState.settings.clipboardIgnoreSensitive).toggleStyle(.switch).labelsHidden()
                }
            }

            SettingsCard {
                SettingsRow(title: "Stored Entries", subtitle: "\(ClipboardManager.shared.entries.count) items saved locally") {
                    HStack(spacing: 8) {
                        Button("Clear Unpinned") { ClipboardManager.shared.clearUnpinned() }
                        Button("Clear All", role: .destructive) { ClipboardManager.shared.clearAll() }
                    }
                }
            }
        }
    }

    // MARK: - Window Management Pane
    private var windowMgmtPane: some View {
        let trusted = WindowManagementService.checkAccessibility(prompt: false)
        return VStack(alignment: .leading, spacing: 14) {
            if !trusted {
                SettingsCard {
                    HStack(spacing: 12) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundColor(.orange)
                        Text("Window Management requires Accessibility access to move and resize windows.")
                            .font(.system(size: 12.5))
                        Spacer()
                        Button("Grant Access") {
                            _ = WindowManagementService.checkAccessibility(prompt: true)
                        }
                        .buttonStyle(KeyCastPrimaryButtonStyle(color: KeyCastTheme.accentBlue))
                    }
                    .padding(14)
                }
            }
            SettingsCard {
                SettingsRow(title: "Inner Gap") {
                    Stepper("\(appState.settings.windowInnerGap) px", value: $appState.settings.windowInnerGap, in: 0...40, step: 2)
                }
                Divider()
                SettingsRow(title: "Outer Gap") {
                    Stepper("\(appState.settings.windowOuterGap) px", value: $appState.settings.windowOuterGap, in: 0...40, step: 2)
                }
                Divider()
                SettingsRow(title: "Almost Maximize Size") {
                    Picker("", selection: $appState.settings.windowAlmostMaximizePercent) {
                        Text("60%").tag(0.6)
                        Text("70%").tag(0.7)
                        Text("80%").tag(0.8)
                        Text("90%").tag(0.9)
                    }
                    .labelsHidden()
                    .frame(width: 100)
                }
            }
        }
    }

    private var calculatorPane: some View {
        SettingsCard {
            SettingsRow(title: "Inline Calculator & Conversions") {
                Toggle("", isOn: $appState.settings.calculatorEnabled).toggleStyle(.switch).labelsHidden()
            }
            Divider()
            SettingsRow(title: "Save Calculator History") {
                Toggle("", isOn: $appState.settings.calculatorSaveHistory).toggleStyle(.switch).labelsHidden()
            }
        }
    }

    private var fileSearchPane: some View {
        SettingsCard {
            VStack(alignment: .leading, spacing: 8) {
                Text("Indexed Folders").font(.system(size: 13, weight: .medium))
                ForEach(appState.settings.fileSearchPaths, id: \.self) { p in
                    Text(p).font(.system(size: 12, design: .monospaced)).foregroundColor(.secondary)
                }
            }
            .padding(14)
        }
    }

    private var notesPane: some View {
        SettingsCard {
            SettingsRow(title: "Free Plan Note Limit", subtitle: "\(NotesManager.shared.notes.count) of \(KeyCastFreeLimits.maxFreeNotes) notes used") {
                Button("Open Notes") { NotesWindowController.shared.show() }
            }
        }
    }

    private var snippetsPane: some View {
        SettingsCard {
            SettingsRow(title: "Saved Snippets", subtitle: "Dynamic placeholders: {date}, {time}, {clipboard}, {uuid}") {
                Text("\(SnippetsManager.shared.snippets.count)").foregroundColor(.secondary)
            }
        }
    }

    private var quicklinksPane: some View {
        SettingsCard {
            SettingsRow(title: "Saved Quicklinks", subtitle: "Use {query} for parameterized web searches") {
                Text("\(QuicklinksManager.shared.quicklinks.count)").foregroundColor(.secondary)
            }
        }
    }

    private var scriptCommandsPane: some View {
        SettingsCard {
            SettingsRow(title: "Script Directories", subtitle: appState.settings.scriptCommandDirectories.joined(separator: ", ")) {
                Button("Reload") {
                    ScriptCommandsService.shared.reload()
                    HUDController.shared.show(message: "Reloaded Scripts", symbol: "arrow.clockwise")
                }
            }
        }
    }

    private var developerPane: some View {
        SettingsCard {
            SettingsRow(title: "Extensions Directory", subtitle: ExtensionStoreService.shared.extensionsDirectory.path) {
                Button("Open in Finder") {
                    NSWorkspace.shared.open(ExtensionStoreService.shared.extensionsDirectory)
                }
            }
        }
    }

    private var calendarPane: some View {
        let status = EKEventStore.authorizationStatus(for: .event)
        return SettingsCard {
            SettingsRow(title: "Calendar Access", subtitle: status == .fullAccess ? "Granted" : "Not granted") {
                if status != .fullAccess {
                    Button("Request Access") {
                        AppleIntegrationsService.shared.fetchUpcomingEvents { _, _ in }
                    }
                    .buttonStyle(KeyCastPrimaryButtonStyle(color: KeyCastTheme.accentBlue))
                } else {
                    Image(systemName: "checkmark.circle.fill").foregroundColor(.green)
                }
            }
        }
    }

    private var advancedPane: some View {
        SettingsCard {
            SettingsRow(title: "KeyCast Data Folder", subtitle: PersistenceStore.shared.baseDirectory.path) {
                Button("Reveal in Finder") {
                    NSWorkspace.shared.open(PersistenceStore.shared.baseDirectory)
                }
            }
        }
    }

    private var aboutPane: some View {
        SettingsCard {
            HStack(spacing: 14) {
                KeyCastLogoView(size: 52, cornerRadius: 12)
                VStack(alignment: .leading, spacing: 4) {
                    Text("KeyCast 1.0.0").font(.headline)
                    Text("Native macOS Productivity Launcher • Raycast Free-Plan Parity")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Spacer()
            }
            .padding(14)
        }
    }

    private var applicationsPane: some View {
        ApplicationsAutoQuitPane()
    }

    private func genericFeaturePane(_ tab: SettingsTab) -> some View {
        SettingsCard {
            SettingsRow(title: "\(tab.rawValue) Enabled", subtitle: "Available in KeyCast Free") {
                Image(systemName: "checkmark.circle.fill").foregroundColor(.green)
            }
        }
    }
}

private struct SettingsCard<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content
        }
        .background(Color(red: 0.118, green: 0.118, blue: 0.125), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 0.75))
    }
}

private struct SettingsRow<Trailing: View>: View {
    let title: String
    var subtitle: String? = nil
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13, weight: .medium))
                if let sub = subtitle {
                    Text(sub).font(.system(size: 11.5)).foregroundColor(.secondary)
                }
            }
            Spacer()
            trailing
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
    }
}

private struct HotkeyRecorderRow: View {
    let title: String
    @Binding var config: HotkeyConfig
    let onChange: () -> Void
    @StateObject private var vm = HotkeyRecorderVM()

    var body: some View {
        SettingsRow(title: title) {
            Button(vm.isRecording ? "Press Shortcut..." : config.displayString) {
                if vm.isRecording { stopRecording() } else { startRecording() }
            }
            .buttonStyle(KeyCastSecondaryButtonStyle())
        }
        .onDisappear { stopRecording() }
    }

    private func startRecording() {
        vm.isRecording = true
        vm.monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let mods = HotkeyManager.carbonModifiers(from: event.modifierFlags)
            guard mods != 0 else { return event }
            let code = UInt32(event.keyCode)
            let display = HotkeyManager.displayString(keyCode: code, modifiers: mods)
            config = HotkeyConfig(keyCode: code, modifiers: mods, displayString: display)
            stopRecording()
            onChange()
            return nil
        }
    }

    private func stopRecording() {
        vm.isRecording = false
        if let m = vm.monitor {
            NSEvent.removeMonitor(m)
            vm.monitor = nil
        }
    }
}

private struct ApplicationsAutoQuitPane: View {
    @ObservedObject var autoQuit = AutoQuitService.shared
    @ObservedObject var appDiscovery = ApplicationDiscoveryService.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SettingsCard {
                SettingsRow(title: "Auto-Quit Idle Applications", subtitle: "Automatically quit selected apps after 15 minutes in the background") {
                    Text("\(autoQuit.rules.count) rule(s)").foregroundColor(.secondary)
                }
            }

            if !autoQuit.rules.isEmpty {
                SettingsCard {
                    ForEach(autoQuit.rules) { rule in
                        SettingsRow(title: rule.appName, subtitle: "Quit after \(rule.timeoutMinutes) min idle") {
                            HStack(spacing: 8) {
                                Toggle("", isOn: Binding(
                                    get: { rule.isEnabled },
                                    set: { _ in autoQuit.toggleRule(rule) }
                                ))
                                .toggleStyle(.switch)
                                .labelsHidden()
                                Button {
                                    autoQuit.deleteRule(rule)
                                } label: {
                                    Image(systemName: "trash")
                                }
                                .buttonStyle(KeyCastSecondaryButtonStyle(isDestructive: true))
                            }
                        }
                        Divider()
                    }
                }
            }

            SettingsCard {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Add Application Rule").font(.system(size: 12.5, weight: .semibold)).padding(.bottom, 2)
                    ScrollView {
                        LazyVStack(spacing: 4) {
                            ForEach(appDiscovery.apps.prefix(25)) { app in
                                if let bid = app.bundleIdentifier {
                                    HStack {
                                        Image(nsImage: appDiscovery.icon(forAppPath: app.path)).resizable().frame(width: 18, height: 18)
                                        Text(app.name).font(.system(size: 12.5))
                                        Spacer()
                                        Button("+ 15m Auto-Quit") {
                                            autoQuit.addRule(bundleIdentifier: bid, appName: app.name, timeoutMinutes: 15)
                                        }
                                        .buttonStyle(KeyCastSecondaryButtonStyle())
                                    }
                                    .padding(.vertical, 2)
                                }
                            }
                        }
                    }
                    .frame(height: 180)
                }
                .padding(14)
            }
        }
    }
}
