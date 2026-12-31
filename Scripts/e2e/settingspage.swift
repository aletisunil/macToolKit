// Reads the page that System Settings shows. Changes nothing there. The
// process running this needs Accessibility access - `hid trust` checks.
//
//   settingspage title          name of the page
//   settingspage offers <app>   "yes" when the list, or the "+" menu below it,
//                               has the app
import AppKit
import ApplicationServices

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
    var value: CFTypeRef?
    return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
}

func elements(_ element: AXUIElement, _ name: String) -> [AXUIElement] {
    attribute(element, name) as? [AXUIElement] ?? []
}

/// The element and everything inside it.
func all(_ element: AXUIElement) -> [AXUIElement] {
    [element] + elements(element, kAXChildrenAttribute).flatMap(all)
}

func name(_ element: AXUIElement) -> String {
    [kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute]
        .compactMap { attribute(element, $0) as? String }
        .first { !$0.isEmpty } ?? ""
}

let args = CommandLine.arguments
guard args.count > 1 else { fail("usage: see settingspage.swift") }
guard let running = NSRunningApplication
    .runningApplications(withBundleIdentifier: "com.apple.systempreferences").first
else { fail("System Settings is not open") }
let settings = AXUIElementCreateApplication(running.processIdentifier)
guard let window = elements(settings, kAXWindowsAttribute).first else { fail("System Settings has no window") }

switch args[1] {
case "title":
    print(name(window))
case "offers":
    guard args.count > 2 else { fail("offers needs an app") }
    let names = [args[2], args[2] + ".app"]
    func isListed() -> Bool { all(settings).contains { names.contains(name($0)) } }

    if isListed() {
        print("yes")
        break
    }
    guard let add = all(window).first(where: { ["add", "+"].contains(name($0).lowercased()) }) else {
        print("no")
        break
    }
    AXUIElementPerformAction(add, kAXPressAction as CFString)
    Thread.sleep(forTimeInterval: 1)
    print(isListed() ? "yes" : "no")
    // Closes the menu again.
    let menu = all(settings).first { element in
        attribute(element, kAXRoleAttribute) as? String == kAXMenuRole
            && all(element).contains { name($0).hasPrefix("Choose App") }
    }
    if let menu { AXUIElementPerformAction(menu, kAXCancelAction as CFString) }
default:
    fail("unknown command \(args[1])")
}
