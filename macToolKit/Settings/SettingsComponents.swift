import SwiftUI

// Building blocks shared by the settings panes.

struct Card<Content: View>: View {
    var padding: CGFloat = 14
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            content
        }
        .padding(padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(nsColor: .appCardBackground))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color(nsColor: .separatorColor).opacity(0.4))
        )
    }
}

/// Hero card: tinted gradient icon tile, title, blurb, trailing status chip.
struct HeroCard<Trailing: View>: View {
    let tab: SettingsTab
    @ViewBuilder var trailing: Trailing

    var body: some View {
        Card {
            HStack(spacing: 12) {
                IconTile(icon: tab.icon, tint: tab.tint, side: 38)
                VStack(alignment: .leading, spacing: 2) {
                    Text(tab.title)
                        .font(.headline)
                    Text(tab.subtitle)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 12)
                trailing
            }
        }
    }
}

/// Bordered status chip, optionally clickable (toggles the feature).
struct StatusChip: View {
    let isOn: Bool
    var label: (on: String, off: String) = ("Enabled", "Disabled")
    var action: (() -> Void)?

    var body: some View {
        Group {
            if let action {
                Button(action: action) { chipBody }
                    .buttonStyle(.plain)
            } else {
                chipBody
            }
        }
    }

    private var chipBody: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(isOn ? Color.green : Color.secondary.opacity(0.6))
                .frame(width: 6, height: 6)
            Text(isOn ? label.on : label.off)
                .font(.footnote.weight(.semibold))
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(.quaternary.opacity(0.5))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color(nsColor: .separatorColor))
        )
    }
}

/// "STATUS" eyebrow + chip stacked, used in hero cards.
struct StatusColumn: View {
    let title: String
    let isOn: Bool
    var label: (on: String, off: String) = ("Enabled", "Disabled")
    var action: (() -> Void)?

    var body: some View {
        VStack(alignment: .trailing, spacing: 5) {
            Text(title.uppercased())
                .font(.caption2.weight(.semibold))
                .kerning(1.1)
                .foregroundStyle(.secondary)
            StatusChip(isOn: isOn, label: label, action: action)
        }
    }
}

/// Neutral status for integrations whose enablement is controlled by macOS.
struct ManagedChip: View {
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "gearshape.2")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
            Text("Managed by macOS")
                .font(.footnote.weight(.semibold))
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(.quaternary.opacity(0.5))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color(nsColor: .separatorColor))
        )
    }
}

/// One feature inside a pane that groups several: icon, name, what it does
/// and its status chip, with the feature's own options below.
struct FeatureCard<Trailing: View, Content: View>: View {
    let icon: String
    let tint: Color
    let title: String
    let caption: String
    @ViewBuilder var trailing: Trailing
    @ViewBuilder var content: Content

    var body: some View {
        Card {
            HStack(spacing: 12) {
                IconTile(icon: icon, tint: tint, side: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.callout.weight(.semibold))
                    Text(caption)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 12)
                trailing
            }
            content
        }
    }
}

/// Section header with an optional trailing link action.
struct SectionHeader: View {
    let title: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.subheadline.weight(.semibold))
            Spacer()
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(.link)
            }
        }
        .padding(.top, 6)
    }
}

/// Title + caption row with a trailing control.
struct CardRow<Trailing: View>: View {
    let title: String
    var caption: String?
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.callout.weight(.medium))
                if let caption {
                    Text(caption)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 12)
            trailing
        }
    }
}

struct RowDivider: View {
    var body: some View {
        Divider().opacity(0.5)
    }
}

struct ValueBadge: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.footnote.monospaced().weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(.quaternary.opacity(0.7))
            )
    }
}

struct WarningRow: View {
    let text: String
    var icon: String = "hourglass"

    var body: some View {
        Label(text, systemImage: icon)
            .font(.footnote)
            .foregroundStyle(.orange)
    }
}

/// Explains why a tap-backed feature is enabled but not running.
///
/// `tapActive == false` has two very different causes and they need
/// different things from the user: Accessibility hasn't been granted yet
/// (go grant it), or it has been granted and macOS still refused the event
/// tap (nothing to grant — it retries on its own). Reporting both as
/// "waiting for permission" sent people to a settings pane where everything
/// already looked correct.
struct TapStatusCard: View {
    let featureName: String
    let isEnabled: Bool
    let tapActive: Bool
    @ObservedObject private var permissions = PermissionMonitor.shared

    var body: some View {
        if isEnabled, !tapActive || permissions.accessibilityLimited {
            Card {
                TapStatusWarning(featureName: featureName, isEnabled: isEnabled,
                                 tapActive: tapActive)
            }
        }
    }
}

/// The same explanation as a bare row, for use inside a `FeatureCard`.
struct TapStatusWarning: View {
    let featureName: String
    let isEnabled: Bool
    let tapActive: Bool
    @ObservedObject private var permissions = PermissionMonitor.shared

    var body: some View {
        if isEnabled, !tapActive || permissions.accessibilityLimited {
            Group {
                if permissions.accessibilityLimited {
                    HStack(spacing: 12) {
                        WarningRow(text: Permissions.limitedAccessHelp, icon: "exclamationmark.triangle.fill")
                        Spacer(minLength: 0)
                        Button("Open System Settings…") { Permissions.openAccessibilitySettings() }
                    }
                } else if permissions.accessibility {
                    WarningRow(
                        text: "\(featureName) has Accessibility access, but macOS didn't let it start. Retrying automatically. If it doesn't recover, quit and reopen macToolKit.",
                        icon: "arrow.triangle.2.circlepath")
                } else {
                    WarningRow(
                        text: "Waiting for Accessibility permission. \(featureName) starts automatically once it's granted.")
                }
            }
            // Watched only while there is a problem to explain.
            .watchesPermissions()
        }
    }
}

/// A user-edited list of apps with an "Add App…" button, for a feature's
/// exceptions.
struct AppListRows: View {
    let title: String
    let caption: String
    let pickerMessage: String
    @ObservedObject var store: AppListStore

    var body: some View {
        CardRow(title: title, caption: caption) {
            Button("Add App…") {
                AppListStore.chooseApps(message: pickerMessage).forEach(store.add)
            }
        }
        ForEach(store.apps) { app in
            HStack(spacing: 10) {
                Image(nsImage: app.icon)
                    .resizable()
                    .frame(width: 20, height: 20)
                Text(app.name)
                    .font(.callout)
                Spacer(minLength: 12)
                Button {
                    store.remove(bundleID: app.bundleID)
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .help("Remove \(app.name)")
            }
            .padding(.leading, 2)
        }
    }
}

struct MinutePicker: View {
    let label: String
    @Binding var minutes: Int

    var body: some View {
        Picker(label, selection: $minutes) {
            ForEach(Array(stride(from: 0, to: 24 * 60, by: 30)), id: \.self) { value in
                Text(String(format: "%02d:%02d", value / 60, value % 60)).tag(value)
            }
        }
    }
}

func miniToggle(_ binding: Binding<Bool>) -> some View {
    Toggle("", isOn: binding)
        .toggleStyle(.switch)
        .controlSize(.mini)
        .labelsHidden()
}
