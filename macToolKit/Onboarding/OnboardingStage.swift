import AppKit
import SwiftUI

/// The right side of the window: the three tiles, and what stands around them.
struct OnboardingStage: View {
    @ObservedObject var flow: OnboardingFlow
    @ObservedObject var player: OnboardingPlayer

    private static let left: CGFloat = 486
    private static let width: CGFloat = 418

    private var frame: OnboardingFrame { player.frame }
    private var isWelcome: Bool { flow.step == .welcome }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            Group {
                if flow.step == .done { menuBar.transition(.opacity) }
                tiles
                ForEach(frame.arrows.indices, id: \.self) { arrow(frame.arrows[$0]) }
                if !frame.keys.isEmpty { keys(frame.keys, y: 498) }
                if let pointer = frame.pointer { self.pointer(pointer) }
            }
            .accessibilityHidden(true)
            .allowsHitTesting(false)
            if !flow.step.tools.isEmpty {
                Text(flow.shownTool.title)
                    .font(.system(size: 13, weight: .medium))
                    .opacity(0.8)
                    .contentTransition(.opacity)
                    .animation(.easeOut(duration: 0.2), value: flow.shownTool)
                    .offset(x: Self.left, y: 44)
                    .accessibilityHidden(true)
            }
            extras
        }
        .foregroundStyle(OnboardingPalette.paper)
    }

    // MARK: - Tiles

    private var tiles: some View {
        ZStack(alignment: .topLeading) {
            tile(frame.a)
            tile(frame.b)
            tile(frame.c)
        }
        // Keeps the order of overlapping tiles among themselves.
        .compositingGroup()
    }

    private func tile(_ tile: OnboardingTile) -> some View {
        let shape = RoundedRectangle(cornerRadius: min(tile.radius, tile.rect.height / 2), style: .continuous)
        // Thinner around the small tiles of the menu bar icon.
        let gapWidth = isWelcome ? 0 : min(7, min(tile.rect.width, tile.rect.height) * 0.12)
        return OnboardingTileContent(tile: tile)
            .frame(width: tile.rect.width, height: tile.rect.height, alignment: .topLeading)
            .background(color(tile.fill))
            .clipShape(shape)
            // Tiles that overlap keep a gap, as in the icon.
            .background(shape.stroke(gap, lineWidth: gapWidth))
            .rotationEffect(.degrees(tile.angle))
            .opacity(tile.opacity)
            .offset(x: tile.rect.minX, y: tile.rect.minY)
            .zIndex(tile.z)
    }

    private var gap: Color {
        OnboardingPalette.slateTop.mix(with: OnboardingPalette.slateBottom, by: 0.45)
    }

    private func color(_ fill: OnboardingTile.Fill) -> Color {
        if isWelcome { return OnboardingPalette.ink }
        switch fill {
        case .paper: return OnboardingPalette.paper
        case .dim: return OnboardingPalette.dim
        case .faint: return OnboardingPalette.faint
        case .tint: return tint
        case .warm: return OnboardingPalette.paper.mix(with: nightColor, by: frame.warmth)
        }
    }

    private var tint: Color {
        switch flow.step {
        case .access: OnboardingPalette.green
        case .trySwitcher: OnboardingTool.windowSwitcher.tint
        case .tryRewritely: OnboardingTool.rewritely.tint
        default: flow.shownTool.tint
        }
    }

    /// White as the display shows it at the chosen temperature.
    private var nightColor: Color {
        let white = GammaController.whitepoint(kelvin: flow.appState.colorTemperature.kelvin)
        return Color(.sRGB, red: white.r, green: white.g, blue: white.b)
    }

    // MARK: - Around the tiles

    private func arrow(_ arrow: OnboardingArrow) -> some View {
        Image(systemName: "arrow.down")
            .font(.system(size: 20, weight: .bold))
            .rotationEffect(.degrees(arrow.angle))
            .foregroundStyle(.white)
            .frame(width: 48, height: 48)
            .background(Circle().fill(tint))
            .overlay(Circle().stroke(gap, lineWidth: 4))
            .offset(x: arrow.x - 24, y: arrow.y - 24)
    }

    private func keys(_ keys: [OnboardingKey], y: CGFloat, size: CGFloat = 52) -> some View {
        HStack(spacing: 10) {
            ForEach(keys.indices, id: \.self) { OnboardingKeycap(key: keys[$0], size: size) }
        }
        .frame(width: Self.width)
        .offset(x: Self.left, y: y)
    }

    private func pointer(_ pointer: OnboardingPointer) -> some View {
        let cursor = NSCursor.arrow
        return Image(nsImage: cursor.image)
            .scaleEffect(pointer.isDown ? 1.5 : 1.75, anchor: hotSpot(of: cursor))
            .offset(x: pointer.x - cursor.hotSpot.x, y: pointer.y - cursor.hotSpot.y)
    }

    private func hotSpot(of cursor: NSCursor) -> UnitPoint {
        UnitPoint(x: cursor.hotSpot.x / cursor.image.size.width, y: cursor.hotSpot.y / cursor.image.size.height)
    }

    // MARK: - What belongs to one page

    @ViewBuilder
    private var extras: some View {
        switch flow.step {
        case .welcome, .windows, .mouse, .finder:
            EmptyView()
        case .system:
            if flow.shownTool == .audioPriority {
                OnboardingDevices(flow: flow)
                    .onboardingRise(delay: 0.3)
            }
        case .access:
            accessLabels
                .onboardingRise(delay: 0.45)
        case .trySwitcher:
            Group {
                keys([
                    OnboardingKey(label: flow.shortcut.holdModifier.symbol, isDown: flow.isHoldKeyDown),
                    OnboardingKey(label: flow.shortcut.key.keycap, isDown: flow.isCycleKeyDown),
                ], y: 330, size: 92)
                .animation(.easeOut(duration: 0.09), value: flow.isHoldKeyDown)
                .animation(.easeOut(duration: 0.09), value: flow.isCycleKeyDown)
            }
            .accessibilityHidden(true)
            .onboardingRise(delay: 0.45)
        case .tryRewritely:
            OnboardingDraftField(text: $flow.draft)
                .frame(width: Self.width - 44, height: 136)
                .offset(x: Self.left + 22, y: 242)
                .onboardingRise(delay: 0.45)
        case .done:
            tips
                .onboardingRise(delay: 0.55)
        }
    }

    private var accessLabels: some View {
        ZStack(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Privacy & Security")
                    .font(.system(size: 12))
                    .opacity(0.8)
                Text(Permissions.accessibilityPageName)
                    .font(.system(size: 17, weight: .semibold))
            }
            .offset(x: 514, y: 204)
            if Permissions.accessibilityIsAddedByUser {
                // The "+" is a tile until the app is in the list.
                HStack(spacing: 0) {
                    Image(systemName: "plus")
                        .frame(width: 32, height: 32)
                        .opacity(flow.hasAccess ? 1 : 0)
                    Image(systemName: "minus")
                        .frame(width: 40, height: 32)
                        .opacity(0.6)
                }
                .font(.system(size: 15, weight: .semibold))
                .offset(x: 512, y: 408)
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - Last page

    /// The right end of the menu bar, with macToolKit's icon in it.
    private var menuBar: some View {
        HStack(spacing: 17) {
            Image(systemName: "wifi")
            Image(systemName: "battery.75percent")
            Image(systemName: "switch.2")
            Text(Date.now, format: .dateTime.weekday().hour().minute())
        }
        .font(.system(size: 13, weight: .medium))
        .padding(.trailing, 18)
        .frame(width: 530, height: 34, alignment: .trailing)
        .background(OnboardingPalette.dim)
        .offset(x: 430)
    }

    private var tips: some View {
        VStack(alignment: .leading, spacing: 26) {
            Text("Good to know")
                .font(.system(size: 14, weight: .semibold))
            ForEach(OnboardingTip.tips(for: flow), id: \.title) { tip in
                VStack(alignment: .leading, spacing: 5) {
                    Text(tip.title)
                        .font(.onboardingSerif(25))
                    Text(tip.detail)
                        .font(.system(size: 14))
                        .lineSpacing(4)
                        .opacity(0.85)
                }
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityElement(children: .combine)
            }
        }
        .frame(width: Self.width, alignment: .leading)
        .offset(x: Self.left, y: 112)
    }
}

/// What a tool can do beyond its page in the setup. Three at most, for the
/// tools that are on.
struct OnboardingTip {
    let title: String
    let detail: String

    @MainActor
    static func tips(for flow: OnboardingFlow) -> [OnboardingTip] {
        var tips: [OnboardingTip] = []
        func add(_ tool: OnboardingTool, _ title: String, _ detail: String) {
            if flow.isOn(tool) { tips.append(OnboardingTip(title: title, detail: detail)) }
        }
        add(.windowSwitcher, "Close windows from the switcher",
            "While it is open, W closes the selected window, M minimizes it and Q quits its app.")
        add(.rewritely, "Make your own trigger words",
            "Settings has the prompt behind each one. Change it, or add your own.")
        add(.maximizeWindows, "Option-click for full screen",
            "The green button still does it, with ⌥ held down.")
        add(.colorTemperature, "Follow the real sunset",
            "Color Temperature can use your location instead of fixed hours. It is in Settings.")
        add(.smoothScrolling, "Leave an app out",
            "If an app scrolls better by itself, add it to the exceptions in Settings.")
        add(.quitOnClose, "Keep some apps running",
            "Add them to the keep-running list in Settings, and closing their windows is only that.")
        add(.peek, "Look inside a .zip",
            "Select it in Finder and press Space. Nothing gets unpacked.")
        add(.cutPaste, "Change your mind about a cut",
            "Files stay where they are until you paste them.")
        return Array(tips.prefix(3))
    }
}

// MARK: - Tile contents

private struct OnboardingTileContent: View {
    let tile: OnboardingTile

    private var isDark: Bool { tile.fill == .dim || tile.fill == .faint || tile.fill == .tint }
    private var line: Color { isDark ? .white.opacity(0.28) : OnboardingPalette.paperLine }
    private var ink: Color { isDark ? .white : OnboardingPalette.paperText }

    var body: some View {
        switch tile.content {
        case .blank:
            Color.clear
        case .window:
            HStack(spacing: 6) {
                ForEach([0xF1665B, 0xF0B63F, 0x5BBF5E], id: \.self) { hex in
                    Circle()
                        .fill(Color(.sRGB, red: Double(hex >> 16 & 0xFF) / 255,
                                    green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255))
                        .frame(width: 10, height: 10)
                }
            }
            .padding(.leading, 13)
            .padding(.top, 12)
        case .page(let offset, let page):
            lines(page: page)
                .offset(y: -offset)
                .id(page)
                .transition(.asymmetric(insertion: .move(edge: page == 0 ? .leading : .trailing),
                                        removal: .move(edge: page == 0 ? .trailing : .leading)))
        case .text(let text):
            HStack(spacing: 2) {
                Text(text)
                    .font(.system(size: 19))
                    .contentTransition(.identity)
                Rectangle()
                    .fill(OnboardingPalette.purple)
                    .frame(width: 2, height: 24)
            }
            .foregroundStyle(ink)
            .padding(24)
            .fixedSize()
        case .label(let text):
            Text(text)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(ink)
                .lineLimit(1)
                .fixedSize()
                .frame(width: tile.rect.width, height: tile.rect.height)
        case .symbol(let name):
            Image(systemName: name)
                .resizable()
                .scaledToFit()
                .foregroundStyle(ink)
                .padding(min(tile.rect.width, tile.rect.height) * 0.24)
                .frame(width: tile.rect.width, height: tile.rect.height)
        case .list:
            list
        case .dock:
            HStack {
                ForEach(0..<2, id: \.self) { index in
                    if index > 0 { Spacer(minLength: 0) }
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(OnboardingPalette.faint)
                        .frame(width: 50, height: 50)
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 13)
        case .appRow:
            HStack(spacing: 12) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 38, height: 38)
                Text(Self.appName)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(ink)
            }
            .padding(.horizontal, 16)
            .frame(height: tile.rect.height)
        case .knob(let isOn):
            Circle()
                .fill(.white)
                .padding(3)
                .frame(width: tile.rect.height, height: tile.rect.height)
                .offset(x: isOn ? tile.rect.width - tile.rect.height : 0)
        }
    }

    /// The name System Settings lists the app under.
    static let appName = FileManager.default.displayName(atPath: Bundle.main.bundlePath)
        .replacingOccurrences(of: ".app", with: "")

    private func lines(page: Int) -> some View {
        VStack(alignment: .leading, spacing: 13) {
            ForEach(0..<30, id: \.self) { index in
                let isTitle = index % 7 == 0
                Capsule()
                    .fill(isTitle ? OnboardingPalette.faint : line)
                    .frame(width: isTitle ? 96 : [196, 172, 188, 140, 196, 118][(index + page * 3) % 6],
                           height: isTitle ? 13 : 9)
                    .padding(.top, isTitle && index > 0 ? 14 : 0)
            }
        }
        .padding(22)
        .frame(width: tile.rect.width, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }

    private static let files: [(symbol: String, name: String, size: String)] = [
        ("folder.fill", "2025", "14 items"),
        ("doc.text.fill", "January.pdf", "212 KB"),
        ("doc.text.fill", "February.pdf", "198 KB"),
        ("photo.fill", "Receipt.heic", "1.9 MB"),
        ("tablecells.fill", "Summary.xlsx", "44 KB"),
    ]

    private var list: some View {
        VStack(spacing: 0) {
            ForEach(Self.files, id: \.name) { file in
                Rectangle().fill(OnboardingPalette.paperLine.opacity(0.7)).frame(height: 1)
                HStack(spacing: 10) {
                    Image(systemName: file.symbol)
                        .foregroundStyle(OnboardingPalette.blue)
                        .frame(width: 20)
                    Text(file.name)
                    Spacer()
                    Text(file.size)
                        .monospacedDigit()
                        .opacity(0.65)
                }
                .frame(height: 49)
            }
        }
        .font(.system(size: 14))
        .foregroundStyle(ink)
        .padding(.horizontal, 18)
        .padding(.top, 66)
        .frame(width: 350)
    }
}

struct OnboardingKeycap: View {
    let key: OnboardingKey
    var size: CGFloat = 52

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
        let lip = size * 0.09
        Text(key.label)
            .font(.system(size: size * (key.label.count > 1 ? 0.3 : 0.42), weight: .medium))
            .foregroundStyle(OnboardingPalette.paperText)
            .padding(.horizontal, size * 0.28)
            .frame(minWidth: key.label.count > 3 ? size * 3 : size, minHeight: size)
            .background(shape.fill(OnboardingPalette.paper))
            .offset(y: key.isDown ? lip : 0)
            .background(shape.fill(OnboardingPalette.faint).offset(y: lip))
            .padding(.bottom, lip)
    }
}

// MARK: - Sound

/// The real outputs, best first. A click puts one at the top.
private struct OnboardingDevices: View {
    @ObservedObject var flow: OnboardingFlow

    static let limit = 3

    var body: some View {
        let devices = Array(flow.outputs.prefix(Self.limit))
        let isOn = flow.isOn(.audioPriority)
        ZStack(alignment: .topLeading) {
            Color.clear
            ForEach(devices) { device in
                let index = devices.firstIndex(of: device) ?? 0
                let rect = OnboardingScene.soundRow(index, of: devices.count)
                row(device, index: index, isFirst: isOn && index == 0)
                    .frame(width: rect.width, height: rect.height)
                    .contentShape(Rectangle())
                    .onTapGesture { flow.putFirst(device) }
                    .allowsHitTesting(isOn && index > 0)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(index + 1), \(device.name)")
                    .accessibilityAddTraits(isOn && index > 0 ? .isButton : [])
                    .accessibilityAction { flow.putFirst(device) }
                    .offset(x: rect.minX, y: rect.minY)
            }
            if !devices.isEmpty {
                Text(caption(count: devices.count, isOn: isOn))
                    .font(.system(size: 13))
                    .multilineTextAlignment(.center)
                    .frame(width: 418)
                    .offset(x: 486, y: OnboardingScene.soundRow(devices.count - 1, of: devices.count).maxY + 20)
            }
        }
    }

    private func caption(count: Int, isOn: Bool) -> String {
        if !isOn { return "What this Mac can play sound on now" }
        let more = flow.outputs.count - count
        if count == 1 { return "Plug in another one, and you can rank it in Settings" }
        return more > 0 ? "Click one to put it first. \(more) more in Settings." : "Click one to put it first"
    }

    private func row(_ device: LiveAudioDevice, index: Int, isFirst: Bool) -> some View {
        HStack(spacing: 14) {
            Text("\(index + 1)")
                .font(.onboardingSerif(24))
                .frame(width: 20)
            Image(systemName: device.transport.symbol(for: .output))
                .font(.system(size: 17))
                .frame(width: 26)
            Text(device.name)
                .font(.system(size: 15, weight: .medium))
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18)
        .foregroundStyle(isFirst ? OnboardingPalette.paperText : .white)
    }
}

// MARK: - Rewritely

/// The field to try Rewritely in. An `NSTextView`, so that it is the same
/// kind of field as in other apps, reached the same way.
private struct OnboardingDraftField: NSViewRepresentable {
    @Binding var text: String

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSTextView.scrollableTextView()
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = false
        guard let textView = scrollView.documentView as? NSTextView else { return scrollView }
        textView.delegate = context.coordinator
        textView.drawsBackground = false
        textView.isRichText = false
        textView.allowsUndo = true
        // The mistakes are the point, and macOS must not fix them first.
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.font = .systemFont(ofSize: 20)
        textView.textColor = NSColor(OnboardingPalette.paperText)
        textView.insertionPointColor = NSColor(OnboardingPalette.purple)
        textView.textContainerInset = .zero
        textView.textContainer?.lineFragmentPadding = 0
        textView.setAccessibilityLabel("Text to fix")
        textView.string = text
        // The view is not in the window yet.
        DispatchQueue.main.async {
            textView.window?.makeFirstResponder(textView)
            textView.setSelectedRange(NSRange(location: (textView.string as NSString).length, length: 0))
        }
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? NSTextView else { return }
        context.coordinator.text = $text
        if textView.string != text { textView.string = text }
    }

    func makeCoordinator() -> Coordinator { Coordinator(text: $text) }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var text: Binding<String>
        init(text: Binding<String>) { self.text = text }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            text.wrappedValue = textView.string
        }
    }
}

extension TriggerKey {
    /// As it is written in a sentence.
    var name: String { self == .tab ? "Tab" : "`" }
    /// As it is printed on the key.
    var keycap: String { self == .tab ? "tab" : "`" }
}
