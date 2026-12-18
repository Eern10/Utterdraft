import AppKit
import ApplicationServices
import Carbon

enum Shortcut: String, CaseIterable, Identifiable {
    case space = "⌥ ⇧ Space", r = "⌃ ⌥ R"
    var id: Self { self }
    var key: UInt32 { UInt32(self == .space ? kVK_Space : kVK_ANSI_R) }
    var modifiers: UInt32 { UInt32(self == .space ? optionKey | shiftKey : controlKey | optionKey) }
}

final class GlobalShortcut {
    private let identifier: UInt32
    init(identifier: UInt32 = 1) { self.identifier = identifier }
    var action: ((Bool) -> Void)?
    private var handler: EventHandlerRef?
    private var registration: EventHotKeyRef?

    func register(_ shortcut: Shortcut) -> Bool { register(key:shortcut.key, modifiers:shortcut.modifiers) }

    func register(key: UInt32, modifiers: UInt32) -> Bool {
        if handler == nil {
            let events = [kEventHotKeyPressed, kEventHotKeyReleased].map {
                EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32($0))
            }
            let installed = InstallEventHandler(GetApplicationEventTarget(), { _, event, pointer in
                guard let pointer, let event else { return OSStatus(eventNotHandledErr) }
                var keyID = EventHotKeyID()
                let result = GetEventParameter(event, EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &keyID)
                guard result == noErr, keyID.signature == 0x53545950, keyID.id == Unmanaged<GlobalShortcut>.fromOpaque(pointer).takeUnretainedValue().identifier else { return OSStatus(eventNotHandledErr) }
                Unmanaged<GlobalShortcut>.fromOpaque(pointer).takeUnretainedValue().action?(GetEventKind(event) == UInt32(kEventHotKeyPressed))
                return noErr
            }, events.count, events, Unmanaged.passUnretained(self).toOpaque(), &handler)
            guard installed == noErr else { return false }
        }
        if let registration { UnregisterEventHotKey(registration); self.registration = nil }
        return RegisterEventHotKey(key, modifiers, EventHotKeyID(signature: 0x53545950, id: identifier),
                                   GetApplicationEventTarget(), 0, &registration) == noErr
    }

    deinit {
        if let registration { UnregisterEventHotKey(registration) }
        if let handler { RemoveEventHandler(handler) }
    }
}

// Capture identity and selection coordinates. Only a writable selected-text attribute
// can be changed. Unsupported apps fall back to the saved draft.
enum InsertionResult {
    case inserted, targetChanged, unavailable

    var activity: String {
        switch self {
        case .inserted: return "Inserted into the original field."
        case .targetChanged: return "The original field or cursor changed. Your transcript is saved here."
        case .unavailable: return "Your transcript is saved here. Use Copy text to paste it yourself."
        }
    }
}

struct InsertionTarget {
    let pid: pid_t
    let element: AXUIElement
    let selection: CFRange
    let window: AXUIElement?
    let selectedSnapshot: String?

    init(pid:pid_t, element:AXUIElement, selection:CFRange, window:AXUIElement? = nil, selectedSnapshot:String? = nil) {
        self.pid=pid; self.element=element; self.selection=selection
        self.window=window; self.selectedSnapshot=selectedSnapshot
    }

    private static func attribute(_ name: String, of element: AXUIElement) -> CFTypeRef? {
        var result: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &result) == .success else { return nil }
        return result
    }

    static func secureFieldSubrole(_ subrole: String?) -> Bool {
        subrole == kAXSecureTextFieldSubrole as String
    }

    // Read only the role of the focused field; never read its contents.
    static func focusedFieldIsSecure() -> Bool {
        guard AXIsProcessTrusted(),
              let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier,
              pid != ProcessInfo.processInfo.processIdentifier else { return false }
        let application = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(application, 0.35)
        guard let object = attribute(kAXFocusedUIElementAttribute, of: application),
              CFGetTypeID(object) == AXUIElementGetTypeID() else { return false }
        return secureFieldSubrole(attribute(kAXSubroleAttribute, of: object as! AXUIElement) as? String)
    }

    static func capture() -> InsertionTarget? {
        guard AXIsProcessTrusted(),
              let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier,
              pid != ProcessInfo.processInfo.processIdentifier else { return nil }
        let application = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(application, 0.35)
        guard let object = attribute(kAXFocusedUIElementAttribute, of: application),
              CFGetTypeID(object) == AXUIElementGetTypeID() else { return nil }
        let element = object as! AXUIElement
        let subrole = attribute(kAXSubroleAttribute, of: element) as? String
        guard !secureFieldSubrole(subrole) else { return nil }
        var settable = DarwinBoolean(false)
        guard AXUIElementIsAttributeSettable(element, kAXSelectedTextAttribute as CFString, &settable) == .success,
              settable.boolValue, let range = attribute(kAXSelectedTextRangeAttribute, of: element),
              CFGetTypeID(range) == AXValueGetTypeID() else { return nil }
        var selection = CFRange()
        guard AXValueGetValue(range as! AXValue, .cfRange, &selection),
              selection.location >= 0, selection.length >= 0,
              selection.location <= Int.max - selection.length else { return nil }
        let windowObject = attribute(kAXWindowAttribute, of: element) ?? attribute(kAXFocusedWindowAttribute, of: application)
        guard let windowObject, CFGetTypeID(windowObject) == AXUIElementGetTypeID() else { return nil }
        let window = windowObject as! AXUIElement
        var selected: String?
        if selection.length > 0 {
            guard selection.length <= 12000,
                  let text = attribute(kAXSelectedTextAttribute, of: element) as? String,
                  text.utf16.count == selection.length else { return nil }
            selected = text
        }
        return InsertionTarget(pid:pid, element:element, selection:selection, window:window, selectedSnapshot:selected)
    }

    func selectedText() -> String? {
        guard selection.length > 0, selection.length <= 12000 else { return nil }
        return Self.attribute(kAXSelectedTextAttribute, of: element) as? String
    }

    func replaceSelection(_ original: String, with proposal: String) -> Bool {
        guard let current = Self.capture(), matches(current), current.selectedText() == original,
              let latest = Self.capture(), matches(latest), latest.selectedText() == original else { return false }
        return AXUIElementSetAttributeValue(element, kAXSelectedTextAttribute as CFString, proposal as CFString) == .success
    }

    func matches(_ other: InsertionTarget) -> Bool {
        let sameWindow:Bool
        switch (window,other.window) {
        case let (left?,right?): sameWindow=CFEqual(left,right)
        case (nil,nil): sameWindow=true
        default: sameWindow=false
        }
        return sameWindow && other.pid == pid && CFEqual(other.element, element) &&
            other.selection.location == selection.location && other.selection.length == selection.length &&
            other.selectedSnapshot == selectedSnapshot
    }

    private func neighbor(at position: Int) -> Character? {
        var range = CFRange(location: position, length: 1)
        guard position >= 0, let value = AXValueCreate(.cfRange, &range) else { return nil }
        var result: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(element, kAXStringForRangeParameterizedAttribute as CFString,
                                                         value, &result) == .success else { return nil }
        return (result as? String)?.first
    }

    static func spaced(_ text: String, before: Character?, after: Character?, language: String) -> String {
        guard !["zh","ja","auto"].contains(language), let first = text.first, let last = text.last else { return text }
        func word(_ c: Character) -> Bool { c.isLetter || c.isNumber }
        let punctuation = ".,!?;:"
        let prefix = before.map { (word($0) || punctuation.contains($0)) && word(first) } ?? false
        let suffix = after.map { word($0) && (word(last) || punctuation.contains(last)) } ?? false
        return (prefix ? " " : "") + text + (suffix ? " " : "")
    }

    func insert(_ text: String, language: String) -> InsertionResult {
        apply(text, language: language, capture: Self.capture, neighbor: neighbor) { value in
            AXUIElementSetAttributeValue(element, kAXSelectedTextAttribute as CFString, value as CFString) == .success
        }
    }

    func apply(_ text: String, language: String, capture: () -> InsertionTarget?,
               neighbor: (Int) -> Character?, write: (String) -> Bool) -> InsertionResult {
        guard let current = capture(), matches(current) else { return .targetChanged }
        let value = Self.spaced(text, before: neighbor(selection.location - 1),
                                after: neighbor(selection.location + selection.length), language: language)
        // AX requests can take time. Check the original target again after computing spacing.
        guard let latest = capture(), matches(latest) else { return .targetChanged }
        return write(value) ? .inserted : .unavailable
    }
}
