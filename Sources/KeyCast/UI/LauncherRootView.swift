import SwiftUI
import AppKit

private final class LauncherRootVM: ObservableObject {
    var eventMonitor: Any?
}

public struct LauncherRootView: View {
    @EnvironmentObject var appState: AppState
    @ObservedObject var appDiscovery = ApplicationDiscoveryService.shared
    @StateObject private var vm = LauncherRootVM()

    public init() {}

    // Liquid Glass crimson + obsidian palette matching the KeyCast K logo
    private let bgDark = Color.clear
    private let rowSelectedDark = Color(red: 1.0, green: 0.118, blue: 0.176).opacity(0.16)
    private let pillBgDark = Color.white.opacity(0.08)
    private let subtitleGray = Color.white.opacity(0.55)

    private var isCompactBar: Bool {
        appState.settings.windowMode == .compact
            && appState.currentRoute == .root
            && appState.searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Top Search Bar
            HStack(spacing: 12) {
                    if appState.currentRoute != .root {
                        Button(action: { appState.popToRoot() }) {
                            Image(systemName: "arrow.left")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(subtitleGray)
                                .frame(width: 24, height: 24)
                                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
                        }
                        .buttonStyle(.plain)
                    } else {
                        KeyCastLogoView(size: 24, cornerRadius: 6)
                    }

                    TextField(searchPlaceholder, text: $appState.searchText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 17, weight: .regular))
                        .foregroundColor(.white)
                        .onSubmit { handlePrimarySubmit() }
                        .onChange(of: appState.searchText) { _, _ in
                            appState.selectedIndex = 0
                            LauncherWindowController.shared.updateLayoutHeight(isCompactBar: isCompactBar)
                        }

                    if !appState.searchText.isEmpty {
                        Button(action: { appState.searchText = "" }) {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(subtitleGray)
                        }
                        .buttonStyle(.plain)
                    }

                    if isCompactBar {
                        // Compact Mode Right-Side Featured Command Pill (matching Screenshot 2)
                        if let featured = filteredCommands.first {
                            Button(action: { executeItem(featured) }) {
                                HStack(spacing: 9) {
                                    PremiumIconBadge(
                                        symbol: featured.sfSymbol ?? "doc.on.clipboard.fill",
                                        color: PremiumIconBadge.color(for: featured.category, id: featured.id),
                                        size: 24
                                    )
                                    VStack(alignment: .leading, spacing: 1) {
                                        HStack(spacing: 6) {
                                            Text(featured.title)
                                                .font(.system(size: 12.5, weight: .semibold))
                                                .foregroundColor(.white)
                                                .lineLimit(1)
                                            Text("KeyCast")
                                                .font(.system(size: 11.5))
                                                .foregroundColor(subtitleGray)
                                        }
                                        Text("Open Command ↵")
                                            .font(.system(size: 11))
                                            .foregroundColor(subtitleGray)
                                    }
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(pillBgDark, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .stroke(Color.white.opacity(0.09), lineWidth: 0.6)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    } else if appState.focusIsRunning {
                        HStack(spacing: 4) {
                            Image(systemName: "timer")
                            Text(formatTimer(appState.focusRemainingSeconds))
                                .monospacedDigit()
                        }
                        .font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.accentColor.opacity(0.25), in: Capsule())
                    } else if appState.currentRoute == .root {
                        HStack(spacing: 5) {
                            Text("Settings")
                                .font(.system(size: 11.5))
                                .foregroundColor(subtitleGray)
                            Text("⌘,")
                                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                                .foregroundColor(subtitleGray)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 4))
                        }
                        .onTapGesture {
                            LauncherWindowController.shared.hide()
                            SettingsWindowController.shared.show()
                        }
                    }
                }
                .padding(.horizontal, 16)
                .frame(height: 64)

                if !isCompactBar {
                    Rectangle()
                        .fill(Color.white.opacity(0.08))
                        .frame(height: 1)

                    ZStack(alignment: .bottomTrailing) {
                        routeContent
                            .frame(maxWidth: .infinity, maxHeight: .infinity)

                        if appState.showActionPanel && appState.currentRoute == .root {
                            actionPanelOverlay
                                .padding(.bottom, 8)
                        }
                    }

                    // Dedicated non-overlapping Footer Bar (no list text can bleed behind it)
                    Rectangle()
                        .fill(Color.white.opacity(0.07))
                        .frame(height: 1)

                    HStack {
                        Button(action: {
                            LauncherWindowController.shared.hide()
                            SettingsWindowController.shared.show()
                        }) {
                            Image(systemName: "line.3.horizontal")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(subtitleGray)
                                .frame(width: 26, height: 26)
                                .background(Color.white.opacity(0.08), in: Circle())
                                .overlay(Circle().stroke(Color.white.opacity(0.12), lineWidth: 0.6))
                        }
                        .buttonStyle(.plain)

                        Spacer()

                        HStack(spacing: 10) {
                            if appState.currentRoute == .root {
                                HStack(spacing: 6) {
                                    Text("Open Command")
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundColor(.white)
                                    keycap("↵")
                                }
                                .onTapGesture { handlePrimarySubmit() }

                                Rectangle()
                                    .fill(Color.white.opacity(0.14))
                                    .frame(width: 1, height: 14)

                                HStack(spacing: 5) {
                                    Text("Actions")
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundColor(subtitleGray)
                                    keycap("⌘")
                                    keycap("K")
                                }
                                .onTapGesture { appState.showActionPanel.toggle() }
                            } else {
                                HStack(spacing: 6) {
                                    Text("Back to Search")
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundColor(subtitleGray)
                                    keycap("Esc")
                                }
                                .onTapGesture { appState.popToRoot() }
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(Color.white.opacity(0.08), in: Capsule())
                        .overlay(Capsule().stroke(Color.white.opacity(0.14), lineWidth: 0.6))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                }
        }
        .background(bgDark)
        .onAppear {
            installKeyMonitor()
            LauncherWindowController.shared.updateLayoutHeight(isCompactBar: isCompactBar)
        }
        .onDisappear { removeKeyMonitor() }
        .onChange(of: appState.currentRoute) { _, _ in
            LauncherWindowController.shared.updateLayoutHeight(isCompactBar: isCompactBar)
        }
        .onChange(of: appState.settings.windowMode) { _, _ in
            LauncherWindowController.shared.updateLayoutHeight(isCompactBar: isCompactBar)
        }
    }

    private var searchPlaceholder: String {
        switch appState.currentRoute {
        case .root: return "Search for apps or commands..."
        case .clipboardHistory: return "Search clipboard history..."
        case .emojiPicker: return "Search emoji & symbols..."
        case .fileSearch: return "Search files and folders..."
        case .notes: return "Search notes..."
        case .snippets: return "Search snippets..."
        case .quicklinks: return "Search quicklinks..."
        case .calculatorHistory: return "Filter calculator history..."
        case .windowSwitcher: return "Search open windows..."
        case .menuBarSearch: return "Search menu bar items..."
        case .dictionary: return "Type a word to define..."
        case .calendar: return "Search upcoming events..."
        case .contacts: return "Search contacts..."
        case .screenshots: return "Search screenshots..."
        case .focusTimer: return "Focus timer..."
        case .typingPractice: return "Typing practice..."
        case .scriptCommands: return "Search script commands..."
        case .extensionStore: return "Search Raycast Store extensions..."
        case .appleShortcuts: return "Search Apple Shortcuts..."
        case .quicklinkPrompt(let ql): return "Enter query for \(ql.name)..."
        case .scriptPrompt(let sc): return sc.argumentPlaceholder ?? "Enter argument for \(sc.title)..."
        }
    }

    @ViewBuilder
    private var routeContent: some View {
        switch appState.currentRoute {
        case .root: rootListView
        case .clipboardHistory: ClipboardHistoryView(searchText: $appState.searchText)
        case .emojiPicker: EmojiPickerView(searchText: $appState.searchText)
        case .fileSearch: FileSearchView(searchText: $appState.searchText)
        case .notes: NotesLauncherView(searchText: $appState.searchText)
        case .snippets: SnippetsView(searchText: $appState.searchText)
        case .quicklinks: QuicklinksView(searchText: $appState.searchText)
        case .calculatorHistory: CalculatorHistoryView(searchText: $appState.searchText)
        case .windowSwitcher: WindowSwitcherView(searchText: $appState.searchText)
        case .menuBarSearch: MenuBarSearchView(searchText: $appState.searchText)
        case .dictionary: DictionaryView(searchText: $appState.searchText)
        case .calendar: CalendarView(searchText: $appState.searchText)
        case .contacts: ContactsView(searchText: $appState.searchText)
        case .screenshots: ScreenshotsView(searchText: $appState.searchText)
        case .focusTimer: FocusTimerView()
        case .typingPractice: TypingPracticeView()
        case .scriptCommands: ScriptCommandsView(searchText: $appState.searchText)
        case .extensionStore: ExtensionStoreView(searchText: $appState.searchText)
        case .appleShortcuts: AppleShortcutsView(searchText: $appState.searchText)
        case .quicklinkPrompt(let ql): QuicklinkPromptView(quicklink: ql, query: $appState.searchText)
        case .scriptPrompt(let sc): ScriptPromptView(script: sc, argument: $appState.searchText)
        }
    }

    private var filteredCommands: [RootCommandItem] {
        let all = appState.allRootCommands()
        let q = appState.searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let scored: [(RootCommandItem, Double)] = all.compactMap { item in
            let alias = appState.settings.commandAliases[item.id]
            let isFav = appState.settings.favoriteCommandIDs.contains(item.id)
            guard let s = SearchEngine.shared.score(query: q, item: item, alias: alias, isFavorite: isFav) else {
                return nil
            }
            return (item, s)
        }
        return scored.sorted { $0.1 > $1.1 }.prefix(60).map(\.0)
    }

    private var inlineCalcResult: CalculatorResult? {
        guard appState.settings.calculatorEnabled else { return nil }
        return CalculatorService.shared.evaluate(appState.searchText)
    }

    private var rootListView: some View {
        let results = filteredCommands
        let calc = inlineCalcResult
        let isEmptyQuery = appState.searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let sizeCfg = appState.settings.interfaceSize

        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    if let calc = calc {
                        CalculatorBannerView(result: calc)
                            .padding(.horizontal, 12)
                            .padding(.top, 8)
                            .padding(.bottom, 6)
                            .onTapGesture { copyCalcResult(calc) }
                    }

                    if results.isEmpty && calc == nil {
                        VStack(spacing: 10) {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 28))
                                .foregroundColor(subtitleGray)
                            Text("No matching commands")
                                .font(.headline)
                                .foregroundColor(.white)
                            Text("Press Return to search Google for \"\(appState.searchText)\"")
                                .font(.caption)
                                .foregroundColor(subtitleGray)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 60)
                    } else {
                        if isEmptyQuery && results.count > 4 {
                            sectionHeader("Suggestions")
                            ForEach(Array(results.prefix(5).enumerated()), id: \.element.id) { idx, item in
                                RootCommandRow(
                                    item: item,
                                    isSelected: idx == appState.selectedIndex,
                                    alias: appState.settings.commandAliases[item.id],
                                    sizeConfig: sizeCfg,
                                    selectedColor: rowSelectedDark,
                                    subtitleColor: subtitleGray
                                )
                                .id(item.id)
                                .onTapGesture {
                                    appState.selectedIndex = idx
                                    executeItem(item)
                                }
                            }

                            sectionHeader("Commands")
                            ForEach(Array(results.dropFirst(5).enumerated()), id: \.element.id) { offset, item in
                                let idx = offset + 5
                                RootCommandRow(
                                    item: item,
                                    isSelected: idx == appState.selectedIndex,
                                    alias: appState.settings.commandAliases[item.id],
                                    sizeConfig: sizeCfg,
                                    selectedColor: rowSelectedDark,
                                    subtitleColor: subtitleGray
                                )
                                .id(item.id)
                                .onTapGesture {
                                    appState.selectedIndex = idx
                                    executeItem(item)
                                }
                            }
                        } else {
                            if !isEmptyQuery {
                                sectionHeader("Results")
                            }
                            ForEach(Array(results.enumerated()), id: \.element.id) { idx, item in
                                RootCommandRow(
                                    item: item,
                                    isSelected: idx == appState.selectedIndex,
                                    alias: appState.settings.commandAliases[item.id],
                                    sizeConfig: sizeCfg,
                                    selectedColor: rowSelectedDark,
                                    subtitleColor: subtitleGray
                                )
                                .id(item.id)
                                .onTapGesture {
                                    appState.selectedIndex = idx
                                    executeItem(item)
                                }
                            }
                        }
                    }
                }
                .padding(.top, 4)
                .padding(.bottom, 8)
            }
            .onChange(of: appState.selectedIndex) { _, newIdx in
                if newIdx >= 0 && newIdx < results.count {
                    withAnimation(.easeOut(duration: 0.08)) {
                        proxy.scrollTo(results[newIdx].id, anchor: newIdx == 0 ? .top : .center)
                    }
                }
            }
        }
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 11.5, weight: .semibold))
            .foregroundColor(subtitleGray)
            .padding(.horizontal, 18)
            .padding(.top, 8)
            .padding(.bottom, 3)
    }

    private var actionPanelOverlay: some View {
        let results = filteredCommands
        let item = (appState.selectedIndex >= 0 && appState.selectedIndex < results.count) ? results[appState.selectedIndex] : nil

        return VStack(alignment: .leading, spacing: 4) {
            Text("Actions")
                .font(.caption.bold())
                .foregroundColor(subtitleGray)
                .padding(.horizontal, 10)
                .padding(.top, 8)

            if let item = item {
                Button(action: {
                    appState.showActionPanel = false
                    executeItem(item)
                }) {
                    HStack {
                        Image(systemName: "play.fill")
                        Text("Open Command")
                        Spacer()
                        Text("↵").foregroundColor(subtitleGray)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                }
                .buttonStyle(.plain)

                ForEach(item.secondaryActions) { act in
                    Button(action: {
                        appState.showActionPanel = false
                        act.handler()
                    }) {
                        HStack {
                            Image(systemName: act.sfSymbol)
                                .foregroundColor(act.isDestructive ? .red : .white)
                            Text(act.title)
                                .foregroundColor(act.isDestructive ? .red : .white)
                            Spacer()
                            if !act.shortcutHint.isEmpty {
                                Text(act.shortcutHint).foregroundColor(subtitleGray)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                    }
                    .buttonStyle(.plain)
                }

                Divider()

                let isFav = appState.settings.favoriteCommandIDs.contains(item.id)
                Button(action: {
                    if isFav {
                        appState.settings.favoriteCommandIDs.removeAll { $0 == item.id }
                    } else {
                        appState.settings.favoriteCommandIDs.append(item.id)
                    }
                    appState.showActionPanel = false
                }) {
                    HStack {
                        Image(systemName: isFav ? "star.slash" : "star")
                        Text(isFav ? "Remove from Favorites" : "Add to Favorites")
                        Spacer()
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.bottom, 8)
        .frame(width: 260)
        .background(pillBgDark, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.14), lineWidth: 0.6))
        .shadow(color: .black.opacity(0.55), radius: 16)
        .padding(.trailing, 14)
    }

    private func handlePrimarySubmit() {
        if let calc = inlineCalcResult, appState.currentRoute == .root {
            copyCalcResult(calc)
            return
        }
        if appState.currentRoute == .root {
            let results = filteredCommands
            if appState.selectedIndex >= 0 && appState.selectedIndex < results.count {
                executeItem(results[appState.selectedIndex])
            } else if !appState.searchText.trimmingCharacters(in: .whitespaces).isEmpty {
                let q = appState.searchText
                LauncherWindowController.shared.hide()
                QuicklinksManager.shared.open(QuicklinksManager.builtInWebSearches[0], query: q)
            }
        } else {
            appState.navActivateSubject.send(())
        }
    }

    private func executeItem(_ item: RootCommandItem) {
        SearchEngine.shared.recordUsage(id: item.id)
        item.action()
    }

    private func copyCalcResult(_ calc: CalculatorResult) {
        CalculatorService.shared.recordHistory(calc)
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(calc.formattedResult, forType: .string)
        HUDController.shared.show(message: "Copied \(calc.formattedResult)", symbol: "equal.square")
    }

    private func keycap(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
            .foregroundColor(subtitleGray)
            .frame(minWidth: 20, minHeight: 20)
            .padding(.horizontal, 4)
            .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 5))
    }

    private func formatTimer(_ secs: Int) -> String {
        String(format: "%02d:%02d", secs / 60, secs % 60)
    }

    private func installKeyMonitor() {
        removeKeyMonitor()
        vm.eventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 {
                if appState.showActionPanel {
                    appState.showActionPanel = false
                    return nil
                } else if appState.currentRoute != .root {
                    appState.popToRoot()
                    return nil
                } else {
                    LauncherWindowController.shared.hide()
                    return nil
                }
            }
            if event.modifierFlags.contains(.command) && event.charactersIgnoringModifiers?.lowercased() == "k" {
                if appState.currentRoute == .root {
                    appState.showActionPanel.toggle()
                    return nil
                }
            }
            if event.modifierFlags.contains(.command) && event.charactersIgnoringModifiers == "," {
                LauncherWindowController.shared.hide()
                SettingsWindowController.shared.show()
                return nil
            }
            if appState.currentRoute == .root && !isCompactBar {
                let count = filteredCommands.count
                if event.keyCode == 125 {
                    if count > 0 { appState.selectedIndex = min(count - 1, appState.selectedIndex + 1) }
                    return nil
                }
                if event.keyCode == 126 {
                    if count > 0 { appState.selectedIndex = max(0, appState.selectedIndex - 1) }
                    return nil
                }
            } else if appState.currentRoute != .root {
                if event.keyCode == 125 { // Down
                    appState.navMoveSubject.send(1)
                    return nil
                }
                if event.keyCode == 126 { // Up
                    appState.navMoveSubject.send(-1)
                    return nil
                }
                if event.keyCode == 36 { // Return
                    // Let TextEditor handle Return when editing Notes/Snippets
                    if appState.currentRoute != .notes {
                        appState.navActivateSubject.send(())
                        return nil
                    }
                }
            }
            return event
        }
    }

    private func removeKeyMonitor() {
        if let m = vm.eventMonitor {
            NSEvent.removeMonitor(m)
            vm.eventMonitor = nil
        }
    }
}

private struct RootCommandRow: View {
    let item: RootCommandItem
    let isSelected: Bool
    let alias: String?
    let sizeConfig: InterfaceSize
    let selectedColor: Color
    let subtitleColor: Color

    var body: some View {
        HStack(spacing: 11) {
            if let appPath = item.appPath {
                Image(nsImage: ApplicationDiscoveryService.shared.icon(forAppPath: appPath))
                    .resizable()
                    .frame(width: 22, height: 22)
            } else {
                PremiumIconBadge(
                    symbol: item.sfSymbol ?? "bolt",
                    color: PremiumIconBadge.color(for: item.category, id: item.id),
                    size: 22
                )
            }

            HStack(spacing: 7) {
                Text(item.title)
                    .font(.system(size: sizeConfig.titleFontSize, weight: .medium))
                    .foregroundColor(.white)
                    .lineLimit(1)

                Text(inlineSubtitle)
                    .font(.system(size: sizeConfig.titleFontSize - 0.5))
                    .foregroundColor(subtitleColor)
                    .lineLimit(1)

                if let alias = alias, !alias.isEmpty {
                    Text(alias)
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 4))
                }
            }

            Spacer()

            Text(rightTypeLabel)
                .font(.system(size: 12))
                .foregroundColor(subtitleColor)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, sizeConfig.rowVerticalPadding)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(isSelected ? selectedColor : Color.clear)
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .stroke(isSelected ? KeyCastTheme.accent.opacity(0.38) : Color.clear, lineWidth: 0.7)
                )
        )
        .padding(.horizontal, 8)
        .contentShape(Rectangle())
    }

    private var inlineSubtitle: String {
        switch item.category {
        case .application: return ""
        case .settings, .clipboard: return "KeyCast"
        case .windowManagement: return "Window Management"
        case .systemAction: return "System"
        case .systemSetting: return "System Settings"
        default: return item.subtitle
        }
    }

    private var rightTypeLabel: String {
        switch item.category {
        case .application: return "Application"
        case .systemSetting: return "Settings"
        case .quicklink: return "Quicklink"
        case .snippet: return "Snippet"
        case .note: return "Note"
        case .scriptCommand: return "Script"
        case .extensionCommand: return "Extension"
        default: return "Command"
        }
    }
}

private struct CalculatorBannerView: View {
    let result: CalculatorResult

    var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(result.expression)
                    .font(.system(size: 13))
                    .foregroundColor(Color(red: 0.557, green: 0.557, blue: 0.576))
                    .lineLimit(1)
                Text(result.kind)
                    .font(.system(size: 10, weight: .semibold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.accentColor.opacity(0.22), in: Capsule())
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Image(systemName: "arrow.right")
                .foregroundColor(Color(red: 0.557, green: 0.557, blue: 0.576))

            HStack(spacing: 8) {
                if let c = result.color {
                    RoundedRectangle(cornerRadius: 5)
                        .fill(Color(nsColor: c))
                        .frame(width: 22, height: 22)
                        .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color.white.opacity(0.2), lineWidth: 0.5))
                }
                Text(result.formattedResult)
                    .font(.system(size: 20, weight: .semibold, design: .rounded))
                    .foregroundColor(.white)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(14)
        .background(Color(red: 0.11, green: 0.11, blue: 0.12), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.accentColor.opacity(0.4), lineWidth: 1))
    }
}
