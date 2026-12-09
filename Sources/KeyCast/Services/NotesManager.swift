import Foundation

/// Manages KeyCast Notes with Raycast Free-tier limit (maximum 5 notes).
public final class NotesManager: ObservableObject {
    public static let shared = NotesManager()

    @Published public private(set) var notes: [KeyCastNote] = []
    private let fileName = "notes.json"

    private init() {
        self.notes = PersistenceStore.shared.load([KeyCastNote].self, from: fileName, defaultValue: [])
        if notes.isEmpty {
            // Start with 0 notes (no fake sample data)
        }
    }

    public var canCreateNote: Bool {
        notes.count < KeyCastFreeLimits.maxFreeNotes
    }

    public var remainingFreeSlots: Int {
        max(0, KeyCastFreeLimits.maxFreeNotes - notes.count)
    }

    @discardableResult
    public func createNote(title: String = "Untitled Note", body: String = "") -> KeyCastNote? {
        guard canCreateNote else { return nil }
        let note = KeyCastNote(title: title, body: body)
        notes.insert(note, at: 0)
        save()
        return note
    }

    public func updateNote(_ note: KeyCastNote) {
        guard let idx = notes.firstIndex(where: { $0.id == note.id }) else { return }
        var updated = note
        updated.updatedAt = Date()
        notes[idx] = updated
        save()
    }

    public func togglePin(_ note: KeyCastNote) {
        guard let idx = notes.firstIndex(where: { $0.id == note.id }) else { return }
        notes[idx].isPinned.toggle()
        save()
    }

    public func deleteNote(_ note: KeyCastNote) {
        notes.removeAll { $0.id == note.id }
        save()
    }

    private func save() {
        PersistenceStore.shared.saveAsync(notes, to: fileName)
    }
}
