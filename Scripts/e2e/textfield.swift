// A one-window text editor for the Rewritely E2E test. Every change to the
// text is written to the file given with --out, so the test reads exactly
// what the user would see without going through Accessibility.
//
// With --opaque the text view hides its value from Accessibility, like the
// web and Electron fields Rewritely cannot read. Rewritely must then take its
// clipboard path.
//
// rewritely.sh builds it into TextField.app (bundle id
// com.sunilaleti.e2e.textfield).
import AppKit

let arguments = CommandLine.arguments
let outPath: String = {
    guard let index = arguments.firstIndex(of: "--out"), index + 1 < arguments.count
    else { return NSTemporaryDirectory() + "textfield.txt" }
    return arguments[index + 1]
}()
let opaque = arguments.contains("--opaque")

// accessibilityValue is an optional NSAccessibility protocol method, not a
// superclass method, so this replaces it at runtime without `override`.
final class OpaqueTextView: NSTextView {
    @objc func accessibilityValue() -> Any? { nil }
}

final class Delegate: NSObject, NSApplicationDelegate, NSTextViewDelegate {
    var window: NSWindow!
    var textView: NSTextView!

    func applicationDidFinishLaunching(_ notification: Notification) {
        window = NSWindow(contentRect: NSRect(x: 300, y: 300, width: 520, height: 260),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable],
                          backing: .buffered, defer: false)
        window.title = opaque ? "Text Field (opaque)" : "Text Field"
        let frame = window.contentView!.bounds.insetBy(dx: 12, dy: 12)
        textView = opaque ? OpaqueTextView(frame: frame) : NSTextView(frame: frame)
        textView.autoresizingMask = [.width, .height]
        textView.isRichText = false
        textView.font = .systemFont(ofSize: 16)
        // Keep the text as typed: the test compares it character for character.
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.delegate = self
        window.contentView!.addSubview(textView)
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(textView)
        NSApp.activate()
        save()
    }

    func textDidChange(_ notification: Notification) { save() }

    private func save() {
        try? textView.string.write(toFile: outPath, atomically: true, encoding: .utf8)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

let app = NSApplication.shared
let delegate = Delegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
let menu = NSMenu()
let appItem = NSMenuItem()
appItem.submenu = NSMenu()
appItem.submenu!.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate(_:)),
                         keyEquivalent: "q")
menu.addItem(appItem)
// Edit menu: Rewritely's clipboard path sends ⌘C, ⌘V and ⌘⇧↑.
let editItem = NSMenuItem()
editItem.submenu = NSMenu(title: "Edit")
editItem.submenu!.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
editItem.submenu!.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
editItem.submenu!.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)),
                          keyEquivalent: "a")
menu.addItem(editItem)
app.mainMenu = menu
app.run()
