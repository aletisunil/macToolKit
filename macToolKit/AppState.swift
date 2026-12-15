import SwiftUI
import Combine

enum SettingsTab: String, Hashable, CaseIterable, Identifiable {
    case windowSwitcher, windowBehavior, mouse, rewritely, finder, display, audioPriority
    case general, about

    var id: String { rawValue }

    /// Sidebar layout: feature panes grouped by what they act on, then the
    /// app's own panes.
    static let sections: [(title: String, tabs: [SettingsTab])] = [
        ("Windows", [.windowSwitcher, .windowBehavior]),
        ("Mouse & Keyboard", [.mouse, .rewritely]),
        ("Finder", [.finder]),
        ("System", [.display, .audioPriority]),
        ("App", [.general, .about]),
    ]

    var title: String {
        switch self {
        case .general: "General"
        case .display: "Color Temperature"
        case .rewritely: "Rewritely"
        case .mouse: "Mouse & Trackpad"
        case .windowSwitcher: "Window Switcher"
        case .windowBehavior: "Window Behavior"
        case .finder: "Finder"
        case .audioPriority: "Audio Priority"
        case .about: "About"
        }
    }

    var icon: String {
        switch self {
        case .general: "gearshape"
        case .display: "sun.max.fill"
        case .rewritely: "wand.and.stars"
        case .mouse: "computermouse.fill"
        case .windowSwitcher: "rectangle.stack"
        case .windowBehavior: "macwindow"
        case .finder: "folder.fill"
        case .audioPriority: "headphones"
        case .about: "info.circle"
        }
    }

    /// Used by the onboarding feature list.
    var tint: Color {
        switch self {
        case .general: .gray
        case .display: .orange
        case .rewritely: .purple
        case .mouse: .teal
        case .windowSwitcher: .indigo
        case .windowBehavior: .green
        case .finder: .blue
        case .audioPriority: Color(nsColor: .darkGray)
        case .about: .gray
        }
    }

    var subtitle: String {
        switch self {
        case .general: "Appearance, dock icon and permissions."
        case .display: "Warms the display in the evening so it's easier on the eyes. Manual slider or fully automatic."
        case .rewritely: "Type a trigger word at the end of any text field and the text is rewritten in place."
        case .mouse: "Smooth wheel scrolling, scroll direction per device, and side buttons that go back and forward."
        case .windowSwitcher: "Switch between windows with a keyboard shortcut. Previews, minimized windows and all."
        case .windowBehavior: "How windows close, fill the screen and take focus."
        case .finder: "Look inside folders and archives, and move files with cut and paste."
        case .audioPriority: "Rank your speakers and microphones. The best one that's plugged in becomes the default."
        case .about: "Version and credits."
        }
    }
}

enum AppearanceMode: String, CaseIterable, Identifiable {
    case system, light, dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }
}

@MainActor
final class AppState: ObservableObject {
    static let shared = AppState()

    let colorTemperature = ColorTemperatureController()
    let scrollTap = ScrollTap()
    let rewritely = RewritelyController()
    let windowSwitcher = WindowSwitcherController()
    let audioPriority = AudioPriorityController()
    let quitOnClose = QuitOnCloseController()
    let maximizeWindows = MaximizeController()
    let sideButtons = SideButtonsController()
    let finderCutPaste = FinderCutPasteController()

    @Published var settingsTab: SettingsTab = .general

    /// Published rather than read straight from `UserDefaults`, because the
    /// menu bar offers "Finish Setup…" while this is false and has to drop it
    /// the moment the welcome flow completes.
    @Published var hasCompletedOnboarding: Bool {
        didSet { defaults[.hasCompletedOnboarding] = hasCompletedOnboarding }
    }

    // MARK: Persisted feature toggles

    @Published var showInDock: Bool {
        didSet {
            defaults[.showInDock] = showInDock
            DockIconManager.apply(showInDock: showInDock)
        }
    }

    @Published var colorTemperatureEnabled: Bool {
        didSet {
            defaults[.colorTemperatureEnabled] = colorTemperatureEnabled
            if colorTemperatureEnabled { colorTemperature.start() } else { colorTemperature.stop() }
        }
    }

    @Published var scrollReverserEnabled: Bool {
        didSet {
            defaults[.scrollReverserEnabled] = scrollReverserEnabled
            scrollTap.reverserEnabled = scrollReverserEnabled
        }
    }

    @Published var smoothScrollingEnabled: Bool {
        didSet {
            defaults[.smoothScrollingEnabled] = smoothScrollingEnabled
            scrollTap.smoothingEnabled = smoothScrollingEnabled
        }
    }

    @Published var rewritelyEnabled: Bool {
        didSet {
            defaults[.rewritelyEnabled] = rewritelyEnabled
            if rewritelyEnabled { rewritely.start() } else { rewritely.stop() }
        }
    }

    @Published var windowSwitcherEnabled: Bool {
        didSet {
            defaults[.windowSwitcherEnabled] = windowSwitcherEnabled
            if windowSwitcherEnabled { windowSwitcher.start() } else { windowSwitcher.stop() }
        }
    }

    @Published var audioPriorityEnabled: Bool {
        didSet {
            defaults[.audioPriorityEnabled] = audioPriorityEnabled
            if audioPriorityEnabled { audioPriority.start() } else { audioPriority.stop() }
        }
    }

    @Published var quitOnCloseEnabled: Bool {
        didSet {
            defaults[.quitOnCloseEnabled] = quitOnCloseEnabled
            if quitOnCloseEnabled { quitOnClose.start() } else { quitOnClose.stop() }
        }
    }

    @Published var maximizeWindowsEnabled: Bool {
        didSet {
            defaults[.maximizeWindowsEnabled] = maximizeWindowsEnabled
            if maximizeWindowsEnabled { maximizeWindows.start() } else { maximizeWindows.stop() }
        }
    }

    @Published var sideButtonsEnabled: Bool {
        didSet {
            defaults[.sideButtonsEnabled] = sideButtonsEnabled
            if sideButtonsEnabled { sideButtons.start() } else { sideButtons.stop() }
        }
    }

    @Published var finderCutPasteEnabled: Bool {
        didSet {
            defaults[.finderCutPasteEnabled] = finderCutPasteEnabled
            if finderCutPasteEnabled { finderCutPaste.start() } else { finderCutPaste.stop() }
        }
    }

    @Published var appearanceMode: AppearanceMode {
        didSet {
            defaults[.appearanceMode] = appearanceMode
            applyAppearance()
        }
    }

    func applyAppearance() {
        switch appearanceMode {
        case .system: NSApp.appearance = nil
        case .light: NSApp.appearance = NSAppearance(named: .aqua)
        case .dark: NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }

    private let defaults = UserDefaults.standard

    private init() {
        hasCompletedOnboarding = defaults[.hasCompletedOnboarding]
        showInDock = defaults[.showInDock]
        colorTemperatureEnabled = defaults[.colorTemperatureEnabled]
        scrollReverserEnabled = defaults[.scrollReverserEnabled]
        smoothScrollingEnabled = defaults[.smoothScrollingEnabled]
        rewritelyEnabled = defaults[.rewritelyEnabled]
        windowSwitcherEnabled = defaults[.windowSwitcherEnabled]
        audioPriorityEnabled = defaults[.audioPriorityEnabled]
        quitOnCloseEnabled = defaults[.quitOnCloseEnabled]
        maximizeWindowsEnabled = defaults[.maximizeWindowsEnabled]
        sideButtonsEnabled = defaults[.sideButtonsEnabled]
        finderCutPasteEnabled = defaults[.finderCutPasteEnabled]
        appearanceMode = defaults[.appearanceMode]
    }

    /// Dock icon and appearance, applied at every launch regardless of
    /// whether onboarding has run yet.
    func applyLaunchAppearance() {
        DockIconManager.apply(showInDock: showInDock)
        applyAppearance()
    }

    /// Start whatever was enabled in the previous session. Called at launch
    /// once onboarding is complete, or right after onboarding finishes, so
    /// no feature can fire a permission prompt before the user has seen the
    /// welcome flow.
    func startEnabledFeatures() {
        if colorTemperatureEnabled { colorTemperature.start() }
        scrollTap.reverserEnabled = scrollReverserEnabled
        scrollTap.smoothingEnabled = smoothScrollingEnabled
        if rewritelyEnabled { rewritely.start() }
        if windowSwitcherEnabled { windowSwitcher.start() }
        if audioPriorityEnabled { audioPriority.start() }
        if quitOnCloseEnabled { quitOnClose.start() }
        if maximizeWindowsEnabled { maximizeWindows.start() }
        if sideButtonsEnabled { sideButtons.start() }
        if finderCutPasteEnabled { finderCutPaste.start() }
    }

    /// Tear down anything that mutates global system state. Called at quit.
    func shutdown() {
        colorTemperature.stop()
        scrollTap.reverserEnabled = false
        scrollTap.smoothingEnabled = false
        rewritely.stop()
        windowSwitcher.stop()
        audioPriority.stop()
        quitOnClose.stop()
        maximizeWindows.stop()
        sideButtons.stop()
        finderCutPaste.stop()
    }
}
