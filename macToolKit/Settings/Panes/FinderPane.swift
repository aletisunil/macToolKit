import SwiftUI

struct FinderPane: View {
    @EnvironmentObject private var appState: AppState
    @ObservedObject private var cutPaste = AppState.shared.finderCutPaste
    @StateObject private var preferences = PeekPreferences()

    var body: some View {
        HeroCard(tab: .finder) {
            EmptyView()
        }

        FeatureCard(icon: "text.magnifyingglass", tint: .blue,
                    title: "Peek",
                    caption: "Select a folder or a .zip and press Space to browse what's inside, in Finder's own Quick Look window. Everything else keeps its normal preview.") {
            ManagedChip()
        } content: {
            RowDivider()
            CardRow(
                title: "Quick Look extension",
                caption: "Installed with macToolKit. Needs no permissions."
            ) {
                Button("Extension Settings…") {
                    Permissions.openExtensionsSettings()
                }
            }
            RowDivider()
            CardRow(
                title: "Show hidden files",
                caption: "Include items whose names begin with a dot and files marked hidden."
            ) {
                miniToggle($preferences.showHiddenFiles)
            }
            CardRow(
                title: "Depth level",
                caption: "Automatically show nested folders up to this many levels."
            ) {
                Stepper(value: $preferences.depthLevel, in: 1...10) {
                    Text("\(preferences.depthLevel)")
                        .monospacedDigit()
                        .frame(width: 22)
                }
                .fixedSize()
            }
            CardRow(
                title: "Show path bar",
                caption: "Display the folder's location at the bottom of the preview."
            ) {
                miniToggle($preferences.showPathBar)
            }
            CardRow(title: "Icon size", caption: nil) {
                Picker("", selection: $preferences.iconSize) {
                    ForEach(PeekIconSize.allCases) { size in
                        Text(size.title).tag(size)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 250, alignment: .trailing)
            }
        }

        FeatureCard(icon: "scissors", tint: .indigo,
                    title: "Cut & Paste",
                    caption: "⌘X then ⌘V moves files instead of copying them. Renaming and search keep their normal text cut and paste.") {
            StatusChip(isOn: appState.finderCutPasteEnabled) {
                appState.finderCutPasteEnabled.toggle()
            }
        } content: {
            TapStatusWarning(featureName: "Cut & Paste",
                             isEnabled: appState.finderCutPasteEnabled,
                             tapActive: cutPaste.tapActive)
        }
    }
}
