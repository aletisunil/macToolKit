import SwiftUI

struct WindowBehaviorPane: View {
    @EnvironmentObject private var appState: AppState
    @ObservedObject private var quitOnClose = AppState.shared.quitOnClose
    @ObservedObject private var maximize = AppState.shared.maximizeWindows

    var body: some View {
        HeroCard(tab: .windowBehavior) {
            EmptyView()
        }

        FeatureCard(icon: "power", tint: .red,
                    title: "Quit on Close",
                    caption: "Closing an app's last window quits the app. Minimized windows and windows on other Spaces keep it running.") {
            StatusChip(isOn: appState.quitOnCloseEnabled) {
                appState.quitOnCloseEnabled.toggle()
            }
        } content: {
            TapStatusWarning(featureName: "Quit on Close",
                             isEnabled: appState.quitOnCloseEnabled,
                             tapActive: quitOnClose.isActive)
            RowDivider()
            AppListRows(title: "Keep these apps running",
                        caption: "They stay open with no windows, like on a regular Mac. Finder always does.",
                        pickerMessage: "Choose apps that should keep running after their last window closes.",
                        store: quitOnClose.exceptions)
        }

        FeatureCard(icon: "arrow.up.left.and.arrow.down.right", tint: .green,
                    title: "Maximize Windows",
                    caption: "The green button fills the screen instead of going full screen. Click it again to restore the window, or hold ⌥ to go full screen.") {
            StatusChip(isOn: appState.maximizeWindowsEnabled) {
                appState.maximizeWindowsEnabled.toggle()
            }
        } content: {
            TapStatusWarning(featureName: "Maximize Windows",
                             isEnabled: appState.maximizeWindowsEnabled,
                             tapActive: maximize.tapActive)
        }
    }
}
