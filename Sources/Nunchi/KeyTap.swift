import AppKit
import Carbon.HIToolbox

struct Shortcut: Codable, Equatable {
    var keyCode: Int64
    var modifiers: UInt64
    var display: String

    static let standard = Shortcut(keyCode: Int64(kVK_ANSI_F), modifiers: CGEventFlags.maskAlternate.rawValue, display: "⌥F")
    private static let key = "shortcut"

    static func load() -> Shortcut {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(Shortcut.self, from: $0) } ?? standard
    }

    func save() {
        UserDefaults.standard.set(try? JSONEncoder().encode(self), forKey: Self.key)
    }
}

/// Global press-and-hold shortcut through a CGEventTap. Carbon's RegisterEventHotKey would be simpler, but macOS 15+
/// refuses shortcuts whose only modifier is Option, which rules out the ⌥F default.
final class KeyTap {
    var shortcut = Shortcut.standard
    var onPress: () -> Void = {}
    var onRelease: () -> Void = {}
    /// Offered each ⌃← / ⌃→ press (a marked copy of its key-down) before the system, which switches the Space of the
    /// display under the pointer, sees it. Returning true holds the key back; the taker re-sends it with post(_:).
    var deferSpaceSwitch: (CGEvent) -> Bool = { _ in false }
    private var deferredUp: Int64?
    /// Runs synchronously on each trackpad Space-swipe event before the Dock, which switches the display under the
    /// pointer, sees it. Swipes can't be held back like keys without breaking the gesture, so this may only adjust it.
    var beforeDockSwipe: (CGEvent) -> Void = { _ in }
    /// The undocumented event type the trackpad's Space and Mission Control swipes arrive as (NSEventTypeDockGesture).
    private static let dockSwipe: UInt32 = 30
    /// Set while recording: the next key press with a modifier becomes the shortcut (nil if Esc cancelled).
    var onRecorded: ((Shortcut?) -> Void)?
    private var tap: CFMachPort?
    private var held: Int64?
    private static let modifierMask: CGEventFlags = [.maskCommand, .maskAlternate, .maskControl, .maskShift]

    /// False until Accessibility is granted.
    func start() -> Bool {
        if tap != nil { return true }
        let mask = CGEventMask(1 << CGEventType.keyDown.rawValue | 1 << CGEventType.keyUp.rawValue | 1 << Self.dockSwipe)
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                          eventsOfInterest: mask, callback: { _, type, event, ctx in
                                              Unmanaged<KeyTap>.fromOpaque(ctx!).takeUnretainedValue().handle(type, event)
                                          }, userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return false }
        self.tap = tap
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        return true
    }

    private func handle(_ type: CGEventType, _ e: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return Unmanaged.passUnretained(e)
        }
        if e.getIntegerValueField(.eventSourceUserData) == Self.ownEvent { return Unmanaged.passUnretained(e) }
        if type.rawValue == Self.dockSwipe {
            beforeDockSwipe(e)
            return Unmanaged.passUnretained(e)
        }
        let code = e.getIntegerValueField(.keyboardEventKeycode)
        let flags = e.flags.intersection(Self.modifierMask)
        // the held key's auto-repeat and key-up are ours even if the modifier was let go first
        if code == held {
            if type == .keyUp {
                held = nil
                DispatchQueue.main.async(execute: onRelease)
            }
            return nil
        }
        if type == .keyDown, let record = onRecorded {
            if code == kVK_Escape {
                onRecorded = nil
                DispatchQueue.main.async { record(nil) }
            } else if !flags.isEmpty {
                onRecorded = nil
                let s = Shortcut(keyCode: code, modifiers: flags.rawValue, display: Self.describe(code, flags, e))
                DispatchQueue.main.async { record(s) }
            }
            return nil
        }
        if type == .keyDown, code == shortcut.keyCode, flags.rawValue == shortcut.modifiers {
            held = code
            // the work touches other apps over AX and may be slow; a slow callback gets the tap disabled
            DispatchQueue.main.async(execute: onPress)
            return nil
        }
        if type == .keyUp, code == deferredUp {
            deferredUp = nil
            return nil
        }
        if type == .keyDown, flags == .maskControl, code == kVK_LeftArrow || code == kVK_RightArrow,
           e.getIntegerValueField(.keyboardEventAutorepeat) == 0, let copy = e.copy() {
            copy.setIntegerValueField(.eventSourceUserData, value: Self.ownEvent)
            if deferSpaceSwitch(copy) {
                deferredUp = code
                return nil
            }
        }
        return Unmanaged.passUnretained(e)
    }

    /// Marks keys Nunchi re-posts, so the tap lets them through.
    private static let ownEvent: Int64 = 0x475A_4D56

    /// Sends a ⌃← / ⌃→ held back by deferSpaceSwitch, as a full press (its key-up was held back too).
    static func post(_ keyDown: CGEvent) {
        keyDown.post(tap: .cghidEventTap)
        if let up = keyDown.copy() {
            up.type = .keyUp
            up.post(tap: .cghidEventTap)
        }
    }

    private static func describe(_ code: Int64, _ flags: CGEventFlags, _ e: CGEvent) -> String {
        var s = ""
        if flags.contains(.maskControl) { s += "⌃" }
        if flags.contains(.maskAlternate) { s += "⌥" }
        if flags.contains(.maskShift) { s += "⇧" }
        if flags.contains(.maskCommand) { s += "⌘" }
        let named: [Int: String] = [kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
                                    kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫"]
        let key = named[Int(code)] ?? NSEvent(cgEvent: e)?.charactersIgnoringModifiers?.uppercased() ?? "#\(code)"
        return s + key
    }
}
