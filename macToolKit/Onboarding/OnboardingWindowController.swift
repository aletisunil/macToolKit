import AppKit
import SwiftUI

/// Owns the setup window. A new user sees it at the first launch; anyone can
/// open it again from Settings.
@MainActor
final class OnboardingWindowController: NSObject, NSWindowDelegate {
    static let shared = OnboardingWindowController()

    private var window: NSWindow?
    private var flow: OnboardingFlow?
    /// Carries the window to the menu bar at the end.
    private var flight: NSWindow?

    func show() {
        if window == nil {
            // The setup has a page that explains the permission, so tools
            // turned on here wait for it without macOS's own alert.
            Permissions.toolsMayPrompt = false
            // What was turned on before the setup was quit.
            AppState.shared.startEnabledFeatures()
            let flow = OnboardingFlow(appState: .shared) { [weak self] in self?.finish(flying: true) }
            self.flow = flow
            window = makeWindow(for: flow)
            // The switcher lists only apps that are in the Dock, and one page
            // asks the user to switch away from this window and back.
            DockIconManager.apply(showInDock: true)
        }
        comeForward()
    }

    func comeForward() {
        guard let window else { return }
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        // macOS turns that down for a menu bar app that is not in front, also
        // right after the user has opened it, and the window would wait behind
        // the others.
        if !NSApp.isActive {
            let id = CGWindowID(window.windowNumber)
            _ = PrivateCGS.setFrontProcess(pid: getpid(), windowID: id)
            // In front is not enough: without this no window has the keyboard.
            _ = PrivateCGS.makeKeyWindow(pid: getpid(), windowID: id)
        }
    }

    private func makeWindow(for flow: OnboardingFlow) -> NSWindow {
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: OnboardingView.size),
                              styleMask: [.titled, .closable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.title = "Set up macToolKit"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.backgroundColor = .appWindowBackground
        window.delegate = self
        // The flight to the menu bar moves this container, whose layer is
        // ours to change.
        let container = NSView(frame: NSRect(origin: .zero, size: OnboardingView.size))
        container.wantsLayer = true
        let content = OnboardingHostingView(rootView: OnboardingView(flow: flow))
        content.frame = container.bounds
        content.autoresizingMask = [.width, .height]
        container.addSubview(content)
        window.contentView = container
        window.center()
        return window
    }

    /// Ends the setup, with what was turned on so far. The red button lands
    /// here too: everything in the setup is optional, and coming back at
    /// every launch would only be in the way. Quitting does not - the setup
    /// then continues on the same page.
    private func finish(flying: Bool) {
        guard let window, let flow else { return }
        self.window = nil
        self.flow = nil
        let leavesAccessUnexplained = flow.leavesAccessUnexplained
        flow.leave()
        UserDefaults.standard.removeObject(forKey: DefaultsKey<OnboardingStep>.onboardingStep.name)
        if !AppState.shared.hasCompletedOnboarding { AppState.shared.hasCompletedOnboarding = true }
        Permissions.toolsMayPrompt = true

        window.delegate = nil
        if flying, !onboardingReducesMotion, let target = StatusMenuController.shared.iconFrame {
            fly(window, to: target)
        } else {
            window.close()
            goOnInMenuBar()
            // Closed before the page about the permission: without it the
            // tools that were turned on do nothing, and Settings says why.
            if leavesAccessUnexplained {
                AppState.shared.settingsTab = .general
                SettingsWindowController.shared.show()
            }
        }
    }

    private func goOnInMenuBar() {
        DockIconManager.apply(showInDock: AppState.shared.showInDock)
        StatusMenuController.shared.flashIcon()
    }

    func windowWillClose(_ notification: Notification) {
        finish(flying: false)
    }

    func windowDidBecomeKey(_ notification: Notification) { flow?.windowChanged(isKey: true) }
    func windowDidResignKey(_ notification: Notification) { flow?.windowChanged(isKey: false) }

    /// Shrinks the window into the menu bar icon, where macToolKit goes on.
    private func fly(_ window: NSWindow, to target: NSRect) {
        guard let screen = window.screen, let container = window.contentView else {
            window.close()
            return goOnInMenuBar()
        }
        let start = window.frame
        // The path leaves the window's frame, so the content moves to a clear
        // one as large as the screen. It takes no clicks.
        let flight = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        flight.isReleasedWhenClosed = false
        flight.isOpaque = false
        flight.backgroundColor = .clear
        flight.hasShadow = false
        flight.ignoresMouseEvents = true
        flight.level = .statusBar
        flight.animationBehavior = .none
        let sky = NSView(frame: NSRect(origin: .zero, size: screen.frame.size))
        sky.wantsLayer = true
        flight.contentView = sky
        window.contentView = nil
        container.autoresizingMask = []
        container.frame = start.offsetBy(dx: -screen.frame.minX, dy: -screen.frame.minY)
        sky.addSubview(container)
        self.flight = flight
        flight.orderFrontRegardless()
        window.close()

        guard let layer = container.layer else { return endFlight() }
        layer.cornerRadius = 16
        layer.masksToBounds = true
        let scale = target.width / start.width
        let end = CGPoint(x: target.midX - screen.frame.minX, y: target.midY - screen.frame.minY)
        let from = CGPoint(x: container.frame.midX, y: container.frame.midY)
        // AppKit anchors a view's layer at its corner; the transform is built
        // around the center instead.
        func transform(_ t: CGFloat) -> CATransform3D {
            let size = 1 + (scale - 1) * t
            // Up first, then across: an arc, not a straight line.
            let x = from.x + (end.x - from.x) * t * t
            let y = from.y + (end.y - from.y) * t
            let anchor = CGPoint(x: layer.anchorPoint.x * start.width, y: layer.anchorPoint.y * start.height)
            let center = CGPoint(x: start.width / 2 - anchor.x, y: start.height / 2 - anchor.y)
            return CATransform3DScale(
                CATransform3DMakeTranslation(x - from.x + center.x * (1 - size),
                                             y - from.y + center.y * (1 - size), 0), size, size, 1)
        }
        let steps = 40
        let move = CAKeyframeAnimation(keyPath: "transform")
        move.values = (0...steps).map { step in
            let t = CGFloat(step) / CGFloat(steps)
            return transform(t * t * (3 - 2 * t))
        }
        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [1, 1, 0]
        fade.keyTimes = [0, 0.8, 1]
        let group = CAAnimationGroup()
        group.animations = [move, fade]
        group.duration = 0.75
        CATransaction.begin()
        CATransaction.setCompletionBlock {
            MainActor.assumeIsolated { OnboardingWindowController.shared.endFlight() }
        }
        layer.opacity = 0
        layer.add(group, forKey: "flight")
        CATransaction.commit()
    }

    private func endFlight() {
        flight?.close()
        flight = nil
        goOnInMenuBar()
    }
}

/// Lets the first click on the window work, also when it comes back from
/// System Settings and is not in front yet.
private final class OnboardingHostingView: NSHostingView<OnboardingView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
