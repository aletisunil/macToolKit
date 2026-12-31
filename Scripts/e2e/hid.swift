// HID driver for the end-to-end tests: posts real input events at the HID
// level (so they pass through the app's event taps exactly like hardware
// input) and reads back window state through Accessibility.
//
// The process running this needs Accessibility access - `hid trust` checks.
//
// `key` and `keys` refuse (exit 2) while the Claude app is in front, because
// there Escape stops the command that is running and Return can send a
// message. An open macToolKit menu or switcher takes the keys itself, so then
// they are sent. `--force` sends them anyway.
//
//   hid trust                       Accessibility / event-posting access
//   hid key <keycode> [cmd|opt|shift|ctrl ...] [--force]
//                                   presses and releases the modifiers too,
//                                   except those `hid flags` already holds
//   hid flags [cmd|opt|shift|ctrl]  a modifier press (flagsChanged); no
//                                   modifier = release
//   hid switcher <process>          the process's switcher tiles in order,
//                                   "*" before the selected one, or "closed"
//   hid move <x> <y>                warp the pointer
//   hid pointer                     where the pointer is: x y
//   hid glide <x1> <y1> <x2> <y2>   real pointer motion in 20 steps
//   hid keys <keycode>[+cmd]:d|u ... [--force]
//                                   post key downs/ups in order, print the
//                                   key events apps receive (e.g. "8d 0u 8u")
//   hid listen <ms>                 print the key events hid itself sends in
//                                   that time, and the app each one goes to
//                                   (e.g. "8d com.apple.finder")
//   hid modifiers                   modifiers held down: "cmd shift" or "-"
//   hid click <x> <y> [opt]         left click, optionally with ⌥
//   hid side back|forward           mouse button 4 or 5 at the pointer
//   hid buttons <n>:d|g|u ...       other-mouse down/drag/up of zero-based button
//                                   n at the pointer, print what apps receive
//                                   (e.g. "3d 3g 3u")
//   hid scroll wheel|trackpad       post a +3 scroll, print the delta apps see
//   hid wheel v|h <lines> <count> <gap-ms> [cmd|opt|shift|ctrl ...]
//                                   count notched-wheel events of <lines> each,
//                                   vertical or horizontal (thumb wheel)
//   hid button <bundle-id> close|min|zoom
//                                   center of the focused window's traffic
//                                   light, and whether it is full screen
//   hid frame <bundle-id>           focused window frame: x y w h
//   hid frames <bundle-id> <ms>     sample the focused window's on-screen
//                                   frame for ms; print how many distinct
//                                   frames it went through (1 = a jump)
//   hid popover                     whether the green button's Move & Resize
//                                   menu is on screen: open|closed
//   hid front                       frontmost app's bundle id
//   hid top                         bundle id of the topmost ordinary
//                                   (layer 0) window's owner
//   hid clipboard                   names of the files on the pasteboard
//                                   ("-" when it holds no files)
//   hid visible                     main screen's visible frame: x y w h
//   hid rclick <x> <y>              right click
//   hid statusitem <process>        center of the process's menu bar extra: x y
//   hid menu <process>              the process's open menu: x y w h, or "closed"
//   hid menurow <process> <title>   a row of the open menu: x y w h, whether
//                                   it is selected, and the value of its
//                                   checkbox ("-" when it has none)
//   hid menuitems <process>         titles of the open menu's rows, one per
//                                   line, "*" before the highlighted one
//                                   (a row's subtitle follows its title
//                                   after ", " with newlines as " / ")
//   hid pixel <png> <fx> <fy>       r g b of an image at a fraction of its
//                                   width and height
import AppKit
import ApplicationServices

@_silgen_name("_AXUIElementGetWindow")
func _AXUIElementGetWindow(_ element: AXUIElement,
                           _ windowID: UnsafeMutablePointer<CGWindowID>) -> AXError

let force = CommandLine.arguments.contains("--force")
let args = CommandLine.arguments.filter { $0 != "--force" }
guard args.count > 1 else { fail("usage: see header") }

func fail(_ message: String) -> Never {
    FileHandle.standardError.write((message + "\n").data(using: .utf8)!)
    exit(2)
}

func number(_ index: Int) -> Double {
    guard args.count > index, let value = Double(args[index]) else { fail("missing number") }
    return value
}

func post(_ type: CGEventType, at point: CGPoint, flags: CGEventFlags = [],
          button: CGMouseButton = .left, buttonNumber: Int64? = nil) {
    guard let event = CGEvent(mouseEventSource: nil, mouseType: type,
                              mouseCursorPosition: point, mouseButton: button)
    else { fail("cannot create mouse event") }
    event.flags = flags
    if let buttonNumber {
        event.setIntegerValueField(.mouseEventButtonNumber, value: buttonNumber)
    }
    event.post(tap: .cghidEventTap)
}

func pointer() -> CGPoint { CGEvent(source: nil)?.location ?? .zero }

func focusedWindow(_ bundleID: String) -> AXUIElement {
    guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first
    else { fail("\(bundleID) is not running") }
    let element = AXUIElementCreateApplication(app.processIdentifier)
    var window: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, kAXFocusedWindowAttribute as CFString,
                                        &window) == .success, let window
    else { fail("\(bundleID) has no focused window") }
    guard let element = asElement(window) else { fail("\(bundleID)'s focused window is not an element") }
    return element
}

// An attribute value is any CF type the app sent; `as?` to a CF type always
// succeeds, so check the CF type ID before casting.
func asElement(_ value: CFTypeRef?) -> AXUIElement? {
    guard let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
    return unsafeDowncast(value, to: AXUIElement.self)
}

func asAXValue(_ value: CFTypeRef?) -> AXValue? {
    guard let value, CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
    return unsafeDowncast(value, to: AXValue.self)
}

func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
    var value: CFTypeRef?
    AXUIElementCopyAttributeValue(element, name as CFString, &value)
    return value
}

func frame(of element: AXUIElement) -> CGRect {
    var origin = CGPoint.zero
    var size = CGSize.zero
    if let value = asAXValue(attribute(element, kAXPositionAttribute)) {
        AXValueGetValue(value, .cgPoint, &origin)
    }
    if let value = asAXValue(attribute(element, kAXSizeAttribute)) {
        AXValueGetValue(value, .cgSize, &size)
    }
    return CGRect(origin: origin, size: size)
}

func modifierFlags(_ names: ArraySlice<String>) -> CGEventFlags {
    var flags: CGEventFlags = []
    for name in names {
        switch name {
        case "cmd": flags.insert(.maskCommand)
        case "opt": flags.insert(.maskAlternate)
        case "shift": flags.insert(.maskShift)
        case "ctrl": flags.insert(.maskControl)
        default: fail("unknown modifier \(name)")
        }
    }
    return flags
}

/// Marks the key events hid sends, so `listen` never prints the user's typing.
let keyMarker: Int64 = 4243

let modifierKeys: [(name: String, flag: CGEventFlags, keycode: CGKeyCode)] = [
    ("cmd", .maskCommand, 55), ("opt", .maskAlternate, 58),
    ("shift", .maskShift, 56), ("ctrl", .maskControl, 59),
]

func heldModifiers() -> CGEventFlags {
    CGEventSource.flagsState(.hidSystemState)
        .intersection([.maskCommand, .maskAlternate, .maskShift, .maskControl])
}

/// Presses and releases modifiers, the way the keyboard sends it
/// (flagsChanged), until exactly `wanted` is held. A key event that only
/// carries a modifier in its flags leaves the system thinking it is still down.
func setModifiers(_ wanted: CGEventFlags) {
    var held = heldModifiers()
    for (_, flag, keycode) in modifierKeys where held.contains(flag) != wanted.contains(flag) {
        held.formSymmetricDifference(flag)
        guard let event = CGEvent(keyboardEventSource: CGEventSource(stateID: .hidSystemState),
                                  virtualKey: keycode, keyDown: wanted.contains(flag))
        else { fail("cannot create flags event") }
        event.type = .flagsChanged
        event.flags = held
        event.post(tap: .cghidEventTap)
        usleep(10_000)
    }
}

func postKey(_ keycode: CGKeyCode, down: Bool, flags: CGEventFlags, source: CGEventSource?) {
    guard let event = CGEvent(keyboardEventSource: source, virtualKey: keycode, keyDown: down)
    else { fail("cannot create key event") }
    event.flags = flags
    event.setIntegerValueField(.eventSourceUserData, value: keyMarker)
    event.post(tap: .cghidEventTap)
}

/// Whether a key pressed now would land in the Claude app. macToolKit's menu
/// and switcher take the keyboard without becoming the frontmost app; both
/// are windows at the pop-up menu level.
func keysGoToClaude() -> Bool {
    guard !force, NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.anthropic.claudefordesktop"
    else { return false }
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    return !list.contains {
        guard $0[kCGWindowLayer as String] as? Int == Int(CGWindowLevelForKey(.popUpMenuWindow)),
              let pid = $0[kCGWindowOwnerPID as String] as? pid_t else { return false }
        let owner = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier ?? ""
        return owner.hasPrefix("com.sunilaleti.mactoolkit")
    }
}

/// Stops before a key press that would land in the Claude app, with nothing
/// left held down.
func refuse(_ keycode: CGKeyCode) -> Never {
    setModifiers([])
    usleep(50_000)
    fail("key \(keycode) not sent: the Claude app is in front and would get it. "
        + "Bring the app under test to the front, or pass --force.")
}

func printRect(_ rect: CGRect) {
    print(Int(rect.minX.rounded()), Int(rect.minY.rounded()),
          Int(rect.width.rounded()), Int(rect.height.rounded()))
}

func process(named name: String) -> AXUIElement {
    guard let app = NSWorkspace.shared.runningApplications.first(where: { $0.localizedName == name })
    else { fail("\(name) is not running") }
    return AXUIElementCreateApplication(app.processIdentifier)
}

func children(of element: AXUIElement) -> [AXUIElement] {
    attribute(element, kAXChildrenAttribute) as? [AXUIElement] ?? []
}

/// The process's menu bar extra (status item).
func statusItem(_ name: String) -> AXUIElement {
    guard let bar = asElement(attribute(process(named: name), kAXExtrasMenuBarAttribute)),
          let item = children(of: bar).first
    else { fail("\(name) has no menu bar extra") }
    return item
}

switch args[1] {
case "trust":
    print(AXIsProcessTrusted() && CGPreflightPostEventAccess() ? "trusted" : "untrusted")

case "key":
    let keycode = CGKeyCode(number(2))
    let flags = modifierFlags(args.dropFirst(3))
    if keysGoToClaude() { refuse(keycode) }
    // The modifiers the caller holds stay down: `hid flags cmd` followed by
    // `hid key 48 cmd` keeps the switcher open.
    let held = heldModifiers()
    let source = CGEventSource(stateID: .hidSystemState)
    setModifiers(held.union(flags))
    for down in [true, false] {
        postKey(keycode, down: down, flags: flags, source: source)
        usleep(20_000)
    }
    setModifiers(held)

case "flags":
    // Hold Cmd for the switcher, release it to commit.
    setModifiers(modifierFlags(args.dropFirst(2)))

case "modifiers":
    let held = heldModifiers()
    let names = modifierKeys.filter { held.contains($0.flag) }.map(\.name)
    print(names.isEmpty ? "-" : names.joined(separator: " "))

case "listen":
    // An annotated tap sees each event with the process it is routed to.
    let mask = CGEventMask(1 << CGEventType.keyDown.rawValue | 1 << CGEventType.keyUp.rawValue)
    let callback: CGEventTapCallBack = { _, type, event, _ in
        if type == .keyDown || type == .keyUp,
           event.getIntegerValueField(.eventSourceUserData) == 4243 {
            let pid = pid_t(event.getIntegerValueField(.eventTargetUnixProcessID))
            print("\(event.getIntegerValueField(.keyboardEventKeycode))\(type == .keyDown ? "d" : "u")",
                  NSRunningApplication(processIdentifier: pid)?.bundleIdentifier ?? "pid \(pid)")
        }
        return Unmanaged.passUnretained(event)
    }
    guard let tap = CGEvent.tapCreate(tap: .cgAnnotatedSessionEventTap, place: .tailAppendEventTap,
                                      options: .listenOnly, eventsOfInterest: mask,
                                      callback: callback, userInfo: nil)
    else { fail("cannot create listener tap") }
    CFRunLoopAddSource(CFRunLoopGetCurrent(),
                       CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
    CFRunLoopRunInMode(.defaultMode, number(2) / 1000, false)

case "switcher":
    // The switcher panel's tiles in order, one per line: "index label", with
    // a "*" before the selected one. "closed" when no panel is on screen.
    // Each tile is one accessibility element with its children hidden, so
    // tiles are the leaves that carry a description.
    func tiles(_ element: AXUIElement, _ found: inout [AXUIElement]) {
        let kids = children(of: element)
        if kids.isEmpty,
           (attribute(element, kAXDescriptionAttribute) as? String)?.isEmpty == false {
            found.append(element)
        }
        for child in kids { tiles(child, &found) }
    }
    let windows = attribute(process(named: args[2]), kAXWindowsAttribute) as? [AXUIElement] ?? []
    var found: [AXUIElement] = []
    for window in windows { tiles(window, &found) }
    if found.isEmpty { print("closed") }
    for (index, tile) in found.enumerated() {
        let selected = attribute(tile, kAXSelectedAttribute) as? Bool ?? false
        let label = attribute(tile, kAXDescriptionAttribute) as? String ?? "?"
        print("\(selected ? "*" : " ")\(index) \(label)")
    }

case "move":
    post(.mouseMoved, at: CGPoint(x: number(2), y: number(3)))

case "pointer":
    let location = CGEvent(source: nil)?.location ?? .zero
    print(Int(location.x.rounded()), Int(location.y.rounded()))

case "glide":
    let (x1, y1, x2, y2) = (number(2), number(3), number(4), number(5))
    for step in 0...20 {
        let t = Double(step) / 20
        post(.mouseMoved, at: CGPoint(x: x1 + (x2 - x1) * t, y: y1 + (y2 - y1) * t))
        usleep(10_000)
    }

case "keys":
    // Same listener as "scroll": a tail-appended session tap sees what apps
    // get, after every HID-level tap had its say.
    let steps: [(CGKeyCode, Bool, CGEventFlags)] = args.dropFirst(2).map { spec in
        let parts = spec.split(separator: ":")
        guard parts.count == 2 else { fail("bad key spec \(spec)") }
        let key = parts[0].split(separator: "+")
        guard let code = CGKeyCode(key[0]) else { fail("bad keycode in \(spec)") }
        return (code, parts[1] == "d", key.contains("cmd") ? .maskCommand : [])
    }
    let seen = NSMutableArray()
    let mask = CGEventMask(1 << CGEventType.keyDown.rawValue | 1 << CGEventType.keyUp.rawValue)
    let callback: CGEventTapCallBack = { _, type, event, refcon in
        let seen = Unmanaged<NSMutableArray>.fromOpaque(refcon!).takeUnretainedValue()
        if type == .keyDown || type == .keyUp {
            let code = event.getIntegerValueField(.keyboardEventKeycode)
            seen.add("\(code)\(type == .keyDown ? "d" : "u")")
        }
        return Unmanaged.passUnretained(event)
    }
    guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .tailAppendEventTap,
                                      options: .listenOnly, eventsOfInterest: mask,
                                      callback: callback,
                                      userInfo: Unmanaged.passUnretained(seen).toOpaque())
    else { fail("cannot create listener tap") }
    CFRunLoopAddSource(CFRunLoopGetCurrent(),
                       CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
    CGEvent.tapEnable(tap: tap, enable: true)
    // Built on the main thread: a key event made on any other thread before
    // the main thread has loaded the keyboard layout carries no characters.
    let source = CGEventSource(stateID: .hidSystemState)
    let held = heldModifiers()
    var pressed: Set<CGKeyCode> = []
    for (index, (code, down, flags)) in steps.enumerated() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2 + 0.03 * Double(index)) {
            // Checked at every press: the front app can change on the way.
            // The keys still down come up first; a key-up types nothing.
            if down, keysGoToClaude() {
                for key in pressed { postKey(key, down: false, flags: [], source: source) }
                refuse(code)
            }
            if down { pressed.insert(code) } else { pressed.remove(code) }
            postKey(code, down: down, flags: flags, source: source)
        }
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6 + 0.03 * Double(steps.count)) {
        setModifiers(held)
        usleep(50_000)
        print(seen.componentsJoined(by: " "))
        exit(0)
    }
    CFRunLoopRun()

case "click":
    let point = CGPoint(x: number(2), y: number(3))
    let flags: CGEventFlags = args.count > 4 && args[4] == "opt" ? .maskAlternate : []
    post(.mouseMoved, at: point)
    usleep(50_000)
    post(.leftMouseDown, at: point, flags: flags)
    usleep(30_000)
    post(.leftMouseUp, at: point, flags: flags)

case "side":
    let buttonNumber: Int64 = args.count > 2 && args[2] == "back" ? 3 : 4
    for type in [CGEventType.otherMouseDown, .otherMouseUp] {
        post(type, at: pointer(), button: .center, buttonNumber: buttonNumber)
        usleep(40_000)
    }

case "buttons":
    let steps: [(Int64, CGEventType)] = args.dropFirst(2).map { spec in
        let parts = spec.split(separator: ":")
        guard parts.count == 2, let number = Int64(parts[0]) else { fail("bad button spec \(spec)") }
        let type: CGEventType = switch parts[1] {
        case "d": .otherMouseDown
        case "g": .otherMouseDragged
        default: .otherMouseUp
        }
        return (number, type)
    }
    let seen = NSMutableArray()
    let mask = CGEventMask(1 << CGEventType.otherMouseDown.rawValue
        | 1 << CGEventType.otherMouseDragged.rawValue | 1 << CGEventType.otherMouseUp.rawValue)
    let callback: CGEventTapCallBack = { _, type, event, refcon in
        let seen = Unmanaged<NSMutableArray>.fromOpaque(refcon!).takeUnretainedValue()
        let code = switch type {
        case .otherMouseDown: "d"
        case .otherMouseDragged: "g"
        case .otherMouseUp: "u"
        default: "?"
        }
        seen.add("\(event.getIntegerValueField(.mouseEventButtonNumber))\(code)")
        return Unmanaged.passUnretained(event)
    }
    guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .tailAppendEventTap,
                                      options: .listenOnly, eventsOfInterest: mask,
                                      callback: callback,
                                      userInfo: Unmanaged.passUnretained(seen).toOpaque())
    else { fail("cannot create listener tap") }
    CFRunLoopAddSource(CFRunLoopGetCurrent(),
                       CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
    CGEvent.tapEnable(tap: tap, enable: true)
    for (index, (number, type)) in steps.enumerated() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2 + 0.04 * Double(index)) {
            post(type, at: pointer(), button: .center, buttonNumber: number)
        }
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6 + 0.04 * Double(steps.count)) {
        print(seen.componentsJoined(by: " "))
        exit(0)
    }
    CFRunLoopRun()

case "scroll":
    // A tail-appended session tap sees events after every HID-level tap -
    // which is what apps receive.
    let continuous = args.count > 2 && args[2] == "trackpad"
    let marker: Int64 = 4242
    let mask = CGEventMask(1 << CGEventType.scrollWheel.rawValue)
    let callback: CGEventTapCallBack = { _, type, event, _ in
        if type == .scrollWheel, event.getIntegerValueField(.eventSourceUserData) == 4242 {
            print(event.getIntegerValueField(.scrollWheelEventDeltaAxis1))
            exit(0)
        }
        return Unmanaged.passUnretained(event)
    }
    guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .tailAppendEventTap,
                                      options: .listenOnly, eventsOfInterest: mask,
                                      callback: callback, userInfo: nil)
    else { fail("cannot create listener tap") }
    CFRunLoopAddSource(CFRunLoopGetCurrent(),
                       CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
    CGEvent.tapEnable(tap: tap, enable: true)
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
        guard let event = CGEvent(scrollWheelEvent2Source: nil,
                                  units: continuous ? .pixel : .line, wheelCount: 1,
                                  wheel1: 3, wheel2: 0, wheel3: 0)
        else { fail("cannot create scroll event") }
        event.setIntegerValueField(.scrollWheelEventIsContinuous, value: continuous ? 1 : 0)
        event.setIntegerValueField(.eventSourceUserData, value: marker)
        event.post(tap: .cghidEventTap)
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 2) { fail("scroll event never arrived") }
    CFRunLoopRun()

case "wheel":
    // Line-based events with no continuous flag: what a notched mouse wheel
    // sends. Axis 1 is the main wheel, axis 2 the horizontal (thumb) wheel.
    guard args.count > 5 else { fail("usage: hid wheel v|h <lines> <count> <gap-ms> [mods]") }
    let horizontal = args[2] == "h"
    let lines = Int32(number(3))
    let count = Int(number(4))
    let gap = useconds_t(number(5) * 1000)
    let flags = modifierFlags(args.dropFirst(6))
    for index in 0..<count {
        guard let event = CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 2,
                                  wheel1: horizontal ? 0 : lines,
                                  wheel2: horizontal ? lines : 0, wheel3: 0)
        else { fail("cannot create scroll event") }
        event.setIntegerValueField(.scrollWheelEventIsContinuous, value: 0)
        event.flags = flags
        event.post(tap: .cghidEventTap)
        if index < count - 1 { usleep(gap) }
    }

case "button":
    guard args.count > 3 else { fail("usage: hid button <bundle-id> close|min|zoom") }
    let window = focusedWindow(args[2])
    let name = switch args[3] {
    case "close": kAXCloseButtonAttribute
    case "min": kAXMinimizeButtonAttribute
    default: kAXFullScreenButtonAttribute
    }
    guard let button = asElement(attribute(window, name)) else { fail("no \(args[3]) button") }
    let rect = frame(of: button)
    let fullScreen = attribute(window, "AXFullScreen") as? Bool ?? false
    print(Int(rect.midX), Int(rect.midY), fullScreen)

case "frame":
    guard args.count > 2 else { fail("usage: hid frame <bundle-id>") }
    printRect(frame(of: focusedWindow(args[2])))

case "frames":
    guard args.count > 3 else { fail("usage: hid frames <bundle-id> <ms>") }
    var id: CGWindowID = 0
    guard _AXUIElementGetWindow(focusedWindow(args[2]), &id) == .success else { fail("no window id") }
    let end = Date().addingTimeInterval(number(3) / 1000)
    var frames: [CGRect] = []
    while Date() < end {
        if let info = (CGWindowListCopyWindowInfo(.optionIncludingWindow, id) as? [[String: Any]])?.first,
           let bounds = (info[kCGWindowBounds as String] as? NSDictionary)
               .flatMap({ CGRect(dictionaryRepresentation: $0) }),
           bounds != frames.last {
            frames.append(bounds)
        }
        usleep(2000)
    }
    print(frames.count)

case "popover":
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    print(list.contains { $0[kCGWindowOwnerName as String] as? String == "ThemeWidgetControlViewService" }
          ? "open" : "closed")

case "front":
    print(NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "-")

case "top":
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                          kCGNullWindowID) as? [[String: Any]] ?? []
    let top = list.first { $0[kCGWindowLayer as String] as? Int == 0 }
    let pid = top?[kCGWindowOwnerPID as String] as? pid_t ?? 0
    print(NSRunningApplication(processIdentifier: pid)?.bundleIdentifier ?? "-")

case "clipboard":
    let urls = NSPasteboard.general.readObjects(forClasses: [NSURL.self],
                                                options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
    print(urls.isEmpty ? "-" : urls.map(\.lastPathComponent).sorted().joined(separator: " "))

case "visible":
    guard let screen = NSScreen.screens.first else { fail("no screen") }
    let visible = screen.visibleFrame
    printRect(CGRect(x: visible.minX, y: screen.frame.height - visible.maxY,
                     width: visible.width, height: visible.height))

case "rclick":
    let point = CGPoint(x: number(2), y: number(3))
    post(.mouseMoved, at: point)
    usleep(50_000)
    post(.rightMouseDown, at: point, button: .right)
    usleep(30_000)
    post(.rightMouseUp, at: point, button: .right)

case "statusitem":
    let item = frame(of: statusItem(args[2]))
    print(Int(item.midX), Int(item.midY))

case "menu":
    // Menus open at the pop-up menu level, above the menu bar's own windows.
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    let menu = list.first {
        $0[kCGWindowOwnerName as String] as? String == args[2]
            && $0[kCGWindowLayer as String] as? Int == Int(CGWindowLevelForKey(.popUpMenuWindow))
    }
    if let bounds = menu?[kCGWindowBounds as String] as? NSDictionary,
       let rect = CGRect(dictionaryRepresentation: bounds) {
        printRect(rect)
    } else {
        print("closed")
    }

case "menurow":
    let menu = children(of: statusItem(args[2])).first { attribute($0, kAXRoleAttribute) as? String == kAXMenuRole }
    guard let menu,
          let row = children(of: menu).first(where: { attribute($0, kAXTitleAttribute) as? String == args[3] })
    else { fail("no open menu row \(args[3])") }
    let rect = frame(of: row)
    let selected = (attribute(row, kAXSelectedAttribute) as? Bool ?? false) ? "selected" : "-"
    let check = children(of: row).first { attribute($0, kAXRoleAttribute) as? String == kAXCheckBoxRole }
    let value = check.map { (attribute($0, kAXValueAttribute) as? Bool ?? false) ? "on" : "off" } ?? "-"
    print(Int(rect.minX), Int(rect.minY), Int(rect.width), Int(rect.height), selected, value)

case "menuitems":
    let menu = children(of: statusItem(args[2])).first { attribute($0, kAXRoleAttribute) as? String == kAXMenuRole }
    guard let menu else { fail("no open menu") }
    for row in children(of: menu) {
        guard let title = attribute(row, kAXTitleAttribute) as? String, !title.isEmpty else { continue }
        let selected = attribute(row, kAXSelectedAttribute) as? Bool ?? false
        print((selected ? "*" : " ") + title.replacingOccurrences(of: "\n", with: " / "))
    }

case "pixel":
    guard let image = NSImage(contentsOfFile: args[2]),
          let bitmap = image.representations.first as? NSBitmapImageRep
    else { fail("cannot read \(args[2])") }
    let x = min(bitmap.pixelsWide - 1, Int(Double(bitmap.pixelsWide) * number(3)))
    let y = min(bitmap.pixelsHigh - 1, Int(Double(bitmap.pixelsHigh) * number(4)))
    guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { fail("no pixel") }
    print(Int(color.redComponent * 255), Int(color.greenComponent * 255), Int(color.blueComponent * 255))

default:
    fail("unknown command \(args[1])")
}

// Posting is asynchronous: an event still queued when the process exits is
// lost. A lost Cmd release left the switcher open in the E2E runs (about one
// release in five), and lost presses showed up too, so give the window server
// a moment before exiting.
usleep(50_000)
