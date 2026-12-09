import SwiftUI
import AppKit

// MARK: - Window Switcher
private final class WindowSwitcherVM: ObservableObject {
    @Published var windows: [OpenWindowItem] = []
    @Published var selectedIndex: Int = 0
}

public struct WindowSwitcherView: View {
    @Binding var searchText: String
    @StateObject private var vm = WindowSwitcherVM()

    private var filtered: [OpenWindowItem] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty { return vm.windows }
        return vm.windows.filter {
            $0.appName.localizedCaseInsensitiveContains(q) || $0.windowTitle.localizedCaseInsensitiveContains(q)
        }
    }

    public var body: some View {
        ScrollView {
            LazyVStack(spacing: 4) {
                ForEach(Array(filtered.enumerated()), id: \.element.id) { idx, item in
                    let isSel = idx == vm.selectedIndex
                    HStack(spacing: 10) {
                        if let url = item.bundleURL {
                            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                                .resizable().frame(width: 24, height: 24)
                        } else {
                            PremiumIconBadge(symbol: "macwindow", color: .purple, size: 24)
                        }
                        VStack(alignment: .leading) {
                            Text(item.windowTitle).font(.system(size: 13, weight: .medium)).foregroundColor(.white).lineLimit(1)
                            Text(item.appName).font(.system(size: 11)).foregroundColor(KeyCastTheme.textSecondary)
                        }
                        Spacer()
                        Button("Focus") {
                            LauncherWindowController.shared.hide()
                            NavigationService.shared.focusWindow(item)
                        }
                        .buttonStyle(KeyCastPrimaryButtonStyle(color: KeyCastTheme.accentBlue))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(isSel ? KeyCastTheme.selected : KeyCastTheme.surface, in: RoundedRectangle(cornerRadius: 8))
                    .onTapGesture {
                        vm.selectedIndex = idx
                        LauncherWindowController.shared.hide()
                        NavigationService.shared.focusWindow(item)
                    }
                }
            }
            .padding(12)
        }
        .background(KeyCastTheme.bg)
        .onAppear { vm.windows = NavigationService.shared.listOpenWindows() }
        .onChange(of: searchText) { _, _ in vm.selectedIndex = 0 }
        .onReceive(AppState.shared.navMoveSubject) { delta in
            let c = filtered.count
            guard c > 0 else { return }
            vm.selectedIndex = max(0, min(c - 1, vm.selectedIndex + delta))
        }
        .onReceive(AppState.shared.navActivateSubject) {
            let list = filtered
            if vm.selectedIndex >= 0 && vm.selectedIndex < list.count {
                LauncherWindowController.shared.hide()
                NavigationService.shared.focusWindow(list[vm.selectedIndex])
            }
        }
    }
}

// MARK: - Menu Bar Search
private final class MenuBarSearchVM: ObservableObject {
    @Published var items: [MenuBarItemEntry] = []
}

public struct MenuBarSearchView: View {
    @Binding var searchText: String
    @StateObject private var vm = MenuBarSearchVM()

    private var filtered: [MenuBarItemEntry] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty { return vm.items }
        return vm.items.filter { $0.path.localizedCaseInsensitiveContains(q) }
    }

    public var body: some View {
        VStack {
            if vm.items.isEmpty {
                VStack(spacing: 10) {
                    PremiumIconBadge(symbol: "menubar.rectangle", color: .cyan, size: 42)
                    Text("No Menu Items Available").font(.headline).foregroundColor(.white)
                    Text("Grant Accessibility permission and open KeyCast over a target application.")
                        .font(.caption).foregroundColor(KeyCastTheme.textSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(filtered) { entry in
                            HStack {
                                Text(entry.path).font(.system(size: 12.5)).foregroundColor(.white)
                                Spacer()
                                if !entry.shortcut.isEmpty {
                                    Text(entry.shortcut)
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundColor(KeyCastTheme.textSecondary)
                                }
                                Button("Run") {
                                    LauncherWindowController.shared.hide()
                                    NavigationService.shared.pressMenuItem(entry)
                                }
                                .buttonStyle(KeyCastSecondaryButtonStyle())
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(KeyCastTheme.surface, in: RoundedRectangle(cornerRadius: 8))
                        }
                    }
                    .padding(12)
                    .padding(.bottom, 44)
                }
            }
        }
        .background(KeyCastTheme.bg)
        .onAppear {
            vm.items = NavigationService.shared.listMenuBarItems(for: LauncherWindowController.shared.previousFrontmostApp)
        }
    }
}

// MARK: - Dictionary View
public struct DictionaryView: View {
    @Binding var searchText: String

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
                if q.isEmpty {
                    Text("Type any English word in the search bar to look up its macOS Dictionary definition.")
                        .foregroundColor(KeyCastTheme.textSecondary)
                } else if let def = AppleIntegrationsService.shared.defineWord(q) {
                    Text(q).font(.title2.bold()).foregroundColor(.white)
                    Text(def)
                        .font(.system(size: 13.5))
                        .foregroundColor(.white.opacity(0.9))
                        .textSelection(.enabled)
                        .padding(14)
                        .background(KeyCastTheme.surface, in: RoundedRectangle(cornerRadius: 10))
                } else {
                    Text("No definition found for \"\(q)\".").foregroundColor(KeyCastTheme.textSecondary)
                }
            }
            .padding(18)
            .padding(.bottom, 44)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(KeyCastTheme.bg)
    }
}

// MARK: - Calendar View
private final class CalendarVM: ObservableObject {
    @Published var events: [CalendarEventItem] = []
    @Published var errorMsg: String? = nil
    @Published var showCreate: Bool = false
    @Published var newTitle: String = ""
    @Published var newStart: Date = Date().addingTimeInterval(3600)
    @Published var newDuration: Int = 30
}

public struct CalendarView: View {
    @Binding var searchText: String
    @StateObject private var vm = CalendarVM()

    private var filtered: [CalendarEventItem] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty { return vm.events }
        return vm.events.filter { $0.title.localizedCaseInsensitiveContains(q) || $0.calendarName.localizedCaseInsensitiveContains(q) }
    }

    public var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Upcoming 7 Days")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundColor(KeyCastTheme.textSecondary)
                Spacer()
                Button(vm.showCreate ? "Cancel" : "+ New Event") { vm.showCreate.toggle() }
                    .buttonStyle(KeyCastPrimaryButtonStyle(color: .red))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            Rectangle().fill(KeyCastTheme.border).frame(height: 1)

            if vm.showCreate {
                VStack(alignment: .leading, spacing: 10) {
                    TextField("Event Title", text: $vm.newTitle)
                        .textFieldStyle(.plain)
                        .padding(9)
                        .background(KeyCastTheme.surface, in: RoundedRectangle(cornerRadius: 8))
                    DatePicker("Start", selection: $vm.newStart)
                    Stepper("Duration: \(vm.newDuration) min", value: $vm.newDuration, in: 15...240, step: 15)
                    HStack {
                        Spacer()
                        Button("Create Event") {
                            guard !vm.newTitle.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                            AppleIntegrationsService.shared.createEvent(title: vm.newTitle, start: vm.newStart, durationMinutes: vm.newDuration) { ok, err in
                                if ok {
                                    vm.newTitle = ""; vm.showCreate = false
                                    HUDController.shared.show(message: "Event Created", symbol: "calendar.badge.plus")
                                    AppleIntegrationsService.shared.fetchUpcomingEvents { list, e in vm.events = list; vm.errorMsg = e }
                                } else {
                                    HUDController.shared.show(message: err ?? "Failed to create event", symbol: "exclamationmark.triangle")
                                }
                            }
                        }
                        .buttonStyle(KeyCastPrimaryButtonStyle(color: .red))
                    }
                }
                .padding(16)
            } else if let err = vm.errorMsg {
                VStack(spacing: 10) {
                    PremiumIconBadge(symbol: "calendar", color: .red, size: 42)
                    Text(err).font(.caption).foregroundColor(KeyCastTheme.textSecondary).multilineTextAlignment(.center)
                }
                .padding()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if filtered.isEmpty {
                VStack(spacing: 10) {
                    PremiumIconBadge(symbol: "calendar", color: .red, size: 42)
                    Text("No Upcoming Events (Next 7 Days)").font(.headline).foregroundColor(.white)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(filtered) { ev in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(ev.title).font(.system(size: 13, weight: .medium)).foregroundColor(.white)
                                    HStack(spacing: 6) {
                                        Text(ev.startDate, style: .date)
                                        if !ev.isAllDay { Text(ev.startDate, style: .time) } else { Text("All Day") }
                                        Text("• \(ev.calendarName)")
                                    }
                                    .font(.system(size: 11)).foregroundColor(KeyCastTheme.textSecondary)
                                }
                                Spacer()
                                if let url = ev.meetingURL {
                                    Button("Join Meeting") {
                                        LauncherWindowController.shared.hide()
                                        NSWorkspace.shared.open(url)
                                    }
                                    .buttonStyle(KeyCastPrimaryButtonStyle(color: .red))
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(KeyCastTheme.surface, in: RoundedRectangle(cornerRadius: 8))
                        }
                    }
                    .padding(12)
                    .padding(.bottom, 44)
                }
            }
        }
        .background(KeyCastTheme.bg)
        .onAppear {
            AppleIntegrationsService.shared.fetchUpcomingEvents { list, err in
                vm.events = list
                vm.errorMsg = err
            }
        }
    }
}

// MARK: - Contacts View
private final class ContactsVM: ObservableObject {
    @Published var contacts: [ContactItem] = []
    @Published var errorMsg: String? = nil
    @Published var showCreate: Bool = false
    @Published var firstName: String = ""
    @Published var lastName: String = ""
    @Published var email: String = ""
    @Published var phone: String = ""
}

public struct ContactsView: View {
    @Binding var searchText: String
    @StateObject private var vm = ContactsVM()

    public var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Contacts")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundColor(KeyCastTheme.textSecondary)
                Spacer()
                Button(vm.showCreate ? "Cancel" : "+ New Contact") { vm.showCreate.toggle() }
                    .buttonStyle(KeyCastPrimaryButtonStyle(color: .green))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            Rectangle().fill(KeyCastTheme.border).frame(height: 1)

            if vm.showCreate {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        TextField("First Name", text: $vm.firstName)
                            .textFieldStyle(.plain).padding(8).background(KeyCastTheme.surface, in: RoundedRectangle(cornerRadius: 8))
                        TextField("Last Name", text: $vm.lastName)
                            .textFieldStyle(.plain).padding(8).background(KeyCastTheme.surface, in: RoundedRectangle(cornerRadius: 8))
                    }
                    TextField("Email", text: $vm.email)
                        .textFieldStyle(.plain).padding(8).background(KeyCastTheme.surface, in: RoundedRectangle(cornerRadius: 8))
                    TextField("Phone", text: $vm.phone)
                        .textFieldStyle(.plain).padding(8).background(KeyCastTheme.surface, in: RoundedRectangle(cornerRadius: 8))
                    HStack {
                        Spacer()
                        Button("Save Contact") {
                            AppleIntegrationsService.shared.createContact(firstName: vm.firstName, lastName: vm.lastName, email: vm.email, phone: vm.phone) { ok, err in
                                if ok {
                                    vm.firstName = ""; vm.lastName = ""; vm.email = ""; vm.phone = ""; vm.showCreate = false
                                    HUDController.shared.show(message: "Contact Saved", symbol: "person.badge.plus")
                                    reload()
                                } else {
                                    HUDController.shared.show(message: err ?? "Failed to save contact", symbol: "exclamationmark.triangle")
                                }
                            }
                        }
                        .buttonStyle(KeyCastPrimaryButtonStyle(color: .green))
                    }
                }
                .padding(16)
            } else if let err = vm.errorMsg {
                VStack(spacing: 10) {
                    PremiumIconBadge(symbol: "person.crop.circle", color: .green, size: 42)
                    Text(err).font(.caption).foregroundColor(KeyCastTheme.textSecondary)
                }
                .padding()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if vm.contacts.isEmpty {
                Text("No contacts found").foregroundColor(KeyCastTheme.textSecondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(vm.contacts) { c in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(c.fullName).font(.system(size: 13, weight: .medium)).foregroundColor(.white)
                                    Text([c.emails.first, c.phones.first].compactMap { $0 }.joined(separator: " • "))
                                        .font(.system(size: 11)).foregroundColor(KeyCastTheme.textSecondary)
                                }
                                Spacer()
                                if let email = c.emails.first {
                                    Button("Copy Email") {
                                        let pb = NSPasteboard.general; pb.clearContents(); pb.setString(email, forType: .string)
                                        HUDController.shared.show(message: "Copied Email", symbol: "envelope")
                                    }
                                    .buttonStyle(KeyCastSecondaryButtonStyle())
                                }
                                if let phone = c.phones.first {
                                    Button("Copy Phone") {
                                        let pb = NSPasteboard.general; pb.clearContents(); pb.setString(phone, forType: .string)
                                        HUDController.shared.show(message: "Copied Phone", symbol: "phone")
                                    }
                                    .buttonStyle(KeyCastSecondaryButtonStyle())
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(KeyCastTheme.surface, in: RoundedRectangle(cornerRadius: 8))
                        }
                    }
                    .padding(12)
                    .padding(.bottom, 44)
                }
            }
        }
        .background(KeyCastTheme.bg)
        .onAppear { reload() }
        .onChange(of: searchText) { _, _ in reload() }
    }

    private func reload() {
        AppleIntegrationsService.shared.searchContacts(query: searchText) { list, err in
            vm.contacts = list
            vm.errorMsg = err
        }
    }
}

// MARK: - Screenshots View
private final class ScreenshotsVM: ObservableObject {
    @Published var shots: [FileSearchResult] = []
}

public struct ScreenshotsView: View {
    @Binding var searchText: String
    @StateObject private var vm = ScreenshotsVM()

    private var filtered: [FileSearchResult] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty { return vm.shots }
        return vm.shots.filter { $0.name.localizedCaseInsensitiveContains(q) }
    }

    public var body: some View {
        VStack {
            if filtered.isEmpty {
                VStack(spacing: 10) {
                    PremiumIconBadge(symbol: "camera.viewfinder", color: .purple, size: 42)
                    Text("No Screenshots Found").font(.headline).foregroundColor(.white)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(filtered) { item in
                            HStack(spacing: 10) {
                                if let img = NSImage(contentsOfFile: item.path) {
                                    Image(nsImage: img).resizable().aspectRatio(contentMode: .fill)
                                        .frame(width: 52, height: 36).clipped().cornerRadius(6)
                                }
                                VStack(alignment: .leading) {
                                    Text(item.name).font(.system(size: 12.5, weight: .medium)).foregroundColor(.white).lineLimit(1)
                                    if let mod = item.modifiedDate {
                                        Text(mod, style: .relative).font(.system(size: 10.5)).foregroundColor(KeyCastTheme.textSecondary)
                                    }
                                }
                                Spacer()
                                Button("Copy") {
                                    if let img = NSImage(contentsOfFile: item.path) {
                                        let pb = NSPasteboard.general; pb.clearContents(); pb.writeObjects([img])
                                        HUDController.shared.show(message: "Copied Screenshot", symbol: "photo")
                                    }
                                }
                                .buttonStyle(KeyCastPrimaryButtonStyle(color: .purple))
                                Button("Finder") { FileSearchService.shared.revealInFinder(item.path) }
                                    .buttonStyle(KeyCastSecondaryButtonStyle())
                            }
                            .padding(8)
                            .background(KeyCastTheme.surface, in: RoundedRectangle(cornerRadius: 8))
                        }
                    }
                    .padding(12)
                    .padding(.bottom, 44)
                }
            }
        }
        .background(KeyCastTheme.bg)
        .onAppear { vm.shots = FileSearchService.shared.listScreenshots() }
    }
}

// MARK: - Modern Pomodoro / Focus Timer View
private final class FocusTimerVM: ObservableObject {
    @Published var minutes: Int = 25
    @Published var label: String = "Deep Work"
}

public struct FocusTimerView: View {
    @EnvironmentObject var appState: AppState
    @StateObject private var vm = FocusTimerVM()

    private var progress: Double {
        let total = Double(max(1, vm.minutes * 60))
        let rem = Double(appState.focusRemainingSeconds)
        return appState.focusIsRunning ? max(0, min(1, rem / total)) : 1.0
    }

    public var body: some View {
        HStack(spacing: 32) {
            // Circular Animated Progress Ring
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.08), lineWidth: 10)
                    .frame(width: 196, height: 196)

                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(
                        AngularGradient(
                            colors: [KeyCastTheme.accent, Color.orange, KeyCastTheme.accent],
                            center: .center
                        ),
                        style: StrokeStyle(lineWidth: 10, lineCap: .round)
                    )
                    .frame(width: 196, height: 196)
                    .rotationEffect(.degrees(-90))
                    .animation(.easeInOut(duration: 0.4), value: progress)

                VStack(spacing: 4) {
                    Text(appState.focusIsRunning ? appState.focusLabel.uppercased() : "READY")
                        .font(.system(size: 10.5, weight: .bold, design: .rounded))
                        .tracking(1.4)
                        .foregroundColor(appState.focusIsRunning ? KeyCastTheme.accent : KeyCastTheme.textSecondary)

                    Text(String(format: "%02d:%02d", appState.focusRemainingSeconds / 60, appState.focusRemainingSeconds % 60))
                        .font(.system(size: 42, weight: .bold, design: .monospaced))
                        .foregroundColor(.white)
                }
            }

            // Right Controls Card
            VStack(alignment: .leading, spacing: 14) {
                Text("Pomodoro & Focus")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.white)

                if !appState.focusIsRunning {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("DURATION")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(KeyCastTheme.textSecondary)
                        HStack(spacing: 8) {
                            ForEach([15, 25, 45, 60], id: \.self) { m in
                                let active = vm.minutes == m
                                Button("\(m)m") {
                                    vm.minutes = m
                                    appState.focusRemainingSeconds = m * 60
                                }
                                .buttonStyle(.plain)
                                .font(.system(size: 12.5, weight: active ? .semibold : .medium))
                                .foregroundColor(active ? .white : KeyCastTheme.textSecondary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(active ? KeyCastTheme.accent : KeyCastTheme.elevated, in: RoundedRectangle(cornerRadius: 7))
                                .overlay(RoundedRectangle(cornerRadius: 7).stroke(Color.white.opacity(active ? 0.25 : 0.08), lineWidth: 0.6))
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("SESSION LABEL")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(KeyCastTheme.textSecondary)
                        TextField("Deep Work", text: $vm.label)
                            .textFieldStyle(.plain)
                            .font(.system(size: 13))
                            .foregroundColor(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(KeyCastTheme.elevated, in: RoundedRectangle(cornerRadius: 8))
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(KeyCastTheme.border, lineWidth: 0.6))
                    }

                    Button {
                        appState.startFocusTimer(minutes: vm.minutes, label: vm.label)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "play.fill")
                            Text("Start Focus Session")
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(KeyCastPrimaryButtonStyle(color: KeyCastTheme.accent))
                } else {
                    Text("Stay focused — KeyCast will notify you when the timer finishes.")
                        .font(.system(size: 12.5))
                        .foregroundColor(KeyCastTheme.textSecondary)

                    Button {
                        appState.stopFocusTimer()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "stop.fill")
                            Text("Stop Session")
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(KeyCastSecondaryButtonStyle(isDestructive: true))
                }
            }
            .padding(18)
            .frame(width: 280)
            .background(KeyCastTheme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(KeyCastTheme.border, lineWidth: 0.7))
        }
        .padding(.bottom, 36)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(KeyCastTheme.bg)
    }
}

// MARK: - Modern Typing Practice View
private final class TypingPracticeVM: ObservableObject {
    @Published var targetText = ""
    @Published var typedText = ""
    @Published var startTime: Date? = nil
    @Published var wpm: Int = 0
    @Published var accuracy: Int = 100
}

public struct TypingPracticeView: View {
    private let prompts = [
        "The quick brown fox jumps over the lazy dog while testing native macOS keyboard shortcuts.",
        "Swift and AppKit provide fast responsive native windows with low memory overhead on Apple Silicon.",
        "Productivity launchers keep your hands on the keyboard so you can switch apps and manage windows effortlessly."
    ]
    @StateObject private var vm = TypingPracticeVM()

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                statCard(title: "SPEED", value: "\(vm.wpm) WPM", color: KeyCastTheme.accentBlue)
                statCard(title: "ACCURACY", value: "\(vm.accuracy)%", color: vm.accuracy >= 95 ? .green : .orange)
                Spacer()
                Button("New Prompt") { reset() }
                    .buttonStyle(KeyCastSecondaryButtonStyle())
            }

            Text(highlightedPrompt)
                .font(.system(size: 15, design: .monospaced))
                .lineSpacing(5)
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(KeyCastTheme.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(KeyCastTheme.border, lineWidth: 0.6))

            TextField("Start typing here...", text: $vm.typedText)
                .textFieldStyle(.plain)
                .font(.system(size: 14, design: .monospaced))
                .foregroundColor(.white)
                .padding(12)
                .background(KeyCastTheme.elevated, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(KeyCastTheme.accentBlue.opacity(0.45), lineWidth: 0.8))
                .onChange(of: vm.typedText) { _, val in
                    if vm.startTime == nil && !val.isEmpty { vm.startTime = Date() }
                    updateStats(val)
                }
            Spacer()
        }
        .padding(16)
        .padding(.bottom, 40)
        .background(KeyCastTheme.bg)
        .onAppear { reset() }
    }

    private var highlightedPrompt: AttributedString {
        var result = AttributedString()
        let targetChars = Array(vm.targetText)
        let typedChars = Array(vm.typedText)
        for i in targetChars.indices {
            var part = AttributedString(String(targetChars[i]))
            if i < typedChars.count {
                part.foregroundColor = (typedChars[i] == targetChars[i]) ? .green : .red
            } else if i == typedChars.count {
                part.foregroundColor = .white
                part.underlineStyle = .single
            } else {
                part.foregroundColor = KeyCastTheme.textSecondary
            }
            result.append(part)
        }
        return result
    }

    private func statCard(title: String, value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 9.5, weight: .bold)).foregroundColor(KeyCastTheme.textSecondary)
            Text(value).font(.system(size: 16, weight: .bold, design: .monospaced)).foregroundColor(color)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(KeyCastTheme.surface, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(KeyCastTheme.border, lineWidth: 0.6))
    }

    private func reset() {
        vm.targetText = prompts.randomElement() ?? prompts[0]
        vm.typedText = ""
        vm.startTime = nil
        vm.wpm = 0
        vm.accuracy = 100
    }

    private func updateStats(_ val: String) {
        let elapsed = max(1.0, Date().timeIntervalSince(vm.startTime ?? Date()))
        let words = Double(val.count) / 5.0
        vm.wpm = Int((words / elapsed) * 60.0)
        let pairs = zip(val, vm.targetText)
        let matches = pairs.filter { $0 == $1 }.count
        vm.accuracy = val.isEmpty ? 100 : Int((Double(matches) / Double(val.count)) * 100.0)
    }
}

// MARK: - Apple Shortcuts View
private final class AppleShortcutsVM: ObservableObject {
    @Published var shortcuts: [String] = []
    @Published var isLoading = true
}

public struct AppleShortcutsView: View {
    @Binding var searchText: String
    @StateObject private var vm = AppleShortcutsVM()

    private var filtered: [String] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty { return vm.shortcuts }
        return vm.shortcuts.filter { $0.localizedCaseInsensitiveContains(q) }
    }

    public var body: some View {
        VStack {
            if vm.isLoading {
                ProgressView("Loading Apple Shortcuts...").frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if filtered.isEmpty {
                Text("No Apple Shortcuts found").foregroundColor(KeyCastTheme.textSecondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(filtered, id: \.self) { name in
                            HStack {
                                PremiumIconBadge(symbol: "square.stack.3d.up", color: .pink, size: 24)
                                Text(name).font(.system(size: 13, weight: .medium)).foregroundColor(.white)
                                Spacer()
                                Button("Run") {
                                    LauncherWindowController.shared.hide()
                                    AppleIntegrationsService.shared.runShortcut(named: name)
                                }
                                .buttonStyle(KeyCastPrimaryButtonStyle(color: .pink))
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(KeyCastTheme.surface, in: RoundedRectangle(cornerRadius: 8))
                        }
                    }
                    .padding(12)
                    .padding(.bottom, 44)
                }
            }
        }
        .background(KeyCastTheme.bg)
        .onAppear {
            AppleIntegrationsService.shared.listShortcuts { list in
                vm.shortcuts = list
                vm.isLoading = false
            }
        }
    }
}

// MARK: - Script Commands View
private final class ScriptCommandsVM: ObservableObject {
    @Published var lastOutput: String? = nil
}

public struct ScriptCommandsView: View {
    @Binding var searchText: String
    @ObservedObject var service = ScriptCommandsService.shared
    @StateObject private var vm = ScriptCommandsVM()

    private var filtered: [ScriptCommand] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty { return service.scripts }
        return service.scripts.filter { $0.title.localizedCaseInsensitiveContains(q) }
    }

    public var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Raycast-compatible @raycast.title scripts")
                    .font(.caption).foregroundColor(KeyCastTheme.textSecondary)
                Spacer()
                Button("+ New Script") {
                    if let url = service.createTemplateScript(title: "Sample Script \(Int.random(in: 10...99))") {
                        NSWorkspace.shared.open(url)
                    }
                }
                .buttonStyle(KeyCastPrimaryButtonStyle(color: .green))
                Button("Reload") { service.reload() }
                    .buttonStyle(KeyCastSecondaryButtonStyle())
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            Rectangle().fill(KeyCastTheme.border).frame(height: 1)

            if let out = vm.lastOutput {
                ScrollView {
                    Text(out).font(.system(size: 12, design: .monospaced)).foregroundColor(.white)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(12)
                }
                .frame(maxHeight: 110)
                .background(KeyCastTheme.surface)
                Rectangle().fill(KeyCastTheme.border).frame(height: 1)
            }

            if filtered.isEmpty {
                VStack(spacing: 10) {
                    PremiumIconBadge(symbol: "terminal", color: .green, size: 42)
                    Text("No Script Commands").font(.headline).foregroundColor(.white)
                    Text("Click '+ New Script' to create a shell/Python/AppleScript command.")
                        .font(.caption).foregroundColor(KeyCastTheme.textSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.bottom, 44)
            } else {
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(filtered) { sc in
                            HStack {
                                PremiumIconBadge(symbol: "terminal", color: .green, size: 24)
                                VStack(alignment: .leading) {
                                    Text(sc.title).font(.system(size: 13, weight: .medium)).foregroundColor(.white)
                                    Text("\(sc.packageName) • \(sc.mode)").font(.system(size: 11)).foregroundColor(KeyCastTheme.textSecondary)
                                }
                                Spacer()
                                Button("Run") {
                                    if sc.needsArgument {
                                        AppState.shared.navigate(to: .scriptPrompt(sc))
                                    } else {
                                        service.runScript(sc) { out, code in
                                            vm.lastOutput = out.isEmpty ? "Exited with code \(code)" : out
                                        }
                                    }
                                }
                                .buttonStyle(KeyCastPrimaryButtonStyle(color: .green))
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(KeyCastTheme.surface, in: RoundedRectangle(cornerRadius: 8))
                        }
                    }
                    .padding(12)
                    .padding(.bottom, 44)
                }
            }
        }
        .background(KeyCastTheme.bg)
        .onAppear { service.reload() }
    }
}

private final class ScriptPromptVM: ObservableObject {
    @Published var output: String? = nil
}

public struct ScriptPromptView: View {
    let script: ScriptCommand
    @Binding var argument: String
    @StateObject private var vm = ScriptPromptVM()

    public var body: some View {
        VStack(spacing: 12) {
            Text(script.title).font(.title3.bold()).foregroundColor(.white)
            Button("Run Script") {
                ScriptCommandsService.shared.runScript(script, argument: argument) { out, code in
                    vm.output = out.isEmpty ? "Exited with code \(code)" : out
                }
            }
            .buttonStyle(KeyCastPrimaryButtonStyle(color: .green))
            if let out = vm.output {
                ScrollView {
                    Text(out).font(.system(size: 12, design: .monospaced)).foregroundColor(.white).padding()
                }
                .frame(maxHeight: 180)
                .background(KeyCastTheme.surface, in: RoundedRectangle(cornerRadius: 8))
            }
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(KeyCastTheme.bg)
    }
}

// MARK: - Extension Store View
private final class ExtensionStoreVM: ObservableObject {
    @Published var tab: Int = 0
}

public struct ExtensionStoreView: View {
    @Binding var searchText: String
    @ObservedObject var store = ExtensionStoreService.shared
    @StateObject private var vm = ExtensionStoreVM()

    public var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                HStack(spacing: 4) {
                    tabPill("Public Store", tag: 0)
                    tabPill("Installed (\(store.installed.count))", tag: 1)
                }
                .padding(3)
                .background(KeyCastTheme.surface, in: RoundedRectangle(cornerRadius: 8))
                Spacer()
                Button("+ Create Extension") {
                    let dir = store.createLocalExtension(name: "my-extension-\(Int.random(in: 10...99))", title: "My Custom Extension", description: "Created in KeyCast")
                    NSWorkspace.shared.open(dir)
                    vm.tab = 1
                }
                .buttonStyle(KeyCastSecondaryButtonStyle())
                Button("Refresh") { store.fetchPublicCatalog(query: searchText) }
                    .buttonStyle(KeyCastSecondaryButtonStyle())
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            Rectangle().fill(KeyCastTheme.border).frame(height: 1)

            if vm.tab == 0 {
                if store.isLoadingCatalog {
                    ProgressView("Fetching Raycast Public Extensions...").frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let err = store.catalogError {
                    VStack(spacing: 8) {
                        Text("Could not load catalog: \(err)").font(.caption).foregroundColor(KeyCastTheme.textSecondary)
                        Button("Retry") { store.fetchPublicCatalog(query: searchText) }
                            .buttonStyle(KeyCastPrimaryButtonStyle())
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 4) {
                            ForEach(store.catalog) { item in
                                let isInstalled = store.installed.contains(where: { $0.id == item.id })
                                HStack {
                                    PremiumIconBadge(symbol: "puzzlepiece.extension", color: .red, size: 24)
                                    VStack(alignment: .leading) {
                                        Text(item.title).font(.system(size: 13, weight: .medium)).foregroundColor(.white)
                                        Text(item.description).font(.system(size: 11)).foregroundColor(KeyCastTheme.textSecondary)
                                    }
                                    Spacer()
                                    if isInstalled {
                                        Text("Installed").font(.caption.bold()).foregroundColor(.green)
                                    } else {
                                        Button("Install") {
                                            store.installExtension(item) { ok, msg in
                                                HUDController.shared.show(message: msg, symbol: ok ? "checkmark.circle" : "exclamationmark.triangle")
                                            }
                                        }
                                        .buttonStyle(KeyCastPrimaryButtonStyle())
                                    }
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(KeyCastTheme.surface, in: RoundedRectangle(cornerRadius: 8))
                            }
                        }
                        .padding(12)
                        .padding(.bottom, 44)
                    }
                }
            } else {
                if store.installed.isEmpty {
                    Text("No extensions installed yet.").foregroundColor(KeyCastTheme.textSecondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 4) {
                            ForEach(store.installed) { ext in
                                HStack {
                                    PremiumIconBadge(symbol: "puzzlepiece.extension.fill", color: .red, size: 24)
                                    VStack(alignment: .leading) {
                                        Text(ext.title).font(.system(size: 13, weight: .medium)).foregroundColor(.white)
                                        Text("\(ext.commands.count) command(s) • by \(ext.author)")
                                            .font(.system(size: 11)).foregroundColor(KeyCastTheme.textSecondary)
                                    }
                                    Spacer()
                                    if let local = ext.localPath {
                                        Button("Open Folder") { NSWorkspace.shared.open(URL(fileURLWithPath: local)) }
                                            .buttonStyle(KeyCastSecondaryButtonStyle())
                                    }
                                    Button { store.uninstallExtension(ext) } label: { Image(systemName: "trash") }
                                        .buttonStyle(KeyCastSecondaryButtonStyle(isDestructive: true))
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(KeyCastTheme.surface, in: RoundedRectangle(cornerRadius: 8))
                            }
                        }
                        .padding(12)
                        .padding(.bottom, 44)
                    }
                }
            }
        }
        .background(KeyCastTheme.bg)
        .onAppear {
            if store.catalog.isEmpty { store.fetchPublicCatalog(query: searchText) }
        }
        .onSubmit {
            if vm.tab == 0 { store.fetchPublicCatalog(query: searchText) }
        }
    }

    private func tabPill(_ title: String, tag: Int) -> some View {
        let active = vm.tab == tag
        return Button(title) { vm.tab = tag }
            .buttonStyle(.plain)
            .font(.system(size: 11.5, weight: active ? .semibold : .regular))
            .foregroundColor(active ? .white : KeyCastTheme.textSecondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(active ? KeyCastTheme.selected : Color.clear, in: RoundedRectangle(cornerRadius: 6))
    }
}
