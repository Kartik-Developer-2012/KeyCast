import SwiftUI
import AppKit

// MARK: - Emoji & Symbols Picker
public struct EmojiPickerView: View {
    @Binding var searchText: String
    @ObservedObject var service = EmojiService.shared

    private var items: [EmojiItem] { service.search(searchText) }

    public var body: some View {
        ScrollView {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 8), spacing: 10) {
                ForEach(items) { item in
                    Button(action: { service.recordUsage(item, pasteDirectly: true) }) {
                        VStack(spacing: 4) {
                            Text(item.char).font(.system(size: 28))
                            Text(item.name)
                                .font(.system(size: 9.5))
                                .foregroundColor(KeyCastTheme.textSecondary)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(KeyCastTheme.surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(KeyCastTheme.border, lineWidth: 0.5))
                    }
                    .buttonStyle(.plain)
                    .help(item.name)
                }
            }
            .padding(14)
            .padding(.bottom, 44)
        }
        .background(KeyCastTheme.bg)
    }
}

// MARK: - File Search View
private final class FileSearchVM: ObservableObject {
    @Published var selectedIndex: Int = 0
}

public struct FileSearchView: View {
    @Binding var searchText: String
    @ObservedObject var service = FileSearchService.shared
    @StateObject private var vm = FileSearchVM()

    public var body: some View {
        VStack(spacing: 0) {
            if service.isSearching {
                ProgressView("Searching files...")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if service.results.isEmpty {
                VStack(spacing: 10) {
                    PremiumIconBadge(symbol: "doc.text.magnifyingglass", color: KeyCastTheme.accentBlue, size: 40)
                    Text("No files found").font(.headline).foregroundColor(.white)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 4) {
                            ForEach(Array(service.results.enumerated()), id: \.element.id) { idx, file in
                                let isSel = idx == vm.selectedIndex
                                HStack(spacing: 10) {
                                    Image(nsImage: NSWorkspace.shared.icon(forFile: file.path))
                                        .resizable()
                                        .frame(width: 24, height: 24)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(file.name).font(.system(size: 13, weight: .medium)).foregroundColor(.white).lineLimit(1)
                                        Text(file.path).font(.system(size: 11)).foregroundColor(KeyCastTheme.textSecondary).lineLimit(1)
                                    }
                                    Spacer()
                                    Button("Finder") { service.revealInFinder(file.path) }
                                        .buttonStyle(KeyCastSecondaryButtonStyle())
                                    Button("Open") {
                                        LauncherWindowController.shared.hide()
                                        service.openFile(file.path)
                                    }
                                    .buttonStyle(KeyCastPrimaryButtonStyle(color: KeyCastTheme.accentBlue))
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(isSel ? KeyCastTheme.selected : KeyCastTheme.surface, in: RoundedRectangle(cornerRadius: 8))
                                .id(file.id)
                                .onTapGesture {
                                    vm.selectedIndex = idx
                                    LauncherWindowController.shared.hide()
                                    service.openFile(file.path)
                                }
                            }
                        }
                        .padding(12)
                    }
                    .onChange(of: vm.selectedIndex) { _, idx in
                        if idx >= 0 && idx < service.results.count {
                            proxy.scrollTo(service.results[idx].id, anchor: .center)
                        }
                    }
                }
            }
        }
        .background(KeyCastTheme.bg)
        .onAppear { service.search(query: searchText) }
        .onChange(of: searchText) { _, newVal in
            vm.selectedIndex = 0
            service.search(query: newVal)
        }
        .onReceive(AppState.shared.navMoveSubject) { delta in
            let c = service.results.count
            guard c > 0 else { return }
            vm.selectedIndex = max(0, min(c - 1, vm.selectedIndex + delta))
        }
        .onReceive(AppState.shared.navActivateSubject) {
            if vm.selectedIndex >= 0 && vm.selectedIndex < service.results.count {
                let file = service.results[vm.selectedIndex]
                LauncherWindowController.shared.hide()
                service.openFile(file.path)
            }
        }
    }
}

// MARK: - Notes Views (Free-tier 5-note limit)
private final class NotesSelectionVM: ObservableObject {
    @Published var selectedNoteID: UUID?
    init(initialNoteID: UUID? = nil) { self.selectedNoteID = initialNoteID }
}

public struct NotesLauncherView: View {
    @Binding var searchText: String
    @ObservedObject var manager = NotesManager.shared
    @StateObject private var vm = NotesSelectionVM()

    private var filtered: [KeyCastNote] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty { return manager.notes }
        return manager.notes.filter {
            $0.displayTitle.localizedCaseInsensitiveContains(q) || $0.body.localizedCaseInsensitiveContains(q)
        }
    }

    public var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Free Plan: \(manager.notes.count)/\(KeyCastFreeLimits.maxFreeNotes) Notes")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundColor(manager.canCreateNote ? KeyCastTheme.textSecondary : .orange)
                Spacer()
                Button("Floating Window") {
                    LauncherWindowController.shared.hide()
                    NotesWindowController.shared.show(selecting: vm.selectedNoteID)
                }
                .buttonStyle(KeyCastSecondaryButtonStyle())
                Button("+ New Note") {
                    if let created = manager.createNote(body: "# New Note\n") {
                        vm.selectedNoteID = created.id
                    } else {
                        HUDController.shared.show(message: "Free Plan Limit: Max 5 Notes", symbol: "exclamationmark.triangle")
                    }
                }
                .buttonStyle(KeyCastPrimaryButtonStyle(color: .orange))
                .disabled(!manager.canCreateNote)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            Rectangle().fill(KeyCastTheme.border).frame(height: 1)

            NotesSplitEditor(notes: filtered, selectedNoteID: $vm.selectedNoteID)
        }
        .background(KeyCastTheme.bg)
    }
}

public struct NotesStandaloneView: View {
    @ObservedObject var manager = NotesManager.shared
    @StateObject private var vm: NotesSelectionVM

    public init(initialNoteID: UUID? = nil) {
        _vm = StateObject(wrappedValue: NotesSelectionVM(initialNoteID: initialNoteID))
    }

    public var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("KeyCast Notes (\(manager.notes.count)/\(KeyCastFreeLimits.maxFreeNotes) Free)")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundColor(.white)
                Spacer()
                Button("+ New Note") {
                    if let created = manager.createNote(body: "# New Note\n") {
                        vm.selectedNoteID = created.id
                    } else {
                        HUDController.shared.show(message: "Free Plan Limit: Max 5 Notes", symbol: "exclamationmark.triangle")
                    }
                }
                .buttonStyle(KeyCastPrimaryButtonStyle(color: .orange))
                .disabled(!manager.canCreateNote)
            }
            .padding(12)
            Rectangle().fill(KeyCastTheme.border).frame(height: 1)
            NotesSplitEditor(notes: manager.notes, selectedNoteID: $vm.selectedNoteID)
        }
        .background(KeyCastTheme.bg)
        .frame(minWidth: 520, minHeight: 360)
    }
}

private struct NotesSplitEditor: View {
    let notes: [KeyCastNote]
    @Binding var selectedNoteID: UUID?
    @ObservedObject var manager = NotesManager.shared

    private var currentNote: KeyCastNote? {
        if let id = selectedNoteID, let found = notes.first(where: { $0.id == id }) { return found }
        return notes.first
    }

    var body: some View {
        if notes.isEmpty {
            VStack(spacing: 10) {
                PremiumIconBadge(symbol: "note.text", color: .orange, size: 42)
                Text("No Notes Yet").font(.headline).foregroundColor(.white)
                Text("Create up to \(KeyCastFreeLimits.maxFreeNotes) notes on the Free plan.")
                    .font(.caption)
                    .foregroundColor(KeyCastTheme.textSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.bottom, 44)
        } else {
            HStack(spacing: 0) {
                ScrollView {
                    LazyVStack(spacing: 3) {
                        ForEach(notes) { note in
                            let active = currentNote?.id == note.id
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(note.displayTitle).font(.system(size: 12.5, weight: .medium)).foregroundColor(.white).lineLimit(1)
                                    Text(note.updatedAt, style: .relative).font(.system(size: 10.5)).foregroundColor(KeyCastTheme.textSecondary)
                                }
                                Spacer()
                                if note.isPinned {
                                    Image(systemName: "pin.fill").font(.system(size: 10)).foregroundColor(.orange)
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(RoundedRectangle(cornerRadius: 8).fill(active ? KeyCastTheme.selected : Color.clear))
                            .contentShape(Rectangle())
                            .onTapGesture { selectedNoteID = note.id }
                        }
                    }
                    .padding(8)
                }
                .frame(width: 200)

                Rectangle().fill(KeyCastTheme.border).frame(width: 1)

                if let note = currentNote {
                    VStack(spacing: 10) {
                        HStack {
                            Button(note.isPinned ? "Unpin" : "Pin to Root Search") { manager.togglePin(note) }
                                .buttonStyle(KeyCastSecondaryButtonStyle())
                            Button("Copy") {
                                let pb = NSPasteboard.general
                                pb.clearContents()
                                pb.setString(note.body, forType: .string)
                                HUDController.shared.show(message: "Copied Note", symbol: "doc.on.doc")
                            }
                            .buttonStyle(KeyCastSecondaryButtonStyle())
                            Spacer()
                            Button { manager.deleteNote(note) } label: { Image(systemName: "trash") }
                                .buttonStyle(KeyCastSecondaryButtonStyle(isDestructive: true))
                        }

                        TextEditor(text: Binding(
                            get: { note.body },
                            set: { newBody in
                                var copy = note
                                copy.body = newBody
                                manager.updateNote(copy)
                            }
                        ))
                        .scrollContentBackground(.hidden)
                        .padding(10)
                        .background(KeyCastTheme.surface, in: RoundedRectangle(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(KeyCastTheme.border, lineWidth: 0.6))
                        .font(.system(size: 13))
                        .foregroundColor(.white)
                    }
                    .padding(12)
                    .padding(.bottom, 42)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
    }
}

// MARK: - Snippets View
private final class SnippetsVM: ObservableObject {
    @Published var showCreate = false
    @Published var newName = ""
    @Published var newKeyword = ""
    @Published var newContent = ""
}

public struct SnippetsView: View {
    @Binding var searchText: String
    @ObservedObject var manager = SnippetsManager.shared
    @StateObject private var vm = SnippetsVM()

    private var filtered: [KeyCastSnippet] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty { return manager.snippets }
        return manager.snippets.filter {
            $0.name.localizedCaseInsensitiveContains(q) ||
            $0.keyword.localizedCaseInsensitiveContains(q) ||
            $0.content.localizedCaseInsensitiveContains(q)
        }
    }

    public var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Placeholders: {date}, {time}, {datetime}, {clipboard}, {uuid}")
                    .font(.system(size: 11))
                    .foregroundColor(KeyCastTheme.textSecondary)
                Spacer()
                Button("Import") {
                    let panel = NSOpenPanel()
                    panel.allowedContentTypes = [.json]
                    if panel.runModal() == .OK, let url = panel.url {
                        if let count = try? manager.importJSON(from: url) {
                            HUDController.shared.show(message: "Imported \(count) Snippet(s)", symbol: "square.and.arrow.down")
                        }
                    }
                }
                .buttonStyle(KeyCastSecondaryButtonStyle())
                Button("Export") {
                    let panel = NSSavePanel()
                    panel.allowedContentTypes = [.json]
                    panel.nameFieldStringValue = "keycast-snippets.json"
                    if panel.runModal() == .OK, let url = panel.url {
                        try? manager.exportJSON(to: url)
                        HUDController.shared.show(message: "Exported Snippets", symbol: "square.and.arrow.up")
                    }
                }
                .buttonStyle(KeyCastSecondaryButtonStyle())
                Button(vm.showCreate ? "Cancel" : "+ Create Snippet") { vm.showCreate.toggle() }
                    .buttonStyle(KeyCastPrimaryButtonStyle())
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            Rectangle().fill(KeyCastTheme.border).frame(height: 1)

            if vm.showCreate {
                VStack(alignment: .leading, spacing: 10) {
                    TextField("Snippet Name", text: $vm.newName)
                        .textFieldStyle(.plain)
                        .padding(9)
                        .background(KeyCastTheme.surface, in: RoundedRectangle(cornerRadius: 8))
                    TextField("Keyword (optional, e.g. !sig)", text: $vm.newKeyword)
                        .textFieldStyle(.plain)
                        .padding(9)
                        .background(KeyCastTheme.surface, in: RoundedRectangle(cornerRadius: 8))
                    TextEditor(text: $vm.newContent)
                        .scrollContentBackground(.hidden)
                        .padding(8)
                        .frame(height: 120)
                        .background(KeyCastTheme.surface, in: RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(KeyCastTheme.border, lineWidth: 0.6))
                    HStack {
                        Spacer()
                        Button("Save Snippet") {
                            guard !vm.newName.isEmpty, !vm.newContent.isEmpty else { return }
                            manager.addSnippet(name: vm.newName, keyword: vm.newKeyword, content: vm.newContent)
                            vm.newName = ""; vm.newKeyword = ""; vm.newContent = ""; vm.showCreate = false
                        }
                        .buttonStyle(KeyCastPrimaryButtonStyle())
                    }
                }
                .padding(16)
            } else if filtered.isEmpty {
                VStack(spacing: 10) {
                    PremiumIconBadge(symbol: "text.badge.plus", color: .pink, size: 42)
                    Text("No Snippets").font(.headline).foregroundColor(.white)
                    Text("Create reusable text snippets with dynamic placeholders.")
                        .font(.caption).foregroundColor(KeyCastTheme.textSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.bottom, 44)
            } else {
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(filtered) { snippet in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(snippet.name).font(.system(size: 13, weight: .medium)).foregroundColor(.white)
                                        if !snippet.keyword.isEmpty {
                                            Text(snippet.keyword)
                                                .font(.system(size: 10.5, design: .monospaced))
                                                .padding(.horizontal, 5)
                                                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 4))
                                        }
                                    }
                                    Text(snippet.content.replacingOccurrences(of: "\n", with: " "))
                                        .font(.system(size: 11.5)).foregroundColor(KeyCastTheme.textSecondary).lineLimit(1)
                                }
                                Spacer()
                                Button("Paste") { manager.pasteSnippet(snippet, pasteDirectly: true) }
                                    .buttonStyle(KeyCastPrimaryButtonStyle())
                                Button { manager.deleteSnippet(snippet) } label: { Image(systemName: "trash") }
                                    .buttonStyle(KeyCastSecondaryButtonStyle(isDestructive: true))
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
    }
}

// MARK: - Quicklinks View
private final class QuicklinksVM: ObservableObject {
    @Published var showCreate = false
    @Published var newName = ""
    @Published var newLink = ""
}

public struct QuicklinksView: View {
    @Binding var searchText: String
    @ObservedObject var manager = QuicklinksManager.shared
    @StateObject private var vm = QuicklinksVM()

    private var allLinks: [KeyCastQuicklink] {
        let combined = manager.quicklinks + QuicklinksManager.builtInWebSearches
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty { return combined }
        return combined.filter {
            $0.name.localizedCaseInsensitiveContains(q) || $0.link.localizedCaseInsensitiveContains(q)
        }
    }

    public var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Use {query} in URL for dynamic search prompts")
                    .font(.system(size: 11))
                    .foregroundColor(KeyCastTheme.textSecondary)
                Spacer()
                Button("Import") {
                    let panel = NSOpenPanel()
                    panel.allowedContentTypes = [.json]
                    if panel.runModal() == .OK, let url = panel.url {
                        if let count = try? manager.importJSON(from: url) {
                            HUDController.shared.show(message: "Imported \(count) Quicklink(s)", symbol: "square.and.arrow.down")
                        }
                    }
                }
                .buttonStyle(KeyCastSecondaryButtonStyle())
                Button("Export") {
                    let panel = NSSavePanel()
                    panel.allowedContentTypes = [.json]
                    panel.nameFieldStringValue = "keycast-quicklinks.json"
                    if panel.runModal() == .OK, let url = panel.url {
                        try? manager.exportJSON(to: url)
                        HUDController.shared.show(message: "Exported Quicklinks", symbol: "square.and.arrow.up")
                    }
                }
                .buttonStyle(KeyCastSecondaryButtonStyle())
                Button(vm.showCreate ? "Cancel" : "+ Create Quicklink") { vm.showCreate.toggle() }
                    .buttonStyle(KeyCastPrimaryButtonStyle(color: KeyCastTheme.accentBlue))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            Rectangle().fill(KeyCastTheme.border).frame(height: 1)

            if vm.showCreate {
                VStack(alignment: .leading, spacing: 10) {
                    TextField("Name (e.g. GitHub Search)", text: $vm.newName)
                        .textFieldStyle(.plain)
                        .padding(9)
                        .background(KeyCastTheme.surface, in: RoundedRectangle(cornerRadius: 8))
                    TextField("Link (e.g. https://github.com/search?q={query})", text: $vm.newLink)
                        .textFieldStyle(.plain)
                        .padding(9)
                        .background(KeyCastTheme.surface, in: RoundedRectangle(cornerRadius: 8))
                    HStack {
                        Spacer()
                        Button("Save Quicklink") {
                            guard !vm.newName.isEmpty, !vm.newLink.isEmpty else { return }
                            manager.addQuicklink(name: vm.newName, link: vm.newLink)
                            vm.newName = ""; vm.newLink = ""; vm.showCreate = false
                        }
                        .buttonStyle(KeyCastPrimaryButtonStyle(color: KeyCastTheme.accentBlue))
                    }
                }
                .padding(16)
            } else {
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(allLinks) { ql in
                            HStack(spacing: 10) {
                                PremiumIconBadge(symbol: ql.iconName, color: .cyan, size: 24)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(ql.name).font(.system(size: 13, weight: .medium)).foregroundColor(.white)
                                    Text(ql.link).font(.system(size: 11)).foregroundColor(KeyCastTheme.textSecondary).lineLimit(1)
                                }
                                Spacer()
                                Button("Open") {
                                    if ql.hasQueryPlaceholder {
                                        AppState.shared.navigate(to: .quicklinkPrompt(ql))
                                    } else {
                                        LauncherWindowController.shared.hide()
                                        manager.open(ql)
                                    }
                                }
                                .buttonStyle(KeyCastPrimaryButtonStyle(color: KeyCastTheme.accentBlue))

                                if manager.quicklinks.contains(where: { $0.id == ql.id }) {
                                    Button { manager.deleteQuicklink(ql) } label: { Image(systemName: "trash") }
                                        .buttonStyle(KeyCastSecondaryButtonStyle(isDestructive: true))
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
    }
}

public struct QuicklinkPromptView: View {
    let quicklink: KeyCastQuicklink
    @Binding var query: String

    public var body: some View {
        VStack(spacing: 14) {
            PremiumIconBadge(symbol: quicklink.iconName, color: .cyan, size: 46)
            Text(quicklink.name).font(.title3.bold()).foregroundColor(.white)
            Text(quicklink.link).font(.caption).foregroundColor(KeyCastTheme.textSecondary)
            Button("Open in Browser") {
                let q = query
                LauncherWindowController.shared.hide()
                QuicklinksManager.shared.open(quicklink, query: q)
            }
            .buttonStyle(KeyCastPrimaryButtonStyle(color: KeyCastTheme.accentBlue))
            .keyboardShortcut(.defaultAction)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(KeyCastTheme.bg)
    }
}

// MARK: - Calculator History View
public struct CalculatorHistoryView: View {
    @Binding var searchText: String
    @ObservedObject var service = CalculatorService.shared

    private var filtered: [CalculatorHistoryItem] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty { return service.history }
        return service.history.filter {
            $0.expression.localizedCaseInsensitiveContains(q) || $0.result.localizedCaseInsensitiveContains(q)
        }
    }

    public var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("\(filtered.count) calculations")
                    .font(.caption)
                    .foregroundColor(KeyCastTheme.textSecondary)
                Spacer()
                Button("Clear History") { service.clearHistory() }
                    .buttonStyle(KeyCastSecondaryButtonStyle())
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            Rectangle().fill(KeyCastTheme.border).frame(height: 1)

            if filtered.isEmpty {
                VStack(spacing: 10) {
                    PremiumIconBadge(symbol: "function", color: .indigo, size: 42)
                    Text("No Calculator History").font(.headline).foregroundColor(.white)
                    Text("Type math, units (e.g. 100 km to miles), or dates in the launcher.")
                        .font(.caption).foregroundColor(KeyCastTheme.textSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.bottom, 44)
            } else {
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(filtered) { item in
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(item.expression).font(.system(size: 13, weight: .medium)).foregroundColor(.white)
                                    Text(item.kind).font(.system(size: 10.5)).foregroundColor(KeyCastTheme.textSecondary)
                                }
                                Spacer()
                                Text("= \(item.result)")
                                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                                    .foregroundColor(.white)
                                Button("Copy") {
                                    let pb = NSPasteboard.general
                                    pb.clearContents()
                                    pb.setString(item.result, forType: .string)
                                    HUDController.shared.show(message: "Copied \(item.result)", symbol: "doc.on.doc")
                                }
                                .buttonStyle(KeyCastSecondaryButtonStyle())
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
    }
}
