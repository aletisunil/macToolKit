import AppKit
import CoreGraphics
import Combine

/// Semantic commands decoded from raw key events on the tap thread and
/// delivered to the controller on the main queue, in order.
enum SwitcherKeyEvent: Sendable {
    case show(slot: Int, reverse: Bool)
    case cycle(Int)
    case commit
    case cancel
    case action(WindowAction)
}

/// Actions on the selected window while the switcher is open.
enum WindowAction: Sendable {
    case close, minimize, hide, quit
}

/// What the tap thread needs to know about the current preferences. Pushed
/// from the controller under the core's lock whenever settings change.
struct SwitcherTapConfig: Sendable {
    struct Trigger: Sendable {
        let slot: Int
        let holdFlag: CGEventFlags
        let keyCode: Int64
    }

    var triggers: [Trigger] = []
    /// Frontmost app is on the don't-intercept list: let every trigger
    /// chord through (VMs, remote desktops).
    var suppressTrigger = false
}

/// Intercepts the trigger chords (⌥Tab, ⌘Tab, … — up to nine slots) with a
/// modifying event tap and, while the switcher is visible, swallows
/// keyboard input and turns it into `SwitcherKeyEvent`s. `flagsChanged`
/// (the modifier release that commits) is always passed through so modifier
/// state stays consistent system-wide. A ⌘Tab slot swallows the chord at
/// `.headInsertEventTap` before the Dock's switcher sees it.
///
/// The tap itself is an `EventTap` (own thread, watchdog, retries); this adds
/// the switcher's key handling and its recovery from a lost modifier release.
/// Requires Accessibility permission.
@MainActor
final class SwitcherTap {
    private let state = SwitcherTapState()
    private var tap: EventTap!
    private var activeSink: AnyCancellable?

    private(set) var tapActive = false

    /// Whether the tap is currently swallowing keys. Driven by the tap
    /// itself for the keyboard flow; the controller overrides it when the
    /// switcher hides for another reason (mouse click, feature disabled).
    var switcherVisible: Bool {
        get { state.isActive }
        set { state.setActive(newValue) }
    }

    /// Survives a stop/start cycle (permission poll, toggle).
    func setConfig(_ config: SwitcherTapConfig) {
        state.setConfig(config)
    }

    init() {
        let state = self.state
        tap = EventTap(name: "SwitcherTap",
                       events: [.keyDown, .keyUp, .flagsChanged],
                       location: .cgSessionEventTap,
                       place: .headInsertEventTap,
                       onDisabled: {
                           // The modifier-release that commits may have landed
                           // during the dead window; recover it from live
                           // modifier state instead of hanging.
                           state.commitIfHoldReleased()
                       },
                       handler: { type, event in
                           !state.handle(type: type, event: event)
                       })
        tap.onWatchdog = { active in
            // A dead tap must never leave the keyboard swallowed.
            if !active { state.setActive(false) }
            // Backstop for a modifier-release lost entirely, with no
            // follow-up event to trigger the per-event recovery.
            state.commitIfHoldReleased()
        }
    }

    func start(handler: @escaping @MainActor (SwitcherKeyEvent) -> Void,
               completion: @escaping @MainActor (Bool) -> Void) {
        state.setEmitter { event in
            // main-queue dispatch keeps events FIFO; Task {} would not.
            DispatchQueue.main.async {
                MainActor.assumeIsolated { handler(event) }
            }
        }
        activeSink = tap.$isActive.dropFirst().removeDuplicates().sink { [weak self] active in
            self?.tapActive = active
            completion(active)
        }
        tap.start()
    }

    func stop() {
        tap.stop()
        activeSink = nil
        state.setActive(false)
        state.setEmitter(nil)
        tapActive = false
    }
}

/// The switcher's key handling, run on the tap thread for every key event.
/// Shared with the main thread, so state is guarded by a lock.
private final class SwitcherTapState: @unchecked Sendable {
    private let lock = NSLock()
    private var active = false
    /// The hold modifier and cycle key of the trigger that opened the
    /// switcher; release of this modifier commits.
    private var activeHoldFlag = CGEventFlags.maskAlternate
    private var activeKeyCode: Int64 = KeyCode.tab
    private var config = SwitcherTapConfig()
    private var emitter: (@Sendable (SwitcherKeyEvent) -> Void)?

    var isActive: Bool { lock.withLock { active } }

    func setActive(_ value: Bool) {
        lock.withLock { active = value }
    }

    func setConfig(_ value: SwitcherTapConfig) {
        lock.withLock { config = value }
    }

    func setEmitter(_ value: (@Sendable (SwitcherKeyEvent) -> Void)?) {
        lock.withLock { emitter = value }
    }

    private func emit(_ event: SwitcherKeyEvent) {
        lock.withLock { emitter }?(event)
    }

    /// Safety net for the AltTab lesson that keyboard events are unreliable —
    /// the modifier-release that commits can be dropped or reordered, most
    /// notably when the tap is disabled by timeout and the release lands
    /// during the dead window. If we still think we're swallowing but the
    /// hold modifier is physically up, commit now from the live session
    /// state so the keyboard can never get stuck swallowed. No-op while the
    /// modifier is genuinely held, so it's cheap to call on every event.
    func commitIfHoldReleased() {
        let holdFlag: CGEventFlags? = lock.withLock { active ? activeHoldFlag : nil }
        guard let holdFlag, Self.liveModifierReleased(holdFlag) else { return }
        setActive(false)
        emit(.commit)
    }

    /// Whether `holdFlag` is physically up right now, read from the live
    /// combined session state rather than the droppable flagsChanged stream.
    /// fn (`maskSecondaryFn`) isn't reliably reported by `flagsState`, so it
    /// never counts as released here — the event-driven flagsChanged commit
    /// still covers fn holds.
    private static func liveModifierReleased(_ holdFlag: CGEventFlags) -> Bool {
        guard holdFlag != .maskSecondaryFn else { return false }
        return !CGEventSource.flagsState(.combinedSessionState).contains(holdFlag)
    }

    private enum KeyCode {
        static let tab: Int64 = 48
        static let escape: Int64 = 53
        static let delete: Int64 = 51
        static let returnKey: Int64 = 36
        static let keypadEnter: Int64 = 76
        static let leftArrow: Int64 = 123
        static let rightArrow: Int64 = 124
        static let downArrow: Int64 = 125
        static let upArrow: Int64 = 126
    }

    /// All modifiers any slot can use as a hold trigger — a chord only
    /// matches a slot when none of the *other* hold modifiers are down.
    private static let holdFlags: [CGEventFlags] =
        [.maskAlternate, .maskCommand, .maskControl, .maskSecondaryFn]

    /// Runs on the tap thread. Returns whether the event should be swallowed.
    func handle(type: CGEventType, event: CGEvent) -> Bool {
        let (active, holdFlag, keyCode, config) = lock.withLock {
            (self.active, self.activeHoldFlag, self.activeKeyCode, self.config)
        }
        let flags = event.flags

        switch type {
        case .keyDown:
            let code = event.getIntegerValueField(.keyboardEventKeycode)
            if active {
                handleWhileOpen(code: code, flags: flags,
                                cycleKey: keyCode, event: event)
                return true // switcher owns the keyboard while visible
            }
            guard !config.suppressTrigger else { return false }
            for trigger in config.triggers where trigger.keyCode == code {
                guard flags.contains(trigger.holdFlag) else { continue }
                // No other hold modifier may be down (shift is the reverse
                // key and always allowed).
                let others = Self.holdFlags.filter { $0 != trigger.holdFlag }
                guard !others.contains(where: flags.contains) else { continue }
                lock.withLock {
                    self.active = true
                    self.activeHoldFlag = trigger.holdFlag
                    self.activeKeyCode = trigger.keyCode
                }
                emit(.show(slot: trigger.slot, reverse: flags.contains(.maskShift)))
                return true
            }
            return false

        case .keyUp:
            // A key-up can arrive after the hold modifier was already
            // released (reordered/dropped flagsChanged); recover here.
            if active { commitIfHoldReleased() }
            // Swallow the key-ups matching swallowed key-downs.
            return active

        case .flagsChanged:
            if active, !flags.contains(holdFlag) {
                setActive(false)
                emit(.commit)
            }
            return false // modifier state must reach the rest of the system

        default:
            return false
        }
    }

    /// Keyboard handling while the switcher is up. Everything is swallowed;
    /// this only decides which semantic event to emit.
    private func handleWhileOpen(code: Int64, flags: CGEventFlags,
                                 cycleKey: Int64, event: CGEvent) {
        switch code {
        case cycleKey, KeyCode.tab:
            emit(.cycle(flags.contains(.maskShift) ? -1 : 1))
        case KeyCode.rightArrow, KeyCode.downArrow:
            emit(.cycle(1))
        case KeyCode.leftArrow, KeyCode.upArrow:
            emit(.cycle(-1))
        case KeyCode.escape:
            setActive(false)
            emit(.cancel)
        case KeyCode.returnKey, KeyCode.keypadEnter:
            setActive(false)
            emit(.commit)
        default:
            guard let text = Self.typedText(for: event, flags: flags) else { return }
            switch text.lowercased() {
            case "w": emit(.action(.close))
            case "m": emit(.action(.minimize))
            case "h": emit(.action(.hide))
            case "q": emit(.action(.quit))
            default: break
            }
        }
    }

    /// The character a key press would type with only Shift applied —
    /// layout-aware, with the hold modifier's ⌥/⌘ effects stripped so the
    /// W/M/H/Q action keys match while ⌥ is held (no "å" instead of "a").
    private static func typedText(for event: CGEvent, flags: CGEventFlags) -> String? {
        guard let copy = event.copy() else { return nil }
        copy.flags = flags.intersection(.maskShift)
        var length = 0
        var chars = [UniChar](repeating: 0, count: 4)
        copy.keyboardGetUnicodeString(maxStringLength: 4,
                                      actualStringLength: &length,
                                      unicodeString: &chars)
        guard length > 0 else { return nil }
        let text = String(utf16CodeUnits: chars, count: length)
        guard let scalar = text.unicodeScalars.first,
              !CharacterSet.controlCharacters.contains(scalar)
        else { return nil }
        return text
    }
}
