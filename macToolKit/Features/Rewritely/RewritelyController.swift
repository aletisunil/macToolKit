import AppKit
import CoreGraphics
import Combine

/// Watches typing through a listen-only key tap. When the buffer ends with a
/// configured trigger word, rewrites the focused field's text in place.
/// Accessibility reads the field to find the text before the trigger; the
/// result goes back in through normal selection and paste key presses.
/// Fields that hide their value from Accessibility take a clipboard path.
@MainActor
final class RewritelyController: ObservableObject {
    let triggers = TriggerStore()
    private let engine = RewriteEngine()

    @Published private(set) var tapActive = false

    enum RewriteState { case idle, working, done, failed }

    /// How the last rewrite went. `failed` covers every end without a new
    /// text: an error, a cancel, or no trigger at the caret.
    @Published private(set) var rewrite: RewriteState = .idle

    private var tap: EventTap!
    private var buffer = ""
    private var busy = false
    /// The running rewrite has put its text in.
    private var pasted = false
    private var interactionGeneration = 0
    private var activationObserver: NSObjectProtocol?

    init() {
        // A listen-only tap at the end of the session pipeline, on its own
        // thread like every other tap: a tap on the main run loop dies with
        // `tapDisabledByTimeout` whenever the main thread stalls. The event is
        // decoded on the tap thread and handled on main, in arrival order.
        tap = EventTap(name: "RewritelyTap",
                       events: [.keyDown, .leftMouseDown, .rightMouseDown],
                       location: .cgSessionEventTap,
                       place: .tailAppendEventTap,
                       options: .listenOnly) { [weak self] type, event in
            let input = TypedInput(type: type, event: event)
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.handle(input) }
            }
            return true
        }
        tap.$isActive.assign(to: &$tapActive)
    }

    func start() {
        tap.start()
        // Switching apps means a different text field - drop the buffer.
        guard activationObserver == nil else { return }
        activationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.buffer = "" }
        }
    }

    func stop() {
        tap.stop()
        buffer = ""
        if let activationObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(activationObserver)
            self.activationObserver = nil
        }
    }

    // MARK: Buffer

    /// The buffer follows the keys typed since the last click or app switch.
    /// It is only a hint: an edit it can't follow (word delete, autocorrect,
    /// an input method) leaves it out of step with the field, so the field
    /// itself is checked before anything is changed (`runRewrite`).
    private func handle(_ input: TypedInput) {
        if busy {
            if !input.isSynthetic {
                interactionGeneration &+= 1
            }
            return
        }

        guard case let .key(keyCode, flags, typed) = input.kind else {
            buffer = "" // a click can move the caret
            return
        }

        if flags.contains(.maskCommand) || flags.contains(.maskControl) {
            buffer = ""
            return
        }

        if keyCode == KeyCode.delete {
            // ⌥⌫ deletes a word, and how much that is depends on the field.
            if flags.contains(.maskAlternate) {
                buffer = ""
            } else if !buffer.isEmpty {
                buffer.removeLast()
            }
            return
        }

        guard !typed.isEmpty else { return }

        // Arrows/function keys land in the Unicode PUA range - cursor moved,
        // buffer no longer reflects what's at the insertion point.
        if typed.unicodeScalars.contains(where: { (0xF700...0xF8FF).contains($0.value) }) {
            buffer = ""
            return
        }

        buffer += typed
        if buffer.count > 128 {
            buffer.removeFirst(buffer.count - 128)
        }

        if let trigger = triggers.match(suffixOf: buffer) {
            buffer = ""
            busy = true
            pasted = false
            rewrite = .working
            Task { @MainActor in
                await self.runRewrite(trigger)
                self.busy = false
                self.rewrite = self.pasted ? .done : .failed
            }
        }
    }

    // MARK: Rewrite flow

    private func runRewrite(_ trigger: RewriteTrigger) async {
        let generation = interactionGeneration
        // Let the final trigger keystroke settle in the target app.
        try? await Task.sleep(for: .milliseconds(120))
        guard interactionGeneration == generation else { return }

        // AX is safe for reading the field, but writing kAXValue directly is
        // not: several web/Electron editors update their visible AX value
        // without updating the real editor model. The field then appears
        // rewritten but can no longer be edited or copied correctly. Use AX
        // only to capture the exact text around the caret, then commit the
        // result through normal keyboard selection and paste events.
        //
        // Read off the main thread: a busy app can take its time to answer.
        let field = await Task.detached { AXText.focusedField() }.value
        guard interactionGeneration == generation else { return }

        switch Self.target(for: trigger.word, value: field?.value, cursor: field?.cursor) {
        case let .caret(before, after):
            guard let element = field?.element else { return }
            await rewriteUsingAXSnapshot(trigger, element: element,
                                         before: before, after: after,
                                         interactionGeneration: generation)
        case .clipboard:
            await rewriteViaClipboard(trigger, interactionGeneration: generation)
        case .none:
            // The field doesn't hold the trigger where the caret is: the
            // buffer was out of step (see `handle`). Touch nothing.
            return
        }
    }

    enum RewriteTarget: Equatable {
        /// The trigger sits right before the caret in a field AX can read.
        case caret(before: String, after: String)
        /// AX can't read the field (or can't say where the caret is), so the
        /// keyboard has to find the text.
        case clipboard
        /// AX can read the field, and the trigger isn't at the caret.
        case none
    }

    /// Where the rewrite acts, decided from the field rather than the typing
    /// buffer. The clipboard path removes the trigger by pressing Delete
    /// blindly, so it only runs when AX can't see the field at all, or can't
    /// place the caret in a value that does contain the trigger.
    static func target(for word: String, value: String?, cursor: NSRange?) -> RewriteTarget {
        guard let value else { return .clipboard }
        if let split = splitAtCursor(word, value: value, cursor: cursor) {
            return .caret(before: split.before, after: split.after)
        }
        if cursor == nil, value.contains(word) { return .clipboard }
        return .none
    }

    private func rewriteUsingAXSnapshot(_ trigger: RewriteTrigger, element: AXText.Element,
                                        before: String, after: String,
                                        interactionGeneration generation: Int) async {
        guard await removeTrigger(trigger.word,
                                  interactionGeneration: generation) else { return }

        guard !before.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            // Nothing to rewrite — removing the trigger is enough.
            return
        }

        PointerHUD.shared.show("Rewriting…")
        do {
            let rewritten = try await engine.rewrite(before, using: trigger)
            let unchanged = await Task.detached {
                AXText.isFocused(element.element)
                    && AXText.value(of: element.element) == before + after
            }.value
            guard interactionGeneration == generation, unchanged else {
                PointerHUD.shared.flash("Rewrite cancelled: text changed")
                return
            }

            let pasteboard = NSPasteboard.general
            let savedClipboard = Self.snapshot(pasteboard)
            let changeCount = pasteboard.changeCount
            await pasteReplacingTextBeforeCursor(
                with: rewritten, savedClipboard: savedClipboard,
                expectedChangeCount: changeCount,
                interactionGeneration: generation)
        } catch {
            PointerHUD.shared.flash("Rewrite failed: \(error.localizedDescription)")
        }
    }

    /// Fallback for fields without a readable AX value: backspace the trigger,
    /// select from the caret to the start, copy to read the text, then paste
    /// the rewrite over that same range.
    private func rewriteViaClipboard(_ trigger: RewriteTrigger,
                                     interactionGeneration generation: Int) async {
        guard await removeTrigger(trigger.word,
                                  interactionGeneration: generation) else { return }

        let pasteboard = NSPasteboard.general
        let savedItems = Self.snapshot(pasteboard)
        pasteboard.clearContents()

        // Select only the text before the caret (the trigger was just removed),
        // so text after the trigger survives the paste.
        await KeySim.selectToStart()
        await KeySim.copy()
        let copiedTextChangeCount = pasteboard.changeCount
        try? await Task.sleep(for: .milliseconds(100))

        guard interactionGeneration == generation,
              pasteboard.changeCount == copiedTextChangeCount else {
            restore(pasteboard, to: savedItems,
                    ifChangeCountIs: copiedTextChangeCount)
            PointerHUD.shared.flash("Rewrite cancelled: text changed")
            return
        }

        guard let text = pasteboard.string(forType: .string),
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            restore(pasteboard, to: savedItems,
                    ifChangeCountIs: copiedTextChangeCount)
            PointerHUD.shared.flash("Rewritely: couldn't read the text field")
            return
        }

        // Leave the caret where it was instead of holding the user's text
        // selected during model generation.
        await KeySim.press(124) // kVK_RightArrow collapses to selection end

        PointerHUD.shared.show("Rewriting…")
        do {
            let rewritten = try await engine.rewrite(text, using: trigger)
            guard interactionGeneration == generation,
                  pasteboard.changeCount == copiedTextChangeCount else {
                restore(pasteboard, to: savedItems,
                        ifChangeCountIs: copiedTextChangeCount)
                PointerHUD.shared.flash("Rewrite cancelled: text changed")
                return
            }

            await pasteReplacingTextBeforeCursor(
                with: rewritten, savedClipboard: savedItems,
                expectedChangeCount: copiedTextChangeCount,
                interactionGeneration: generation)
        } catch {
            restore(pasteboard, to: savedItems,
                    ifChangeCountIs: copiedTextChangeCount)
            PointerHUD.shared.flash("Rewrite failed: \(error.localizedDescription)")
        }
    }

    private func removeTrigger(_ word: String,
                               interactionGeneration generation: Int) async -> Bool {
        for _ in word {
            guard interactionGeneration == generation else { return false }
            await KeySim.press(51) // kVK_Delete
        }
        return interactionGeneration == generation
    }

    /// Commits through real editor input so the target app updates its own
    /// model, undo stack, selection, and copy behavior. Clipboard restoration
    /// is conditional: if the user copies something before restoration, their
    /// newer clipboard wins.
    private func pasteReplacingTextBeforeCursor(
        with rewritten: String,
        savedClipboard: [NSPasteboardItem],
        expectedChangeCount: Int,
        interactionGeneration generation: Int
    ) async {
        let pasteboard = NSPasteboard.general
        guard interactionGeneration == generation,
              pasteboard.changeCount == expectedChangeCount else {
            PointerHUD.shared.flash("Rewrite cancelled: text changed")
            return
        }

        await KeySim.selectToStart()
        guard interactionGeneration == generation,
              pasteboard.changeCount == expectedChangeCount else {
            restore(pasteboard, to: savedClipboard,
                    ifChangeCountIs: expectedChangeCount)
            PointerHUD.shared.flash("Rewrite cancelled: text changed")
            return
        }

        pasteboard.clearContents()
        pasteboard.setString(rewritten, forType: .string)
        let replacementChangeCount = pasteboard.changeCount
        await KeySim.paste()
        pasted = true
        PointerHUD.shared.hide()

        // Pasteboard reads are normally synchronous, but allow the target app
        // a short turn before restoring rich clipboard contents.
        try? await Task.sleep(for: .milliseconds(150))
        restore(pasteboard, to: savedClipboard,
                ifChangeCountIs: replacementChangeCount)
    }

    /// Detached copy of everything on the pasteboard. `NSPasteboardItem`s
    /// belonging to the pasteboard are invalidated by `clearContents()`, so
    /// each item's data has to be copied out up front — and every type has to
    /// come along, not just plain text: the user's clipboard may well hold an
    /// image, files or rich text that the rewrite would otherwise destroy.
    private static func snapshot(_ pasteboard: NSPasteboard) -> [NSPasteboardItem] {
        (pasteboard.pasteboardItems ?? []).map { item in
            let copy = NSPasteboardItem()
            for type in item.types {
                if let data = item.data(forType: type) {
                    copy.setData(data, forType: type)
                }
            }
            return copy
        }
    }

    static func shouldRestorePasteboard(currentChangeCount: Int,
                                        expectedChangeCount: Int) -> Bool {
        currentChangeCount == expectedChangeCount
    }

    private func restore(_ pasteboard: NSPasteboard, to saved: [NSPasteboardItem],
                         ifChangeCountIs expectedChangeCount: Int) {
        guard Self.shouldRestorePasteboard(
            currentChangeCount: pasteboard.changeCount,
            expectedChangeCount: expectedChangeCount) else { return }
        pasteboard.clearContents()
        guard !saved.isEmpty else { return }
        pasteboard.writeObjects(saved)
    }

    /// Splits the field value at the caret into the text before the trigger and
    /// the text after it. The trigger must sit immediately before the caret;
    /// returns nil otherwise (so the caller falls back to the clipboard path).
    /// Offsets are UTF-16 to match AX text ranges and `NSString`.
    static func splitAtCursor(_ word: String, value: String,
                              cursor: NSRange?) -> (before: String, after: String)? {
        let ns = value as NSString
        let triggerLen = (word as NSString).length

        // Resolve the caret. With no range, fall back to end-of-field only when
        // the value actually ends with the trigger (single-line / suffix case).
        let caret: Int
        if let cursor, cursor.length == 0 {
            caret = cursor.location
        } else if cursor == nil, ns.hasSuffix(word) {
            caret = ns.length
        } else {
            return nil
        }

        guard caret >= triggerLen, caret <= ns.length else { return nil }
        let triggerRange = NSRange(location: caret - triggerLen, length: triggerLen)
        guard ns.substring(with: triggerRange) == word else { return nil }

        let before = ns.substring(to: caret - triggerLen)
        let after = ns.substring(from: caret)
        return (before, after)
    }
}

/// A key or click from the tap, decoded on the tap thread. `CGEvent` isn't
/// Sendable, so only the parts Rewritely reads cross to the main thread.
private struct TypedInput: Sendable {
    enum Kind: Sendable {
        case click
        case key(keyCode: Int64, flags: CGEventFlags, typed: String)
    }

    let kind: Kind
    /// Posted by Rewritely itself (`KeySim`), not typed by the user.
    let isSynthetic: Bool

    init(type: CGEventType, event: CGEvent) {
        isSynthetic = KeySim.isSynthetic(event)
        guard type == .keyDown else {
            kind = .click
            return
        }
        var length = 0
        var chars = [UniChar](repeating: 0, count: 4)
        event.keyboardGetUnicodeString(maxStringLength: 4,
                                       actualStringLength: &length,
                                       unicodeString: &chars)
        kind = .key(keyCode: event.getIntegerValueField(.keyboardEventKeycode),
                    flags: event.flags,
                    typed: String(utf16CodeUnits: chars, count: length))
    }
}

private enum KeyCode {
    static let delete: Int64 = 51
}
