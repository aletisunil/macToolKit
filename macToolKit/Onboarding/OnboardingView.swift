import SwiftUI

/// The first-run setup. The first page is one sheet, with the three tiles of
/// the app icon hanging crooked on it. On the next ones the slate of the icon
/// slides in on the right, and the same three tiles act out each tool.
struct OnboardingView: View {
    static let size = CGSize(width: 960, height: 640)
    nonisolated static let columnWidth: CGFloat = 430

    @ObservedObject var flow: OnboardingFlow
    @StateObject private var player = OnboardingPlayer()

    private var isWelcome: Bool { flow.step == .welcome }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color(nsColor: .appWindowBackground)
            if !isWelcome {
                OnboardingColumn(flow: flow)
                    .frame(width: Self.columnWidth, height: Self.size.height)
            }
            stage
        }
        .foregroundStyle(OnboardingPalette.text)
        .frame(width: Self.size.width, height: Self.size.height)
        .ignoresSafeArea()
        .task(id: scene) {
            await player.play(scene, rounds: flow.isTouring || scene.isStill ? 1 : 2)
            if !Task.isCancelled, !onboardingReducesMotion { flow.showNextTool() }
        }
    }

    private var stage: some View {
        ZStack(alignment: .topLeading) {
            ZStack {
                Color(nsColor: .appWindowBackground)
                LinearGradient(colors: [OnboardingPalette.slateTop, OnboardingPalette.slateBottom],
                               startPoint: .top, endPoint: .bottom)
                    .opacity(isWelcome ? 0 : 1)
            }
            .animation(motion(.easeInOut(duration: 0.7)), value: isWelcome)
            .allowsHitTesting(false)
            OnboardingStage(flow: flow, player: player)
                .animation(motion(.easeInOut(duration: 0.5)), value: isWelcome)
            if isWelcome {
                OnboardingWelcome { flow.goForward() }
                    .transition(.identity)
            }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .mask(alignment: .trailing) {
            Rectangle()
                .frame(width: isWelcome ? Self.size.width : Self.size.width - Self.columnWidth)
                .animation(motion(.timingCurve(0.65, 0, 0.15, 1, duration: 0.95)), value: isWelcome)
        }
        // The mask only hides: without this the stage would take the clicks
        // meant for the column.
        .contentShape(StageArea(isFull: isWelcome))
    }

    private func motion(_ animation: Animation) -> Animation? {
        onboardingReducesMotion ? nil : animation
    }

    private var scene: OnboardingScene {
        switch flow.step {
        case .welcome: return .welcome
        case .windows, .mouse, .finder, .system:
            let tool = flow.shownTool
            if tool == .audioPriority {
                return .sound(count: min(flow.outputs.count, 3), isOn: flow.isOn(tool))
            }
            return .tool(tool, words: words(for: tool))
        case .access: return .access(isGranted: flow.hasAccess, isAddedByUser: Permissions.accessibilityIsAddedByUser)
        case .trySwitcher:
            switch flow.switchPhase {
            case .waiting, .stayed: return .trySwitcher(selected: nil)
            case .open, .away: return .trySwitcher(selected: 1)
            case .done: return .trySwitcher(selected: 0)
            }
        case .tryRewritely: return .tryRewritely(words: words(for: .rewritely))
        case .done: return .menuBar
        }
    }

    /// The keys or trigger words a scene shows, as they are set.
    private func words(for tool: OnboardingTool) -> [String] {
        switch tool {
        case .windowSwitcher: [flow.shortcut.holdModifier.symbol, flow.shortcut.key.keycap]
        case .rewritely: Array(flow.appState.rewritely.triggers.triggers.prefix(2).map(\.word))
        default: []
        }
    }

    private struct StageArea: Shape {
        let isFull: Bool
        func path(in rect: CGRect) -> Path {
            Path(isFull ? rect : rect.divided(atDistance: OnboardingView.columnWidth, from: .minXEdge).remainder)
        }
    }
}

// MARK: - First page

private struct OnboardingWelcome: View {
    let start: () -> Void

    var body: some View {
        ZStack(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: -25) {
                Text("Fix the")
                Text("little things.")
            }
            .font(.onboardingSerif(104))
            .tracking(-3.6)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            .onboardingRise(delay: 0.3, blur: 14)
            .offset(x: 56, y: 72)

            HStack(alignment: .bottom) {
                Text("Eleven small tools for windows, mouse, files, screen and sound. "
                    + "Turn on the ones you want. The rest stay out of your way.")
                    .font(.system(size: 17))
                    .lineSpacing(4)
                    .frame(width: 420, alignment: .leading)
                Spacer()
                Button("Set up macToolKit", action: start)
                    .buttonStyle(OnboardingPrimaryButtonStyle(isLarge: true))
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 56)
            .padding(.bottom, 44)
            .frame(maxHeight: .infinity, alignment: .bottom)
            .onboardingRise(delay: 0.9, blur: 14)
        }
    }
}
