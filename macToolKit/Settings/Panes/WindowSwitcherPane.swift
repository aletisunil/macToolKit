import SwiftUI

struct WindowSwitcherPane: View {
    @EnvironmentObject private var appState: AppState
    @ObservedObject private var switcher = AppState.shared.windowSwitcher
    @ObservedObject private var shortcuts = AppState.shared.windowSwitcher.shortcuts
    @ObservedObject private var exclusions = AppState.shared.windowSwitcher.exclusions
    @ObservedObject private var permissions = PermissionMonitor.shared

    var body: some View {
        HeroCard(tab: .windowSwitcher) {
            StatusColumn(title: "Status", isOn: appState.windowSwitcherEnabled) {
                appState.windowSwitcherEnabled.toggle()
            }
        }

        TapStatusCard(featureName: "The window switcher",
                      isEnabled: appState.windowSwitcherEnabled,
                      tapActive: switcher.tapActive)

        SectionHeader(title: "Shortcuts",
                      actionTitle: shortcuts.slots.count < ShortcutStore.maxSlots
                          ? "Add shortcut" : nil) {
            shortcuts.slots.append(ShortcutSlot())
        }

        Text("Hold the modifier and press the key to open; keep pressing to cycle, ⇧ cycles backwards, Esc cancels, release the modifier to switch. Set ⌘ + ⇥ to replace the system Cmd-Tab switcher.")
            .font(.footnote)
            .foregroundStyle(.secondary)

        let conflicts = shortcuts.conflictingSlotIDs
        ForEach($shortcuts.slots) { $slot in
            ShortcutSlotCard(
                slot: $slot,
                index: shortcuts.slots.firstIndex(where: { $0.id == slot.id }) ?? 0,
                removable: shortcuts.slots.count > 1,
                conflicted: conflicts.contains(slot.id)
            ) {
                shortcuts.slots.removeAll { $0.id == slot.id }
            }
        }

        SectionHeader(title: "Windows")

        Card {
            includeToggle("Minimized windows",
                          caption: "Shown with a badge at the end of the list.",
                          isOn: $switcher.includeMinimized)
            RowDivider()
            includeToggle("Windows of hidden apps",
                          caption: "Apps hidden with ⌘H stay switchable.",
                          isOn: $switcher.includeHidden)
            RowDivider()
            includeToggle("Windows on other Spaces",
                          caption: PrivateCGS.available
                              ? "Badged with their Space number."
                              : "Unavailable on this macOS version.",
                          isOn: $switcher.includeOtherSpaces)
            RowDivider()
            includeToggle("Fullscreen windows",
                          caption: nil,
                          isOn: $switcher.includeFullscreen)
        }

        SectionHeader(title: "Behavior")

        Card {
            CardRow(title: "Show after",
                    caption: "Quick chords still switch during the delay; only the panel waits.") {
                Picker("", selection: $switcher.showDelay) {
                    Text("Instantly").tag(0.0)
                    Text("0.1 s").tag(0.1)
                    Text("0.2 s").tag(0.2)
                    Text("0.5 s").tag(0.5)
                }
                .labelsHidden()
                .frame(width: 110, alignment: .trailing)
            }
            RowDivider()
            CardRow(title: "Appears on", caption: nil) {
                Picker("", selection: $switcher.screenChoice) {
                    ForEach(SwitcherScreenChoice.allCases) { choice in
                        Text(choice.label).tag(choice)
                    }
                }
                .labelsHidden()
                .frame(width: 160, alignment: .trailing)
            }
        }

        SectionHeader(title: "Appearance")

        Card {
            CardRow(title: "Size", caption: nil) {
                Picker("", selection: $switcher.thumbnailSize) {
                    ForEach(ThumbnailSize.allCases) { size in
                        Text(size.label).tag(size)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 200, alignment: .trailing)
            }
            RowDivider()
            CardRow(title: "Alignment", caption: nil) {
                Picker("", selection: $switcher.alignment) {
                    ForEach(SwitcherAlignment.allCases) { value in
                        Text(value.label).tag(value)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 160, alignment: .trailing)
            }
            RowDivider()
            CardRow(title: "Theme", caption: nil) {
                Picker("", selection: $switcher.theme) {
                    ForEach(SwitcherTheme.allCases) { value in
                        Text(value.label).tag(value)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 200, alignment: .trailing)
            }
            RowDivider()
            CardRow(title: "Fade in", caption: nil) {
                Toggle("", isOn: $switcher.fadeIn)
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                    .labelsHidden()
            }
            RowDivider()
            CardRow(title: "VoiceOver focus",
                    caption: "The switcher takes keyboard focus while open so VoiceOver can read the tiles.") {
                Toggle("", isOn: $switcher.assistiveFocus)
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                    .labelsHidden()
            }
        }

        SectionHeader(title: "Excluded apps", actionTitle: "Add app…") {
            addExcludedApps()
        }

        if exclusions.entries.isEmpty {
            Card {
                Text("Hide an app's windows from the switcher, or let it keep the real shortcut (useful for VMs and remote desktops).")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        } else {
            Card {
                ForEach(exclusions.entries) { entry in
                    ExclusionRow(entry: entry, store: exclusions)
                    if entry.id != exclusions.entries.last?.id {
                        RowDivider()
                    }
                }
            }
        }

        SectionHeader(title: "Window previews")

        Card {
            CardRow(title: "Screen Recording",
                    caption: "Needed for window previews. Without it the switcher shows app icons instead.") {
                if permissions.screenRecording {
                    StatusChip(isOn: true, label: ("Granted", "Not granted"))
                } else {
                    Button("Grant…") {
                        Permissions.requestScreenRecording()
                        Permissions.openScreenRecordingSettings()
                    }
                }
            }
        }
        .watchesPermissions()
    }

    private func includeToggle(_ title: String, caption: String?,
                               isOn: Binding<Bool>) -> some View {
        CardRow(title: title, caption: caption) {
            Toggle("", isOn: isOn)
                .toggleStyle(.switch)
                .controlSize(.mini)
                .labelsHidden()
        }
    }

    private func addExcludedApps() {
        for app in AppListStore.chooseApps(message: "Choose apps to exclude from the window switcher.") {
            exclusions.add(bundleID: app.bundleID, name: app.name)
        }
    }
}

/// Editor for one of the nine shortcut slots: trigger chord, style, filters.
private struct ShortcutSlotCard: View {
    @Binding var slot: ShortcutSlot
    let index: Int
    let removable: Bool
    /// An earlier slot already uses this chord, so this one never fires.
    var conflicted = false
    let onRemove: () -> Void

    var body: some View {
        Card {
            HStack {
                Text("Shortcut \(index + 1)")
                    .font(.callout.weight(.medium))
                Spacer()
                ValueBadge(text: slot.chordDescription)
                if removable {
                    Button {
                        onRemove()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                    .help("Remove shortcut")
                }
            }
            if conflicted {
                WarningRow(
                    text: "Another shortcut already uses \(slot.chordDescription). This one won't fire until you change it.",
                    icon: "exclamationmark.triangle.fill")
            }
            RowDivider()
            CardRow(title: "Hold", caption: nil) {
                Picker("", selection: $slot.holdModifier) {
                    ForEach(HoldModifier.allCases) { modifier in
                        Text(modifier.symbol).tag(modifier)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 160, alignment: .trailing)
            }
            CardRow(title: "Then press", caption: nil) {
                Picker("", selection: $slot.key) {
                    ForEach(TriggerKey.allCases) { key in
                        Text(key.symbol).tag(key)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 110, alignment: .trailing)
            }
            CardRow(title: "Style", caption: nil) {
                Picker("", selection: $slot.style) {
                    ForEach(SwitcherStyle.allCases) { style in
                        Text(style.label).tag(style)
                    }
                }
                .labelsHidden()
                .frame(width: 130, alignment: .trailing)
            }
            RowDivider()
            CardRow(title: "Only windows on the active Space", caption: nil) {
                miniToggle($slot.activeSpaceOnly)
            }
            CardRow(title: "Only windows on the switcher's screen", caption: nil) {
                miniToggle($slot.currentScreenOnly)
            }
            CardRow(title: "Only windows of the frontmost app", caption: nil) {
                miniToggle($slot.sameAppOnly)
            }
        }
    }
}

private struct ExclusionRow: View {
    let entry: SwitcherExclusion
    @ObservedObject var store: SwitcherExclusionStore

    private var binding: Binding<SwitcherExclusion>? {
        guard let index = store.entries.firstIndex(where: { $0.id == entry.id })
        else { return nil }
        return $store.entries[index]
    }

    var body: some View {
        if let binding {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.name)
                        .font(.callout.weight(.medium))
                    Text(entry.bundleID)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
                Spacer(minLength: 12)
                Toggle("Hide windows", isOn: binding.hideWindows)
                    .toggleStyle(.checkbox)
                    .font(.footnote)
                Toggle("Don't intercept", isOn: binding.dontIntercept)
                    .toggleStyle(.checkbox)
                    .font(.footnote)
                Button {
                    store.entries.removeAll { $0.id == entry.id }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .help("Remove from excluded apps")
            }
        }
    }
}
