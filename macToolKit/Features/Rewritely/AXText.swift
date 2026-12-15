import AppKit
import ApplicationServices

/// Accessibility reads of the focused text field. Not tied to the main
/// thread: an app that is busy can take seconds to answer, so Rewritely
/// calls these from a background task.
enum AXText {
    /// Per-call limit for reads of the focused field. Set on that element
    /// only: a timeout on the system-wide element would change the default
    /// for every element in the process (see `AXWindow.appElement`).
    static let messagingTimeout: Float = 1

    /// An AXUIElement that can cross to and from the background task. AX
    /// elements are immutable references the AX API may use from any thread.
    struct Element: @unchecked Sendable {
        let element: AXUIElement
    }

    /// The focused field's value and caret, as far as AX exposes them.
    struct Field: Sendable {
        let element: Element
        let value: String?
        let cursor: NSRange?
    }

    static func focusedField() -> Field? {
        guard let element = focusedElement() else { return nil }
        return Field(element: Element(element: element),
                     value: value(of: element),
                     cursor: selectedRange(of: element))
    }

    static func focusedElement() -> AXUIElement? {
        let systemWide = AXUIElementCreateSystemWide()
        var focused: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(
            systemWide, kAXFocusedUIElementAttribute as CFString, &focused)
        guard result == .success, let focused,
              CFGetTypeID(focused) == AXUIElementGetTypeID() else { return nil }
        let element = focused as! AXUIElement
        AXUIElementSetMessagingTimeout(element, messagingTimeout)
        return element
    }

    static func value(of element: AXUIElement) -> String? {
        var value: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(
            element, kAXValueAttribute as CFString, &value)
        guard result == .success, let string = value as? String else { return nil }
        return string
    }

    /// The current selection / caret as a UTF-16 range. Length 0 is a caret.
    /// AX text ranges are UTF-16 offsets, matching String.utf16 / NSString.
    static func selectedRange(of element: AXUIElement) -> NSRange? {
        var value: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(
            element, kAXSelectedTextRangeAttribute as CFString, &value)
        guard result == .success, let value,
              CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        let axValue = value as! AXValue
        guard AXValueGetType(axValue) == .cfRange else { return nil }
        var range = CFRange()
        guard AXValueGetValue(axValue, .cfRange, &range) else { return nil }
        return NSRange(location: range.location, length: range.length)
    }

    static func isFocused(_ element: AXUIElement) -> Bool {
        guard let focused = focusedElement() else { return false }
        return CFEqual(focused, element)
    }
}

/// Posts synthetic keystrokes for the clipboard-based fallback path.
@MainActor
enum KeySim {
    private static let keyDelay: Duration = .milliseconds(25)
    /// Distinguishes our own keystrokes from user input in the listen-only
    /// event tap. Rewritely uses this to cancel a pending model response when
    /// the user edits, clicks, or copies while generation is in progress.
    private nonisolated static let eventMarker: Int64 = 0x4D_54_4B_52_57

    /// Called on the tap thread.
    nonisolated static func isSynthetic(_ event: CGEvent) -> Bool {
        event.getIntegerValueField(.eventSourceUserData) == eventMarker
    }

    static func press(_ keyCode: CGKeyCode, flags: CGEventFlags = []) async {
        let source = CGEventSource(stateID: .hidSystemState)
        if let down = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true) {
            down.flags = flags
            down.setIntegerValueField(.eventSourceUserData, value: eventMarker)
            down.post(tap: .cghidEventTap)
        }
        try? await Task.sleep(for: keyDelay)
        if let up = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false) {
            up.flags = flags
            up.setIntegerValueField(.eventSourceUserData, value: eventMarker)
            up.post(tap: .cghidEventTap)
        }
        try? await Task.sleep(for: keyDelay)
    }

    static func selectToStart() async { await press(126, flags: [.maskCommand, .maskShift]) } // Up: select to doc start
    static func copy() async { await press(8, flags: .maskCommand) }        // kVK_ANSI_C
    static func paste() async { await press(9, flags: .maskCommand) }       // kVK_ANSI_V
}
