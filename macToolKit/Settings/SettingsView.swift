import SwiftUI

// Layout modeled on Dictify: dark slim sidebar with uppercase section labels
// and quiet gray selection, detail pane of large rounded cards — hero card
// with circular icon + status chip, section headers with trailing link
// actions, generous padding throughout.

struct SettingsView: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            detail
        }
        .frame(width: 840)
        .frame(minHeight: 560)
        .background(Color(nsColor: .appWindowBackground))
        .ignoresSafeArea()
    }

    // MARK: Sidebar

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 30, height: 30)
                VStack(alignment: .leading, spacing: 1) {
                    Text("macToolKit")
                        .font(.headline)
                    Text("Settings")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 10)
            .padding(.top, 36)
            .padding(.bottom, 14)

            ForEach(Array(SettingsTab.sections.enumerated()), id: \.offset) { index, section in
                SidebarSectionLabel(section.title)
                    .padding(.top, index == 0 ? 0 : 12)
                ForEach(section.tabs) { tab in
                    SidebarRow(tab: tab, selected: appState.settingsTab == tab) {
                        appState.settingsTab = tab
                    }
                }
            }

            Spacer()
        }
        .padding(.horizontal, 10)
        .frame(width: 204)
        .frame(maxHeight: .infinity)
        .background(Color(nsColor: .appSidebarBackground))
        .overlay(alignment: .trailing) {
            Rectangle()
                .fill(Color(nsColor: .separatorColor).opacity(0.5))
                .frame(width: 1)
        }
    }

    // MARK: Detail

    private var detail: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                switch appState.settingsTab {
                case .display: DisplayPane()
                case .rewritely: RewritelyPane()
                case .mouse: MousePane()
                case .windowSwitcher: WindowSwitcherPane()
                case .windowBehavior: WindowBehaviorPane()
                case .finder: FinderPane()
                case .audioPriority: AudioPriorityPane()
                case .general: GeneralPane()
                case .about: AboutPane()
                }
            }
            .id(appState.settingsTab)
            .transition(.opacity)
            .padding(.horizontal, 24)
            .padding(.top, 32)
            .padding(.bottom, 24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .animation(.easeOut(duration: 0.18), value: appState.settingsTab)
        // Dictify uses compact macOS controls throughout the detail pane.
        .controlSize(.small)
    }
}

// MARK: - Building blocks

struct SidebarSectionLabel: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text.uppercased())
            .font(.caption2.weight(.semibold))
            .kerning(1.1)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 10)
            .padding(.bottom, 4)
    }
}

struct SidebarRow: View {
    let tab: SettingsTab
    let selected: Bool
    let action: () -> Void

    @State private var hovering = false

    private var rowBackground: AnyShapeStyle {
        if selected { return AnyShapeStyle(Color.accentColor) }
        if hovering { return AnyShapeStyle(.quaternary.opacity(0.5)) }
        return AnyShapeStyle(.clear)
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                IconTile(icon: tab.icon, tint: tab.tint, side: 20)
                Text(tab.title)
                    .foregroundStyle(selected ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                Spacer(minLength: 0)
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 8)
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(rowBackground)
            )
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

/// Large rounded card surface.

extension Bundle {
    /// Marketing version shown in General and About panes.
    var shortVersion: String {
        infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
    }
}
