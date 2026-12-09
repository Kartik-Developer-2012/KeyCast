import SwiftUI
import AppKit

private final class ClipboardHistoryVM: ObservableObject {
    @Published var selectedID: UUID?
    @Published var filterType: ClipboardContentType? = nil
}

public struct ClipboardHistoryView: View {
    @Binding var searchText: String
    @ObservedObject var manager = ClipboardManager.shared
    @StateObject private var vm = ClipboardHistoryVM()

    private var filteredEntries: [ClipboardEntry] {
        manager.entries.filter { entry in
            if let f = vm.filterType, entry.contentType != f { return false }
            let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
            if q.isEmpty { return true }
            return (entry.text ?? "").localizedCaseInsensitiveContains(q)
                || entry.previewTitle.localizedCaseInsensitiveContains(q)
                || (entry.sourceAppName ?? "").localizedCaseInsensitiveContains(q)
        }
    }

    private var selectedEntry: ClipboardEntry? {
        if let id = vm.selectedID, let found = filteredEntries.first(where: { $0.id == id }) {
            return found
        }
        return filteredEntries.first
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Filter Pills + Clear
            HStack(spacing: 6) {
                filterPill(title: "All", type: nil)
                filterPill(title: "Text", type: .text)
                filterPill(title: "Links", type: .link)
                filterPill(title: "Colors", type: .color)
                filterPill(title: "Images", type: .image)
                filterPill(title: "Files", type: .file)
                Spacer()
                Text("Free: \(AppState.shared.settings.clipboardRetention.title)")
                    .font(.system(size: 11))
                    .foregroundColor(KeyCastTheme.textSecondary)
                Button("Clear Unpinned") {
                    manager.clearUnpinned()
                }
                .buttonStyle(KeyCastSecondaryButtonStyle())
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)

            Rectangle().fill(KeyCastTheme.border).frame(height: 1)

            if filteredEntries.isEmpty {
                VStack(spacing: 10) {
                    PremiumIconBadge(symbol: "doc.on.clipboard", color: .orange, size: 42)
                    Text("No Clipboard Entries")
                        .font(.headline)
                        .foregroundColor(.white)
                    Text("Copy text, links, images, or files anywhere on macOS to see them here.")
                        .font(.caption)
                        .foregroundColor(KeyCastTheme.textSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.bottom, 44)
            } else {
                HStack(spacing: 0) {
                    // Left List
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(spacing: 2) {
                                ForEach(filteredEntries) { entry in
                                    let isSel = selectedEntry?.id == entry.id
                                    HStack(spacing: 9) {
                                        Image(systemName: iconFor(entry.contentType))
                                            .font(.system(size: 12.5))
                                            .foregroundColor(entry.isPinned ? .orange : KeyCastTheme.accentBlue)
                                            .frame(width: 18)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(entry.previewTitle)
                                                .font(.system(size: 12.5, weight: .medium))
                                                .foregroundColor(.white)
                                                .lineLimit(1)
                                            HStack(spacing: 5) {
                                                if let app = entry.sourceAppName { Text(app) }
                                                Text("•")
                                                Text(entry.lastCopiedAt, style: .relative)
                                            }
                                            .font(.system(size: 10.5))
                                            .foregroundColor(KeyCastTheme.textSecondary)
                                        }
                                        Spacer()
                                        if entry.isPinned {
                                            Image(systemName: "pin.fill")
                                                .font(.system(size: 10))
                                                .foregroundColor(.orange)
                                        }
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 7)
                                    .background(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .fill(isSel ? KeyCastTheme.selected : Color.clear)
                                    )
                                    .id(entry.id)
                                    .contentShape(Rectangle())
                                    .onTapGesture(count: 2) {
                                        manager.copyToClipboard(entry, pasteDirectly: AppState.shared.settings.clipboardPasteDirectly)
                                    }
                                    .onTapGesture { vm.selectedID = entry.id }
                                }
                            }
                            .padding(8)
                        }
                        .onChange(of: vm.selectedID) { _, newID in
                            if let id = newID {
                                withAnimation(.easeOut(duration: 0.08)) {
                                    proxy.scrollTo(id, anchor: .center)
                                }
                            }
                        }
                    }
                    .frame(width: 295)

                    Rectangle().fill(KeyCastTheme.border).frame(width: 1)

                    // Right Preview Pane
                    if let entry = selectedEntry {
                        VStack(alignment: .leading, spacing: 10) {
                            ScrollView {
                                previewBody(for: entry)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(12)
                            }
                            .background(KeyCastTheme.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(KeyCastTheme.border, lineWidth: 0.6))

                            VStack(alignment: .leading, spacing: 5) {
                                metadataRow("Type", entry.contentType.rawValue.capitalized)
                                if let app = entry.sourceAppName { metadataRow("Source", app) }
                                if entry.contentType == .text || entry.contentType == .link {
                                    metadataRow("Size", "\(entry.characterCount) chars • \(entry.wordCount) words")
                                }
                                metadataRow("Copied", "\(entry.copyCount) time(s)")
                            }
                            .font(.system(size: 11))
                            .padding(.horizontal, 4)

                            HStack(spacing: 8) {
                                Button("Paste") {
                                    manager.copyToClipboard(entry, pasteDirectly: true)
                                }
                                .buttonStyle(KeyCastPrimaryButtonStyle(color: KeyCastTheme.accentBlue))

                                Button("Copy") {
                                    manager.copyToClipboard(entry, pasteDirectly: false)
                                }
                                .buttonStyle(KeyCastSecondaryButtonStyle())

                                Button(entry.isPinned ? "Unpin" : "Pin") {
                                    manager.togglePin(entry)
                                }
                                .buttonStyle(KeyCastSecondaryButtonStyle())

                                Spacer()

                                Button {
                                    manager.delete(entry)
                                } label: {
                                    Image(systemName: "trash")
                                }
                                .buttonStyle(KeyCastSecondaryButtonStyle(isDestructive: true))
                            }
                            .padding(.bottom, 42)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            }
        }
        .background(KeyCastTheme.bg)
        .onAppear {
            if vm.selectedID == nil { vm.selectedID = filteredEntries.first?.id }
        }
        .onChange(of: searchText) { _, _ in
            vm.selectedID = filteredEntries.first?.id
        }
        .onReceive(AppState.shared.navMoveSubject) { delta in
            let list = filteredEntries
            guard !list.isEmpty else { return }
            let curIdx = list.firstIndex(where: { $0.id == selectedEntry?.id }) ?? 0
            let nextIdx = max(0, min(list.count - 1, curIdx + delta))
            vm.selectedID = list[nextIdx].id
        }
        .onReceive(AppState.shared.navActivateSubject) {
            if let entry = selectedEntry {
                manager.copyToClipboard(entry, pasteDirectly: AppState.shared.settings.clipboardPasteDirectly)
            }
        }
    }

    @ViewBuilder
    private func previewBody(for entry: ClipboardEntry) -> some View {
        switch entry.contentType {
        case .text, .link:
            Text(entry.text ?? "")
                .font(.system(size: 12.5, design: entry.contentType == .text ? .monospaced : .default))
                .foregroundColor(.white.opacity(0.92))
                .textSelection(.enabled)
        case .color:
            VStack(alignment: .leading, spacing: 10) {
                if let txt = entry.text, let calc = CalculatorService.shared.evaluate(txt), let nsColor = calc.color {
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Color(nsColor: nsColor))
                        .frame(height: 90)
                }
                Text(entry.text ?? "")
                    .font(.system(size: 14, weight: .semibold, design: .monospaced))
                    .foregroundColor(.white)
                    .textSelection(.enabled)
            }
        case .image:
            if let imgName = entry.imageFileName,
               let img = NSImage(contentsOf: PersistenceStore.shared.loadClipboardImageURL(fileName: imgName)) {
                Image(nsImage: img)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxHeight: 200)
                    .cornerRadius(8)
            } else {
                Text("Image unavailable").foregroundColor(KeyCastTheme.textSecondary)
            }
        case .file:
            VStack(alignment: .leading, spacing: 6) {
                ForEach(entry.filePaths ?? [], id: \.self) { p in
                    HStack {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: p))
                            .resizable()
                            .frame(width: 20, height: 20)
                        Text(p)
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundColor(.white)
                            .lineLimit(2)
                    }
                }
            }
        }
    }

    private func metadataRow(_ k: String, _ v: String) -> some View {
        HStack {
            Text(k).foregroundColor(KeyCastTheme.textSecondary)
            Spacer()
            Text(v).foregroundColor(.white.opacity(0.88))
        }
    }

    private func filterPill(title: String, type: ClipboardContentType?) -> some View {
        let active = vm.filterType == type
        return Button(title) { vm.filterType = type }
            .buttonStyle(.plain)
            .font(.system(size: 11.5, weight: active ? .semibold : .regular))
            .foregroundColor(active ? .white : KeyCastTheme.textSecondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 4.5)
            .background(active ? KeyCastTheme.selected : KeyCastTheme.surface, in: Capsule())
            .overlay(Capsule().stroke(active ? Color.white.opacity(0.2) : KeyCastTheme.border, lineWidth: 0.6))
    }

    private func iconFor(_ type: ClipboardContentType) -> String {
        switch type {
        case .text: return "doc.text"
        case .link: return "link"
        case .color: return "paintpalette"
        case .image: return "photo"
        case .file: return "folder"
        }
    }
}
