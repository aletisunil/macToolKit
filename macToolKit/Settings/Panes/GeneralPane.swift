import ServiceManagement
import SwiftUI

struct GeneralPane: View {
    @EnvironmentObject private var appState: AppState
    @ObservedObject private var updater = UpdaterManager.shared
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @ObservedObject private var permissions = PermissionMonitor.shared

    var body: some View {
        HeroCard(tab: .general) {
            EmptyView()
        }

        Card {
            CardRow(title: "Appearance", caption: nil) {
                Picker("", selection: $appState.appearanceMode) {
                    ForEach(AppearanceMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 220, alignment: .trailing)
            }
            RowDivider()
            CardRow(title: "Show in Dock",
                    caption: "The menu bar icon stays either way.") {
                Toggle("", isOn: $appState.showInDock)
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                    .labelsHidden()
            }
            RowDivider()
            CardRow(title: "Launch at login", caption: nil) {
                Toggle("", isOn: $launchAtLogin)
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                    .labelsHidden()
                    .onChange(of: launchAtLogin) { _, enable in
                        do {
                            if enable {
                                try SMAppService.mainApp.register()
                            } else {
                                try SMAppService.mainApp.unregister()
                            }
                        } catch {
                            launchAtLogin = SMAppService.mainApp.status == .enabled
                        }
                    }
            }
            RowDivider()
            CardRow(title: "Setup",
                    caption: "Go through the tools again. What is on stays on.") {
                Button("Open Setup…") {
                    OnboardingWindowController.shared.show()
                }
            }
        }

        SectionHeader(title: "Updates")

        Card {
            CardRow(title: "Automatically check for updates",
                    caption: "Checks in the background about once a day.") {
                Toggle("", isOn: $updater.automaticallyChecksForUpdates)
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                    .labelsHidden()
            }
            RowDivider()
            CardRow(title: "Check for updates",
                    caption: "Version \(Bundle.main.shortVersion) installed.") {
                Button("Check Now…") {
                    updater.checkForUpdates()
                }
                .disabled(!updater.canCheckForUpdates)
            }
        }

        SectionHeader(title: "Permissions")

        Card {
            CardRow(title: "Accessibility",
                    caption: permissions.accessibilityLimited ? Permissions.limitedAccessHelp
                        : "Used by every window, mouse and keyboard tool, and by Cut & Paste. Color Temperature, Peek and Audio Priority work without it.") {
                if permissions.accessibility, !permissions.accessibilityLimited {
                    StatusChip(isOn: true, label: ("Granted", "Not granted"))
                } else {
                    Button("Grant…") {
                        Permissions.requestAccessibility()
                        Permissions.openAccessibilitySettings()
                    }
                }
            }
        }
        .watchesPermissions()
    }
}
