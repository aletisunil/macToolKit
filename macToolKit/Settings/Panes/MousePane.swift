import SwiftUI

struct MousePane: View {
    @EnvironmentObject private var appState: AppState
    @ObservedObject private var scroll = AppState.shared.scrollTap
    @ObservedObject private var sideButtons = AppState.shared.sideButtons

    var body: some View {
        HeroCard(tab: .mouse) {
            EmptyView()
        }

        FeatureCard(icon: "water.waves", tint: .mint,
                    title: "Smooth Scrolling",
                    caption: "A mouse wheel glides like a trackpad instead of jumping one notch at a time. The trackpad is left alone.") {
            StatusChip(isOn: appState.smoothScrollingEnabled) {
                appState.smoothScrollingEnabled.toggle()
            }
        } content: {
            TapStatusWarning(featureName: "Smooth Scrolling",
                             isEnabled: appState.smoothScrollingEnabled,
                             tapActive: scroll.tapActive)
            RowDivider()
            CardRow(title: "Glide",
                    caption: "How long each notch takes to come to a stop.") {
                Picker("", selection: $scroll.smoothness) {
                    ForEach(ScrollSmoothness.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 220, alignment: .trailing)
            }
            CardRow(title: "Speed",
                    caption: "Distance per notch. At 1× a notch scrolls as far as in Safari or Chrome.") {
                ValueBadge(text: scroll.smoothSpeed.formatted(.number.precision(.fractionLength(0...2))) + "×")
            }
            HStack(spacing: 12) {
                Text("Shorter")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Slider(value: $scroll.smoothSpeed, in: ScrollTap.speedRange, step: 0.25)
                Text("Farther")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            RowDivider()
            AppListRows(title: "Apps that get the raw wheel",
                        caption: "If an app scrolls wrongly with smoothing - a game or a remote desktop, say - add it here.",
                        pickerMessage: "Choose apps that should get the mouse wheel without smoothing.",
                        store: scroll.smoothExceptions)
        }

        FeatureCard(icon: "arrow.up.arrow.down", tint: .teal,
                    title: "Scroll Reverser",
                    caption: "Flip the scroll direction independently for the trackpad and a mouse wheel.") {
            StatusChip(isOn: appState.scrollReverserEnabled) {
                appState.scrollReverserEnabled.toggle()
            }
        } content: {
            TapStatusWarning(featureName: "Scroll Reverser",
                             isEnabled: appState.scrollReverserEnabled,
                             tapActive: scroll.tapActive)
            RowDivider()
            CardRow(title: "Trackpad and Magic Mouse",
                    caption: "Reverse two-finger and Magic Mouse scrolling.") {
                miniToggle($scroll.reverseTrackpad)
            }
            CardRow(title: "Mouse wheel",
                    caption: "Reverse scrolling from a regular mouse wheel.") {
                miniToggle($scroll.reverseMouse)
            }
            RowDivider()
            CardRow(title: "Vertical scrolling", caption: nil) {
                miniToggle($scroll.reverseVertical)
            }
            CardRow(title: "Horizontal scrolling", caption: nil) {
                miniToggle($scroll.reverseHorizontal)
            }
        }

        FeatureCard(icon: "arrow.left.arrow.right", tint: .cyan,
                    title: "Side Buttons",
                    caption: "Mouse buttons 4 and 5 go back and forward - in Finder, Safari, Chrome and anywhere a trackpad swipe does.") {
            StatusChip(isOn: appState.sideButtonsEnabled) {
                appState.sideButtonsEnabled.toggle()
            }
        } content: {
            TapStatusWarning(featureName: "Side Buttons",
                             isEnabled: appState.sideButtonsEnabled,
                             tapActive: sideButtons.tapActive)
            RowDivider()
            AppListRows(title: "Apps with their own back and forward",
                        caption: "If the side buttons don't go back and forward in an app, add it here. The app then gets the buttons directly.",
                        pickerMessage: "Choose apps where the side buttons don't go back and forward.",
                        store: sideButtons.exceptions)
        }
    }
}
