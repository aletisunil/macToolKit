import SwiftUI

/// The left side: the question or the instruction, and the way on.
struct OnboardingColumn: View {
    @ObservedObject var flow: OnboardingFlow

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            page
                .frame(maxWidth: .infinity, alignment: .leading)
                .onboardingRise()
                .id(flow.step)
                .transition(.identity)
            Spacer(minLength: 0)
            footer
        }
        .padding(.top, 72)
        .padding(.horizontal, 44)
        .padding(.bottom, 32)
    }

    @ViewBuilder
    private var page: some View {
        switch flow.step {
        case .welcome: EmptyView()
        case .windows: toolsPage("How should windows behave?")
        case .mouse: toolsPage("Make the mouse feel right")
        case .finder: toolsPage("Two things Finder leaves out")
        case .system: toolsPage("Easy on the eyes and ears")
        case .access: accessPage
        case .trySwitcher: trySwitcherPage
        case .tryRewritely: tryRewritelyPage
        case .done: donePage
        }
    }

    // MARK: - Tools

    private func toolsPage(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 22) {
            title(text)
            VStack(spacing: 10) {
                ForEach(flow.step.tools) { OnboardingToolCard(tool: $0, flow: flow) }
            }
        }
    }

    // MARK: - Accessibility

    private var accessPage: some View {
        VStack(alignment: .leading, spacing: 18) {
            if flow.hasAccess {
                title("That’s all it needs")
                lead("\(toolNames) \(flow.toolsNeedingAccess.count == 1 ? "is" : "are") running now.")
            } else {
                title("One permission from macOS")
                lead("\(toolNames) \(flow.toolsNeedingAccess.count == 1 ? "needs" : "need") it "
                    + "to notice keys and clicks and to move windows. What macToolKit sees stays on this Mac.")
                if flow.hasLimitedAccess {
                    note(Permissions.limitedAccessHelp)
                } else if Permissions.accessibilityIsAddedByUser {
                    VStack(alignment: .leading, spacing: 10) {
                        settingsStep(1, "Click + below the list and choose macToolKit.")
                        settingsStep(2, "Choose “Override System Protections”. With “Choose Apps”, "
                            + "it works only in those apps.")
                        settingsStep(3, "Confirm what macOS lists. This window then comes back.")
                    }
                } else {
                    note("Turn on macToolKit under Privacy & Security, \(Permissions.accessibilityPageName)."
                        + (flow.askedForAccess ? " This window comes back when it is on." : ""))
                }
            }
        }
    }

    /// "Window Switcher and Side Buttons", or the first two and how many more.
    private var toolNames: String {
        let names = flow.toolsNeedingAccess.map(\.title)
        let shown = names.count <= 3 ? names : Array(names.prefix(2)) + ["\(names.count - 2) more"]
        // British English, for a list without a comma before the "and".
        return shown.formatted(.list(type: .and).locale(Locale(identifier: "en_GB")))
    }

    private func settingsStep(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(number)").monospacedDigit().fontWeight(.semibold)
            note(text)
        }
        .font(.system(size: 13))
        .accessibilityElement(children: .combine)
    }

    // MARK: - Trying things

    private var trySwitcherPage: some View {
        VStack(alignment: .leading, spacing: 18) {
            title(flow.switchPhase == .done ? "There and back again" : "Go on, switch")
            lead(trySwitcherLead)
            if !PermissionMonitor.shared.screenRecording {
                VStack(alignment: .leading, spacing: 6) {
                    note("The switcher shows app icons for now. With Screen Recording allowed, "
                        + "it shows what is in each window.")
                    Button("Show window previews") { flow.showWindowPreviews() }
                        .buttonStyle(.plain)
                        .font(.system(size: 13, weight: .semibold))
                        .underline()
                    // Only an unfinished setup opens again by itself.
                    if !flow.isReplay {
                        note("If macOS wants to reopen macToolKit, let it. The setup continues here.")
                    }
                }
                .padding(.top, 8)
            }
        }
    }

    private var trySwitcherLead: String {
        let hold = flow.shortcut.holdModifier.symbol, key = flow.shortcut.key.name
        switch flow.switchPhase {
        case .waiting:
            return "Hold \(hold) and press \(key) until the window you want is lit, then let go. "
                + "Do it once more to come back here."
        case .open:
            return "Press \(key) to move on. Let go of \(hold) to switch."
        case .stayed:
            return "That stayed on this window. Hold \(hold), press \(key) until another one is lit, "
                + "then let go."
        case .away:
            return "Now come back the same way: hold \(hold) and press \(key)."
        case .done:
            return "The last window is always one press away. The list also has minimized windows "
                + "and those on other desktops."
        }
    }

    private var tryRewritelyPage: some View {
        VStack(alignment: .leading, spacing: 18) {
            title(flow.rewritePhase == .done ? "Fixed, right where it was" : "Fix a sentence")
            lead(tryRewritelyLead)
        }
    }

    private var tryRewritelyLead: String {
        guard let word = flow.triggerWord else { return "Add a trigger word in Settings first, under Rewritely." }
        return switch flow.rewritePhase {
        case .waiting:
            "Type \(word) at the end of the text on the right."
        case .working:
            "Apple Intelligence is on it. The text never leaves this Mac."
        case .done:
            "It works the same way in mail, chats and documents. Type \(word) again to go another round."
        case .failed:
            "That did not work this time. Type \(word) at the end of the text to try again."
        }
    }

    // MARK: - Last page

    private var donePage: some View {
        VStack(alignment: .leading, spacing: 26) {
            VStack(alignment: .leading, spacing: -11) {
                Text("That’s it.")
                Text("Look up.")
            }
            .font(.onboardingSerif(60))
            .tracking(-1.8)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            lead("macToolKit lives in the menu bar. Click its icon to turn a tool on or off, whenever you like.")
            if !flow.toolsNeedingAccess.isEmpty, !flow.hasAccess {
                note("\(toolNames) \(flow.toolsNeedingAccess.count == 1 ? "starts" : "start") once you allow "
                    + "Accessibility. You can do that later in Settings, under General.")
            }
            Toggle("Open macToolKit when I log in",
                   isOn: Binding(get: { flow.opensAtLogin }, set: { flow.setOpensAtLogin($0) }))
                .toggleStyle(.switch)
                .tint(OnboardingPalette.green)
                .font(.system(size: 14))
        }
    }

    // MARK: - Footer

    private var footer: some View {
        HStack(spacing: 0) {
            Button { flow.goBack() } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(OnboardingPalette.softText)
                    .frame(width: 40, height: 40)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Back")
            .padding(.leading, -12)

            progress
                .padding(.leading, 8)
            Spacer(minLength: 4)
            secondaryButton
            primaryButton
        }
    }

    private static let pageCount = 6

    /// How many of the pages are behind the user, the current one included.
    private var progressCount: Int {
        switch flow.step {
        case .welcome: 0
        case .windows: 1
        case .mouse: 2
        case .finder: 3
        case .system: 4
        case .access: 5
        case .trySwitcher, .tryRewritely, .done: 6
        }
    }

    private var progress: some View {
        HStack(spacing: 4) {
            ForEach(1...Self.pageCount, id: \.self) { page in
                RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                    .fill(page <= progressCount ? OnboardingPalette.selectedBorder : OnboardingPalette.border)
                    .frame(width: 10, height: 8)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Step \(progressCount) of \(Self.pageCount)")
    }

    @ViewBuilder
    private var secondaryButton: some View {
        if flow.step == .access, !flow.hasAccess {
            Button("Not now") { flow.goForward() }
                .buttonStyle(OnboardingQuietButtonStyle())
        }
    }

    @ViewBuilder
    private var primaryButton: some View {
        switch flow.step {
        case .welcome:
            EmptyView()
        case .access where !flow.hasAccess:
            primary("Open Settings") { flow.openAccessibilitySettings() }
        case .done:
            primary("Start using macToolKit") { flow.finish() }
        default:
            primary("Continue") { flow.goForward() }
        }
    }

    private func primary(_ label: String, action: @escaping () -> Void) -> some View {
        Button(label, action: action)
            .buttonStyle(OnboardingPrimaryButtonStyle())
            .keyboardShortcut(.defaultAction)
    }

    // MARK: - Text

    private func title(_ text: String) -> some View {
        Text(text)
            .font(.onboardingSerif(36))
            .tracking(-0.7)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    private func lead(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 14))
            .lineSpacing(4)
            .foregroundStyle(OnboardingPalette.softText)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 13))
            .lineSpacing(3)
            .foregroundStyle(OnboardingPalette.softText)
            .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - One tool

/// A tool with its switch, and the one setting worth choosing right away.
private struct OnboardingToolCard: View {
    let tool: OnboardingTool
    @ObservedObject var flow: OnboardingFlow

    private var isOn: Bool { flow.isOn(tool) }
    private var problem: String? { tool == .rewritely ? flow.rewritelyProblem : nil }
    private var canToggle: Bool { tool.isOn != nil && (problem == nil || isOn) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(tool.title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(OnboardingPalette.text)
                        .accessibilityHidden(tool.isOn != nil)
                    Text(problem ?? detail)
                        .font(.system(size: 13))
                        .lineSpacing(2)
                        .foregroundStyle(OnboardingPalette.softText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                if tool.isOn == nil {
                    Text("Built in")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(OnboardingPalette.softText)
                } else {
                    Toggle(tool.title, isOn: Binding(get: { isOn }, set: { flow.set(tool, on: $0) }))
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .labelsHidden()
                        .tint(tool.tint)
                        .disabled(!canToggle)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { if canToggle { flow.set(tool, on: !isOn) } }
            if isOn { setting }
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 13)
        .background(shape.fill(OnboardingPalette.card))
        .overlay(shape.strokeBorder(isOn && tool.isOn != nil ? OnboardingPalette.selectedBorder
                                        : OnboardingPalette.border,
                                    lineWidth: isOn && tool.isOn != nil ? 1.5 : 1))
        .onHover { if $0 { flow.look(at: tool) } }
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 12, style: .continuous) }

    private var detail: String {
        switch tool {
        case .windowSwitcher:
            "Hold \(flow.shortcut.holdModifier.symbol) and press \(flow.shortcut.key.name) "
                + "to jump to any window, not only to an app."
        case .quitOnClose: "Closing an app’s last window quits the app."
        case .maximizeWindows: "The green button fills the screen. Click it again to go back."
        case .smoothScrolling: "The mouse wheel glides like a trackpad."
        case .scrollReverser: "Flips the scroll direction."
        case .sideButtons: "Mouse buttons 4 and 5 go back and forward."
        case .rewritely:
            flow.triggerWord.map { "End a text with \($0) and Apple Intelligence corrects it in place." }
                ?? "Add a trigger word in Settings to correct your text with it."
        case .cutPaste: "⌘X picks files up. ⌘V moves them to the folder you are in."
        case .peek: "Select a folder or a .zip and press Space to look inside."
        case .colorTemperature: "Warmer light for the evening."
        case .audioPriority: "The best speakers and microphone take over when you plug them in."
        }
    }

    @ViewBuilder
    private var setting: some View {
        switch tool {
        case .scrollReverser:
            Picker("Reverse", selection: reversedDevices) {
                Text("Mouse wheel").tag(ReversedDevices?.some(.mouse))
                Text("Trackpad").tag(ReversedDevices?.some(.trackpad))
                Text("Both").tag(ReversedDevices?.some(.both))
            }
            .pickerStyle(.segmented)
            .buttonSizing(.flexible)
            .labelsHidden()
        case .colorTemperature:
            OnboardingWarmth(controller: flow.appState.colorTemperature)
        default:
            EmptyView()
        }
    }

    private enum ReversedDevices { case mouse, trackpad, both }

    /// Nil when both are off in Settings: then no segment is selected.
    private var reversedDevices: Binding<ReversedDevices?> {
        let tap = flow.appState.scrollTap
        return Binding {
            switch (tap.reverseMouse, tap.reverseTrackpad) {
            case (true, true): .both
            case (true, false): .mouse
            case (false, true): .trackpad
            case (false, false): nil
            }
        } set: {
            guard let devices = $0 else { return }
            tap.reverseMouse = devices != .trackpad
            tap.reverseTrackpad = devices != .mouse
        }
    }
}

/// When the display warms up, and how much. The display itself shows it.
private struct OnboardingWarmth: View {
    @ObservedObject var controller: ColorTemperatureController

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("When", selection: Binding(get: { controller.mode }, set: { mode in
                controller.mode = mode
                controller.preview()
            })) {
                Text("In the evening").tag(ColorTemperatureMode.auto)
                Text("Always").tag(ColorTemperatureMode.manual)
            }
            .pickerStyle(.segmented)
            .buttonSizing(.flexible)
            .labelsHidden()
            HStack(spacing: 10) {
                Text("Warm")
                Slider(value: Binding(get: { controller.kelvin }, set: { kelvin in
                    controller.kelvin = kelvin
                    controller.preview()
                }), in: ColorTemperatureController.minKelvin...ColorTemperatureController.maxKelvin)
                    .controlSize(.small)
                    .tint(OnboardingPalette.orange)
                    .accessibilityLabel("Night temperature")
                Text("Daylight")
            }
            .font(.system(size: 12))
            .foregroundStyle(OnboardingPalette.softText)
        }
    }
}
