// Reads and drives a window of another app through its accessibility tree,
// without moving the pointer or typing. The process running this needs
// Accessibility access - `hid trust` checks.
//
//   axui texts <app>             every text in the window, one per line
//   axui press <app> <button>    presses a button (or picks a segment)
//   axui enabled <app> <button>  "yes" or "no"
//   axui switch <app> <switch>   on|off
//   axui toggle <app> <switch>   presses it
//   axui slide <app> <0...1>     moves the window's slider to a fraction
//   axui value <app>             text of the window's text area
//   axui frame <app>             the window: x y w h
//   axui windows <app>           number of windows
//   axui windowid <app>          window number, for screencapture -l
//   axui close <app>             presses the red button
//   axui astray <app>            what leaves the text column of the setup, or
//                                runs into the buttons below it
//   axui covers <app>            its windows on screen of 200 pt or more, on
//                                any level: what could be in the way
//   axui coverid <app>           window number of the first of those
//   axui warmth                  how far the display's gamma table turns blue
//                                down: 1.00 is neutral, less is warmer
//   axui sound                   the output device in use
//
// <app> is the name of the app's executable, and "<executable>/<title>" means
// one window of it. Exits 1 when the thing asked for is not there.
import AppKit
import ApplicationServices
import CoreAudio

func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
    var value: CFTypeRef?
    return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
}

func elements(_ element: AXUIElement, _ name: String) -> [AXUIElement] {
    attribute(element, name) as? [AXUIElement] ?? []
}

func text(_ element: AXUIElement, _ name: String) -> String { attribute(element, name) as? String ?? "" }
func role(_ element: AXUIElement) -> String { text(element, kAXRoleAttribute) }

func descendants(_ element: AXUIElement) -> [AXUIElement] {
    elements(element, kAXChildrenAttribute).flatMap { [$0] + descendants($0) }
}

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

@_silgen_name("_AXUIElementGetWindow")
func _AXUIElementGetWindow(_ element: AXUIElement, _ windowID: UnsafeMutablePointer<CGWindowID>) -> AXError

let args = CommandLine.arguments
if args.count == 2, args[1] == "warmth" {
    var red = [CGGammaValue](repeating: 0, count: 256), green = red, blue = red
    var count: UInt32 = 0
    CGGetDisplayTransferByTable(CGMainDisplayID(), 256, &red, &green, &blue, &count)
    guard count > 0 else { fail("no gamma table") }
    print(String(format: "%.2f", blue[Int(count) - 1] / red[Int(count) - 1]))
    exit(0)
}
if args.count == 2, args[1] == "sound" {
    var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                             mScope: kAudioObjectPropertyScopeGlobal,
                                             mElement: kAudioObjectPropertyElementMain)
    var device = AudioObjectID(0), size = UInt32(MemoryLayout<AudioObjectID>.size)
    AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device)
    print(device)
    exit(0)
}
guard args.count > 2 else { fail("usage: see axui.swift") }
let target = args[2].split(separator: "/", maxSplits: 1).map(String.init)
let name = target[0]
var label: String {
    guard args.count > 3 else { fail("\(args[1]) needs a name") }
    return args[3]
}

guard let running = NSWorkspace.shared.runningApplications.first(where: {
    $0.executableURL?.lastPathComponent == name
}) else { fail("\(name) is not running") }
let app = AXUIElementCreateApplication(running.processIdentifier)
AXUIElementSetMessagingTimeout(app, 5)

let windows = elements(app, kAXWindowsAttribute).filter {
    text($0, kAXSubroleAttribute) == kAXStandardWindowSubrole
        && (target.count == 1 || text($0, kAXTitleAttribute) == target[1])
}
var window: AXUIElement {
    guard let first = windows.first else { fail("\(name) has no window") }
    return first
}

func labels(_ element: AXUIElement) -> [String] {
    var all = [text(element, kAXTitleAttribute), text(element, kAXDescriptionAttribute)]
    if let title = attribute(element, kAXTitleUIElementAttribute), CFGetTypeID(title) == AXUIElementGetTypeID() {
        all.append(text(title as! AXUIElement, kAXValueAttribute)) // swiftlint:disable:this force_cast
    }
    return all.filter { !$0.isEmpty }
}

func find(_ roles: [String], _ label: String) -> AXUIElement {
    let candidates = descendants(window).filter { roles.contains(role($0)) }
    guard let found = candidates.first(where: { labels($0).contains(label) }) else {
        fail("no \"\(label)\" among: \(candidates.flatMap(labels).joined(separator: " | "))")
    }
    return found
}

func frame(_ element: AXUIElement) -> CGRect {
    var origin = CGPoint.zero, size = CGSize.zero
    for (name, type) in [(kAXPositionAttribute, AXValueType.cgPoint), (kAXSizeAttribute, .cgSize)] {
        guard let value = attribute(element, name), CFGetTypeID(value) == AXValueGetTypeID()
        else { fail("no \(name)") }
        let box = value as! AXValue // swiftlint:disable:this force_cast
        if type == .cgPoint { AXValueGetValue(box, type, &origin) } else { AXValueGetValue(box, type, &size) }
    }
    return CGRect(origin: origin, size: size)
}

let buttons = [kAXButtonRole, kAXRadioButtonRole]
// A SwiftUI switch is a check box with the switch subrole.
let switches = [kAXCheckBoxRole, "AXSwitch"]

switch args[1] {
case "texts":
    descendants(window).filter { [kAXStaticTextRole, "AXHeading"].contains(role($0)) }
        .map { [text($0, kAXValueAttribute), text($0, kAXDescriptionAttribute),
                text($0, kAXTitleAttribute)].first { !$0.isEmpty } ?? "" }
        .filter { !$0.isEmpty }.forEach { print($0) }
case "press":
    let button = find(buttons, label)
    guard attribute(button, kAXEnabledAttribute) as? Bool == true else { fail("\(label) is disabled") }
    AXUIElementPerformAction(button, kAXPressAction as CFString)
case "enabled":
    print(attribute(find(buttons, label), kAXEnabledAttribute) as? Bool == true ? "yes" : "no")
case "switch":
    print((attribute(find(switches, label), kAXValueAttribute) as? NSNumber)?.boolValue == true ? "on" : "off")
case "toggle":
    AXUIElementPerformAction(find(switches, label), kAXPressAction as CFString)
case "slide":
    guard let slider = descendants(window).first(where: { role($0) == kAXSliderRole }),
          let low = (attribute(slider, kAXMinValueAttribute) as? NSNumber)?.doubleValue,
          let high = (attribute(slider, kAXMaxValueAttribute) as? NSNumber)?.doubleValue,
          let part = Double(label) else { fail("no slider") }
    AXUIElementSetAttributeValue(slider, kAXValueAttribute as CFString, NSNumber(value: low + (high - low) * part))
case "value":
    guard let area = descendants(window).first(where: { role($0) == kAXTextAreaRole }) else { fail("no text area") }
    print(text(area, kAXValueAttribute))
case "frame":
    let frame = frame(window)
    print(Int(frame.minX), Int(frame.minY), Int(frame.width), Int(frame.height))
case "astray":
    // The column is 430 pt wide with 44 pt margins; its buttons start 72 pt
    // above the lower edge.
    let origin = frame(window).origin
    let parts = descendants(window).filter {
        ([kAXStaticTextRole, "AXHeading"] + buttons + switches).contains(role($0))
            && text($0, kAXSubroleAttribute).hasSuffix("Button") == false
    }
    for part in parts {
        let place = frame(part).offsetBy(dx: -origin.x, dy: -origin.y)
        guard place.midX < 430, place.height > 0 else { continue }
        let isFooter = place.minY >= 566
        if place.minX < (isFooter ? 30 : 43) || place.maxX > 388 || (!isFooter && place.maxY > 556) {
            print((labels(part).first ?? text(part, kAXValueAttribute)).prefix(40), place)
        }
    }
case "windows":
    print(windows.count)
case "windowid":
    var id: CGWindowID = 0
    guard _AXUIElementGetWindow(window, &id) == .success else { fail("no window number") }
    print(id)
case "covers", "coverid":
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    let covers = list.filter {
        let bounds = $0[kCGWindowBounds as String] as? [String: CGFloat] ?? [:]
        return $0[kCGWindowOwnerPID as String] as? pid_t == running.processIdentifier
            && bounds["Width", default: 0] >= 200 && bounds["Height", default: 0] >= 200
    }
    if args[1] == "covers" {
        print(covers.count)
    } else {
        guard let id = covers.first?[kCGWindowNumber as String] as? Int else { fail("no window on screen") }
        print(id)
    }
case "close":
    guard let button = attribute(window, kAXCloseButtonAttribute) else { fail("no close button") }
    AXUIElementPerformAction(button as! AXUIElement, kAXPressAction as CFString) // swiftlint:disable:this force_cast
default:
    fail("unknown command \(args[1])")
}
