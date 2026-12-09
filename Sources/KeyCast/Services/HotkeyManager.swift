import Foundation
import Carbon
import AppKit

/// Global Carbon hotkey manager for KeyCast.
public final class HotkeyManager {
    public static let shared = HotkeyManager()

    private var eventHandlerRef: EventHandlerRef?
    private var registeredHotkeys: [UInt32: (ref: EventHotKeyRef, callback: () -> Void)] = [:]
    private var nextID: UInt32 = 1

    private init() {
        installHandler()
    }

    deinit {
        unregisterAll()
        if let handler = eventHandlerRef {
            RemoveEventHandler(handler)
        }
    }

    private func installHandler() {
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let ptr = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(
            GetApplicationEventTarget(),
            { (_, event, userData) -> OSStatus in
                guard let userData = userData, let event = event else { return noErr }
                let manager = Unmanaged<HotkeyManager>.fromOpaque(userData).takeUnretainedValue()
                var hotKeyID = EventHotKeyID()
                let status = GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )
                if status == noErr, let entry = manager.registeredHotkeys[hotKeyID.id] {
                    DispatchQueue.main.async {
                        entry.callback()
                    }
                }
                return noErr
            },
            1,
            &eventType,
            ptr,
            &eventHandlerRef
        )
    }

    @discardableResult
    public func register(config: HotkeyConfig, callback: @escaping () -> Void) -> UInt32? {
        let id = nextID
        nextID += 1
        let hotKeyID = EventHotKeyID(signature: OSType(0x4B435354), id: id) // 'KCST'
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(
            config.keyCode,
            config.modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &ref
        )
        if status == noErr, let ref = ref {
            registeredHotkeys[id] = (ref, callback)
            return id
        } else {
            NSLog("KeyCast HotkeyManager failed to register %@ (status: %d)", config.displayString, status)
            return nil
        }
    }

    public func unregister(id: UInt32) {
        if let entry = registeredHotkeys.removeValue(forKey: id) {
            UnregisterEventHotKey(entry.ref)
        }
    }

    public func unregisterAll() {
        for (_, entry) in registeredHotkeys {
            UnregisterEventHotKey(entry.ref)
        }
        registeredHotkeys.removeAll()
    }

    public static func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        var mod: UInt32 = 0
        if flags.contains(.command) { mod |= UInt32(cmdKey) }
        if flags.contains(.option) { mod |= UInt32(optionKey) }
        if flags.contains(.shift) { mod |= UInt32(shiftKey) }
        if flags.contains(.control) { mod |= UInt32(controlKey) }
        return mod
    }

    public static func displayString(keyCode: UInt32, modifiers: UInt32) -> String {
        var parts: [String] = []
        if (modifiers & UInt32(controlKey)) != 0 { parts.append("⌃") }
        if (modifiers & UInt32(optionKey)) != 0 { parts.append("⌥") }
        if (modifiers & UInt32(shiftKey)) != 0 { parts.append("⇧") }
        if (modifiers & UInt32(cmdKey)) != 0 { parts.append("⌘") }
        parts.append(keyName(for: keyCode))
        return parts.joined(separator: " ")
    }

    public static func keyName(for keyCode: UInt32) -> String {
        let map: [UInt32: String] = [
            0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X", 8: "C", 9: "V",
            11: "B", 12: "Q", 13: "W", 14: "E", 15: "R", 16: "Y", 17: "T",
            18: "1", 19: "2", 20: "3", 21: "4", 22: "6", 23: "5", 24: "=", 25: "9", 26: "7",
            27: "-", 28: "8", 29: "0", 30: "]", 31: "O", 32: "U", 33: "[", 34: "I", 35: "P",
            36: "Return", 37: "L", 38: "J", 39: "'", 40: "K", 41: ";", 42: "\\", 43: ",",
            44: "/", 45: "N", 46: "M", 47: ".", 48: "Tab", 49: "Space", 50: "`", 51: "Delete",
            53: "Esc", 123: "←", 124: "→", 125: "↓", 126: "↑"
        ]
        return map[keyCode] ?? "Key(\(keyCode))"
    }
}
