import SwiftUI

/// The tools as the setup presents them, in the order and groups of the menu
/// and the Settings sidebar.
enum OnboardingTool: String, CaseIterable, Identifiable {
    case windowSwitcher, quitOnClose, maximizeWindows
    case smoothScrolling, scrollReverser, sideButtons, rewritely
    case cutPaste, peek
    case colorTemperature, audioPriority

    var id: String { rawValue }

    var title: String {
        switch self {
        case .windowSwitcher: "Window Switcher"
        case .quitOnClose: "Quit on Close"
        case .maximizeWindows: "Maximize Windows"
        case .smoothScrolling: "Smooth Scrolling"
        case .scrollReverser: "Scroll Reverser"
        case .sideButtons: "Side Buttons"
        case .rewritely: "Rewritely"
        case .cutPaste: "Cut & Paste"
        case .peek: "Peek"
        case .colorTemperature: "Color Temperature"
        case .audioPriority: "Audio Priority"
        }
    }

    /// The switch that turns the tool on. Peek has none: macOS manages Quick
    /// Look extensions.
    @MainActor var isOn: ReferenceWritableKeyPath<AppState, Bool>? {
        switch self {
        case .windowSwitcher: \.windowSwitcherEnabled
        case .quitOnClose: \.quitOnCloseEnabled
        case .maximizeWindows: \.maximizeWindowsEnabled
        case .smoothScrolling: \.smoothScrollingEnabled
        case .scrollReverser: \.scrollReverserEnabled
        case .sideButtons: \.sideButtonsEnabled
        case .rewritely: \.rewritelyEnabled
        case .cutPaste: \.finderCutPasteEnabled
        case .peek: nil
        case .colorTemperature: \.colorTemperatureEnabled
        case .audioPriority: \.audioPriorityEnabled
        }
    }

    var needsAccessibility: Bool {
        switch self {
        case .peek, .colorTemperature, .audioPriority: false
        default: true
        }
    }

    /// The color of the tool's page in Settings, on its switch and on the
    /// tile that stands for it on the stage.
    var tint: Color {
        switch self {
        case .windowSwitcher: OnboardingPalette.indigo
        case .quitOnClose, .maximizeWindows: OnboardingPalette.green
        case .smoothScrolling, .scrollReverser, .sideButtons: OnboardingPalette.teal
        case .rewritely: OnboardingPalette.purple
        case .cutPaste, .peek: OnboardingPalette.blue
        case .colorTemperature: OnboardingPalette.orange
        case .audioPriority: OnboardingPalette.steel
        }
    }
}

/// The pages. The names are stored, so that a setup that was quit continues
/// where it was.
enum OnboardingStep: String, CaseIterable {
    case welcome, windows, mouse, finder, system, access, trySwitcher, tryRewritely, done

    /// The tools a page offers.
    var tools: [OnboardingTool] {
        switch self {
        case .windows: [.windowSwitcher, .quitOnClose, .maximizeWindows]
        case .mouse: [.smoothScrolling, .scrollReverser, .sideButtons, .rewritely]
        case .finder: [.cutPaste, .peek]
        case .system: [.colorTemperature, .audioPriority]
        case .welcome, .access, .trySwitcher, .tryRewritely, .done: []
        }
    }
}
