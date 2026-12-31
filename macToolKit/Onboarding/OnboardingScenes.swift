import SwiftUI

/// One of the three tiles of the app icon. The same three play every part on
/// the stage: a window, the Dock, a mouse, a file.
struct OnboardingTile: Equatable {
    enum Fill: Equatable {
        case paper, dim, faint, tint
        /// Paper in the light of the display's color temperature.
        case warm
    }

    enum Content: Equatable {
        case blank
        /// Close, minimize and zoom buttons.
        case window
        /// Lines of text, scrolled by `offset`. `page` picks which text.
        case page(offset: CGFloat, page: Int)
        case text(String)
        case label(String)
        case symbol(String)
        case list
        case dock
        case appRow
        case knob(isOn: Bool)
    }

    var rect: CGRect
    var radius: CGFloat = 16
    var fill = Fill.paper
    var angle: Double = 0
    var opacity: Double = 1
    var z: Double = 0
    var content = Content.blank

    init(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat,
         radius: CGFloat = 16, fill: Fill = .paper, angle: Double = 0,
         opacity: Double = 1, z: Double = 0, content: Content = .blank) {
        rect = CGRect(x: x, y: y, width: width, height: height)
        self.radius = radius
        self.fill = fill
        self.angle = angle
        self.opacity = opacity
        self.z = z
        self.content = content
    }

    func with(_ change: (inout OnboardingTile) -> Void) -> OnboardingTile {
        var copy = self
        change(&copy)
        return copy
    }
}

struct OnboardingKey: Equatable {
    let label: String
    var isDown = false
}

struct OnboardingPointer: Equatable {
    var x: CGFloat
    var y: CGFloat
    var isDown = false
}

/// A round badge with an arrow, for a direction.
struct OnboardingArrow: Equatable {
    var x: CGFloat
    var y: CGFloat
    /// 0 points down.
    var angle: Double = 0
}

/// One moment of a scene, and how long it lasts.
struct OnboardingFrame: Equatable {
    var a: OnboardingTile
    var b: OnboardingTile
    var c: OnboardingTile
    var keys: [OnboardingKey] = []
    var pointer: OnboardingPointer?
    var arrows: [OnboardingArrow] = []
    /// 0 is daylight, 1 the chosen night temperature.
    var warmth: Double = 0
    var hold = 1.0
    var motion = Animation.spring(duration: 0.5, bounce: 0.16)

    func with(_ change: (inout OnboardingFrame) -> Void) -> OnboardingFrame {
        var copy = self
        change(&copy)
        return copy
    }
}

/// What the stage shows. Positions are those of the 960 x 640 window; the
/// stage is the part right of the text column, centered on x = 695.
enum OnboardingScene: Equatable {
    case welcome
    case tool(OnboardingTool, words: [String])
    /// The tiles are the rows of the real devices.
    case sound(count: Int, isOn: Bool)
    case access(isGranted: Bool, isAddedByUser: Bool)
    case trySwitcher(selected: Int?)
    case tryRewritely(words: [String])
    case menuBar

    var frames: [OnboardingFrame] {
        switch self {
        case .welcome: Self.straighten
        case .tool(let tool, let words): Self.frames(of: tool, words: words)
        case .sound(let count, let isOn): [Self.sound(count: count, isOn: isOn)]
        case .access(let isGranted, let isAddedByUser):
            [isAddedByUser ? Self.addedAccess(isGranted: isGranted) : Self.access(isGranted: isGranted)]
        case .trySwitcher(let selected): [Self.trySwitcher(selected: selected)]
        case .tryRewritely(let words): [Self.tryRewritely(words: words)]
        case .menuBar: [Self.inMenuBar]
        }
    }

    /// A single picture, with nothing to repeat.
    var isStill: Bool {
        if case .tool = self { return false }
        return true
    }

    /// The one picture that says the most, for Reduce Motion.
    var still: OnboardingFrame {
        let frames = frames
        guard case .tool(let tool, _) = self else { return frames[frames.count - 1] }
        let index = switch tool {
        case .windowSwitcher: 2
        case .maximizeWindows: 3
        case .cutPaste: 4
        case .peek: 1
        case .colorTemperature: 1
        default: frames.count - 1
        }
        return frames[index]
    }

    private static func frames(of tool: OnboardingTool, words: [String]) -> [OnboardingFrame] {
        switch tool {
        case .windowSwitcher: switcher(keys: words)
        case .quitOnClose: quitOnClose
        case .maximizeWindows: maximize
        case .smoothScrolling: smoothScrolling
        case .scrollReverser: scrollReverser
        case .sideButtons: sideButtons
        case .rewritely: rewritely(words: words)
        case .cutPaste: cutPaste
        case .peek: peek
        case .colorTemperature: colorTemperature
        case .audioPriority: [sound(count: 3, isOn: false)]
        }
    }

    // MARK: - The icon

    /// The three tiles as they are in the app icon.
    static func icon(x: CGFloat, y: CGFloat, scale s: CGFloat) -> OnboardingFrame {
        OnboardingFrame(
            a: OnboardingTile(x - 126 * s, y - 84 * s, 125 * s, 81 * s, radius: 19 * s),
            b: OnboardingTile(x - 105 * s, y + 14 * s, 114 * s, 70 * s, radius: 19 * s),
            c: OnboardingTile(x + 25 * s, y - 70 * s, 101 * s, 141 * s, radius: 19 * s))
    }

    /// Three tiles hang crooked, and get straightened one by one.
    private static let straighten: [OnboardingFrame] = {
        let tidy = icon(x: 754, y: 408, scale: 1.2)
        let click = Animation.spring(duration: 0.42, bounce: 0.42)
        let crooked = tidy.with {
            $0.a.angle = -13
            $0.a.rect = $0.a.rect.offsetBy(dx: -26, dy: 14)
            $0.b.angle = 9
            $0.b.rect = $0.b.rect.offsetBy(dx: -18, dy: 30)
            $0.c.angle = 7
            $0.c.rect = $0.c.rect.offsetBy(dx: 22, dy: -20)
            $0.hold = 1.9
        }
        let first = crooked.with { $0.a = tidy.a; $0.hold = 0.42; $0.motion = click }
        let second = first.with { $0.b = tidy.b }
        return [crooked, first, second, tidy.with { $0.motion = click }]
    }()

    /// The icon at its real size, among the others in the menu bar.
    private static let inMenuBar = icon(x: 716, y: 17, scale: 0.088)
        .with { $0.motion = .spring(duration: 0.8, bounce: 0.12) }

    // MARK: - Windows

    private static func switcher(keys words: [String]) -> [OnboardingFrame] {
        let hold = words.first ?? "⌥", cycle = words.last ?? "tab"
        func keys(_ holdDown: Bool, _ cycleDown: Bool) -> [OnboardingKey] {
            [OnboardingKey(label: hold, isDown: holdDown), OnboardingKey(label: cycle, isDown: cycleDown)]
        }
        let start = OnboardingFrame(
            a: OnboardingTile(498, 112, 250, 176, fill: .dim, content: .window),
            b: OnboardingTile(650, 150, 240, 176, fill: .faint, z: 1, content: .window),
            c: OnboardingTile(545, 196, 280, 190, z: 2, content: .window),
            keys: keys(false, false), hold: 1.1)
        let row = start.with {
            $0.c = OnboardingTile(498, 206, 122, 92, radius: 12, z: 2, content: .window)
            $0.b = OnboardingTile(634, 206, 122, 92, radius: 12, fill: .tint, z: 1, content: .window)
            $0.a = OnboardingTile(770, 206, 122, 92, radius: 12, content: .window)
            $0.keys = keys(true, true)
            $0.hold = 0.35
        }
        let next = row.with {
            $0.b.fill = .paper
            $0.a.fill = .tint
            $0.motion = .easeOut(duration: 0.14)
        }
        return [
            start,
            start.with { $0.keys = keys(true, false); $0.hold = 0.4 },
            row,
            row.with { $0.keys = keys(true, false); $0.hold = 0.6 },
            next,
            next.with { $0.keys = keys(true, false); $0.hold = 0.7 },
            start.with {
                $0.a = OnboardingTile(545, 196, 280, 190, fill: .tint, z: 3, content: .window)
                $0.c = OnboardingTile(498, 112, 250, 176, fill: .dim, z: 1, content: .window)
                $0.b.z = 2
                $0.hold = 1.6
            },
        ]
    }

    private static let quitOnClose: [OnboardingFrame] = {
        let open = OnboardingFrame(
            a: OnboardingTile(545, 116, 300, 214, z: 1, content: .window),
            b: OnboardingTile(588, 440, 214, 76, radius: 22, fill: .dim, content: .dock),
            c: OnboardingTile(670, 453, 50, 50, radius: 13, fill: .tint, z: 2, content: .symbol("macwindow")),
            pointer: OnboardingPointer(x: 790, y: 372), hold: 0.9)
        let onButton = open.with {
            $0.pointer = OnboardingPointer(x: 563, y: 133)
            $0.motion = .easeInOut(duration: 0.6)
            $0.hold = 0.75
        }
        let closed = onButton.with {
            $0.a = OnboardingTile(670, 453, 50, 50, radius: 13, opacity: 0, z: 1, content: .window)
            $0.motion = .easeIn(duration: 0.3)
            $0.hold = 0.55
        }
        return [
            open, onButton,
            onButton.with { $0.pointer?.isDown = true; $0.motion = .easeOut(duration: 0.1); $0.hold = 0.16 },
            closed,
            closed.with {
                $0.c = OnboardingTile(690, 473, 10, 10, radius: 5, fill: .tint, opacity: 0, z: 2,
                                      content: .symbol("macwindow"))
                $0.b = OnboardingTile(619, 440, 152, 76, radius: 22, fill: .dim, content: .dock)
                $0.motion = .spring(duration: 0.45, bounce: 0.2)
                $0.hold = 1.7
            },
        ]
    }()

    private static let maximize: [OnboardingFrame] = {
        let small = OnboardingFrame(
            a: OnboardingTile(556, 222, 206, 132, z: 2, content: .window),
            b: OnboardingTile(488, 136, 414, 276, radius: 20, fill: .dim),
            c: OnboardingTile(640, 420, 110, 14, radius: 7, fill: .dim),
            pointer: OnboardingPointer(x: 800, y: 380), hold: 0.8)
        let aimed = small.with {
            $0.pointer = OnboardingPointer(x: 606, y: 239)
            $0.motion = .easeInOut(duration: 0.55)
            $0.hold = 0.7
        }
        let press = aimed.with {
            $0.pointer?.isDown = true
            $0.motion = .easeOut(duration: 0.1)
            $0.hold = 0.16
        }
        let full = aimed.with {
            $0.a = OnboardingTile(498, 146, 394, 256, radius: 12, fill: .tint, z: 2, content: .window)
            $0.motion = .spring(duration: 0.45, bounce: 0.1)
            $0.hold = 1.1
        }
        let back = full.with {
            $0.pointer = OnboardingPointer(x: 548, y: 163)
            $0.motion = .easeInOut(duration: 0.4)
            $0.hold = 0.7
        }
        return [
            small, aimed, press, full, back,
            back.with { $0.pointer?.isDown = true; $0.motion = .easeOut(duration: 0.1); $0.hold = 0.16 },
            back.with { $0.a = small.a; $0.motion = full.motion; $0.hold = 1.2 },
        ]
    }()

    // MARK: - Mouse and keyboard

    /// A page on the left, a mouse with its wheel on the right.
    private static func mouse(scrolled offset: CGFloat = 0, page: Int = 0, wheel: CGFloat = 0) -> OnboardingFrame {
        OnboardingFrame(
            a: OnboardingTile(490, 130, 240, 380, radius: 18, content: .page(offset: offset, page: page)),
            b: OnboardingTile(782, 226, 112, 188, radius: 56, fill: .dim),
            c: OnboardingTile(831, 262 + wheel, 14, 40, radius: 7, fill: .tint, z: 1))
    }

    private static let smoothScrolling: [OnboardingFrame] = {
        let glide = Animation.timingCurve(0.12, 0.75, 0.15, 1, duration: 1.15)
        func notch(to offset: CGFloat, wheel: CGFloat) -> [OnboardingFrame] {
            [
                mouse(scrolled: offset, wheel: wheel).with { $0.motion = glide; $0.hold = 0.95 },
                mouse(scrolled: offset).with { $0.motion = .easeOut(duration: 0.15); $0.hold = 0.12 },
            ]
        }
        return [mouse().with { $0.hold = 0.5 }]
            + notch(to: 130, wheel: 12) + notch(to: 280, wheel: 12)
            + notch(to: 130, wheel: -12) + notch(to: 0, wheel: -12)
    }()

    private static let scrollReverser: [OnboardingFrame] = {
        func arrows(_ angle: Double) -> [OnboardingArrow] {
            [OnboardingArrow(x: 610, y: 320, angle: angle), OnboardingArrow(x: 838, y: 460)]
        }
        let start = mouse(scrolled: 140).with { $0.arrows = arrows(0); $0.hold = 0.7 }
        let same = mouse(scrolled: 0, wheel: 12).with {
            $0.arrows = arrows(0)
            $0.motion = .easeOut(duration: 0.8)
            $0.hold = 1.1
        }
        let flipped = mouse(scrolled: 0).with { $0.arrows = arrows(180); $0.hold = 0.8 }
        let reversed = mouse(scrolled: 150, wheel: 12).with {
            $0.arrows = arrows(180)
            $0.motion = .easeOut(duration: 0.8)
            $0.hold = 1.3
        }
        return [start, same, flipped, reversed]
    }()

    private static let sideButtons: [OnboardingFrame] = {
        func buttons(page: Int, arrow angle: Double, down: Bool) -> OnboardingFrame {
            mouse(page: page).with {
                $0.c = OnboardingTile(down ? 774 : 768, angle > 0 ? 334 : 290, 20, 36, radius: 6, fill: .tint, z: -1)
                $0.arrows = [OnboardingArrow(x: 610, y: 320, angle: angle)]
                $0.hold = down ? 0.9 : 0.6
                $0.motion = .spring(duration: 0.38, bounce: 0.1)
            }
        }
        // The rear button goes back, the front one forward.
        return [
            buttons(page: 1, arrow: 90, down: false), buttons(page: 0, arrow: 90, down: true),
            buttons(page: 0, arrow: -90, down: false), buttons(page: 1, arrow: -90, down: true),
        ]
    }()

    private static func rewritely(words: [String]) -> [OnboardingFrame] {
        let typed = "can u send teh file", trigger = words.first ?? ";;fix"
        func field(_ text: String, uses: Bool = false, hold: Double) -> OnboardingFrame {
            tryRewritely(words: words).with {
                $0.a = OnboardingTile(486, 226, 418, 104, radius: 18, content: .text(text))
                $0.c.fill = uses ? .tint : .dim
                $0.b.rect = $0.b.rect.offsetBy(dx: 0, dy: -72)
                $0.c.rect = $0.c.rect.offsetBy(dx: 0, dy: -72)
                $0.motion = .easeOut(duration: 0.12)
                $0.hold = hold
            }
        }
        let typing = (1...trigger.count).map {
            field(typed + " " + trigger.prefix($0), uses: $0 == trigger.count, hold: 0.11)
        }
        return [field(typed, hold: 1)] + typing
            + [field(typed + " " + trigger, uses: true, hold: 0.9),
               field("Can you send the file?", uses: true, hold: 2.2)]
    }

    // MARK: - Finder

    private static let cutPaste: [OnboardingFrame] = {
        func keys(_ letter: String, _ down: Bool) -> [OnboardingKey] {
            [OnboardingKey(label: "⌘", isDown: down), OnboardingKey(label: letter, isDown: down)]
        }
        let start = OnboardingFrame(
            a: OnboardingTile(486, 130, 200, 256, fill: .dim, content: .window),
            b: OnboardingTile(704, 130, 200, 256, fill: .dim, content: .window),
            c: OnboardingTile(552, 222, 68, 86, radius: 10, z: 2, content: .symbol("doc.text")),
            keys: keys("X", false), hold: 1)
        let cut = start.with {
            $0.c.opacity = 0.4
            $0.keys = keys("X", true)
            $0.motion = .easeOut(duration: 0.15)
            $0.hold = 0.35
        }
        let moved = cut.with {
            $0.c = OnboardingTile(770, 222, 68, 86, radius: 10, fill: .tint, z: 2, content: .symbol("doc.text"))
            $0.keys = keys("V", true)
            $0.motion = .spring(duration: 0.55, bounce: 0.2)
            $0.hold = 0.35
        }
        return [
            start, cut,
            cut.with { $0.keys = keys("X", false); $0.hold = 0.5 },
            cut.with { $0.keys = keys("V", false); $0.hold = 0.5 },
            moved,
            moved.with { $0.keys = keys("V", false); $0.hold = 1.8 },
        ]
    }()

    private static let peek: [OnboardingFrame] = {
        let closed = OnboardingFrame(
            a: OnboardingTile(640, 210, 110, 84, radius: 14, opacity: 0, content: .list),
            b: OnboardingTile(634, 306, 122, 32, radius: 9, fill: .dim, z: 1, content: .label("Invoices")),
            c: OnboardingTile(640, 204, 110, 88, radius: 16, fill: .tint, z: 2, content: .symbol("folder.fill")),
            keys: [OnboardingKey(label: "space")], hold: 1)
        let open = closed.with {
            $0.a = OnboardingTile(520, 96, 350, 318, radius: 18, content: .list)
            $0.b = OnboardingTile(580, 115, 108, 32, radius: 9, fill: .dim, z: 1, content: .label("Invoices"))
            $0.c = OnboardingTile(536, 113, 38, 36, radius: 10, fill: .tint, z: 2, content: .symbol("folder.fill"))
            $0.keys = [OnboardingKey(label: "space", isDown: true)]
            $0.motion = .spring(duration: 0.5, bounce: 0.12)
            $0.hold = 0.3
        }
        return [closed, open, open.with { $0.keys = closed.keys; $0.hold = 2.4 }]
    }()

    // MARK: - System

    private static let colorTemperature: [OnboardingFrame] = {
        let day = OnboardingFrame(
            a: OnboardingTile(520, 226, 350, 216, radius: 18, fill: .warm, z: 1, content: .window),
            b: OnboardingTile(420, 452, 560, 210, radius: 0, fill: .dim, z: 2),
            c: OnboardingTile(772, 72, 108, 108, radius: 54, fill: .tint), hold: 1)
        let night = day.with {
            $0.c.rect.origin = CGPoint(x: 836, y: 408)
            $0.warmth = 1
            $0.motion = .easeInOut(duration: 2.2)
            $0.hold = 4
        }
        return [day, night]
    }()

    static let soundRowHeight: CGFloat = 68
    static let soundRowGap: CGFloat = 10

    static func soundRow(_ index: Int, of count: Int) -> CGRect {
        let step = soundRowHeight + soundRowGap
        let top = 326 - (CGFloat(count) * step - soundRowGap) / 2
        return CGRect(x: 486, y: top + CGFloat(index) * step, width: 418, height: soundRowHeight)
    }

    private static func sound(count: Int, isOn: Bool) -> OnboardingFrame {
        func row(_ index: Int) -> OnboardingTile {
            let rect = soundRow(min(index, max(count, 1) - 1), of: max(count, 1))
            return OnboardingTile(rect.minX, rect.minY, rect.width, rect.height,
                                  fill: isOn && index == 0 ? .paper : .dim, opacity: index < count ? 1 : 0)
        }
        return OnboardingFrame(a: row(0), b: row(1), c: row(2))
    }

    // MARK: - The last pages

    /// The list in System Settings, with the row to look for.
    private static func access(isGranted: Bool) -> OnboardingFrame {
        OnboardingFrame(
            a: OnboardingTile(512, 286, 366, 76, radius: 14, fill: isGranted ? .paper : .faint, z: 1, content: .appRow),
            b: OnboardingTile(490, 176, 410, 288, radius: 22, fill: .dim),
            c: OnboardingTile(806, 309, 52, 30, radius: 15, fill: isGranted ? .tint : .dim, z: 2,
                              content: .knob(isOn: isGranted)))
    }

    /// The same since macOS 27.3: the list has no switches. The "+" below it
    /// adds the app, so that is what stands out until the app is there.
    private static func addedAccess(isGranted: Bool) -> OnboardingFrame {
        OnboardingFrame(
            a: OnboardingTile(512, 286, 366, 76, radius: 14, fill: isGranted ? .paper : .faint,
                              opacity: isGranted ? 1 : 0.45, z: 1, content: .appRow),
            b: OnboardingTile(490, 176, 410, 288, radius: 22, fill: .dim),
            c: isGranted
                ? OnboardingTile(826, 308, 32, 32, radius: 16, fill: .tint, z: 2, content: .symbol("checkmark"))
                : OnboardingTile(512, 408, 32, 32, radius: 9, fill: .paper, z: 2, content: .symbol("plus")))
    }

    private static func trySwitcher(selected: Int?) -> OnboardingFrame {
        func tile(_ index: Int) -> OnboardingTile {
            OnboardingTile(494 + CGFloat(index) * 138, 150, 126, 96, radius: 12,
                           fill: selected == index ? .tint : selected == nil ? .dim : .paper, content: .window)
        }
        return OnboardingFrame(a: tile(0), b: tile(1), c: tile(2)).with { $0.motion = .easeOut(duration: 0.14) }
    }

    /// The field is real; the tile is its background.
    private static func tryRewritely(words: [String]) -> OnboardingFrame {
        let first = words.first ?? ";;fix", second = words.dropFirst().first
        let width = { (word: String) in CGFloat(word.count) * 9.5 + 36 }
        return OnboardingFrame(
            a: OnboardingTile(486, 220, 418, 180, radius: 18),
            b: OnboardingTile(486 + width(first) + 10, 420, width(second ?? ""), 40, radius: 20, fill: .dim,
                              opacity: second == nil ? 0 : 1, content: .label(second ?? "")),
            c: OnboardingTile(486, 420, width(first), 40, radius: 20, fill: .tint, content: .label(first)))
    }
}

/// Plays a scene, one frame after the other, and then rests on the last, so
/// that a page left open costs nothing.
@MainActor
final class OnboardingPlayer: ObservableObject {
    @Published private(set) var frame = OnboardingScene.welcome.frames[0]
    private var hasStarted = false

    /// Returns when the scene has come to its end, or was replaced.
    func play(_ scene: OnboardingScene, rounds: Int) async {
        defer { hasStarted = true }
        guard !onboardingReducesMotion else {
            frame = scene.still
            return
        }
        let frames = scene.frames
        for round in 0..<rounds {
            for (index, next) in frames.enumerated() {
                // The way into a scene is the same calm move for all of them.
                let opens = round == 0 && index == 0
                withAnimation(opens ? (hasStarted ? .spring(duration: 0.7, bounce: 0.14) : nil) : next.motion) {
                    frame = next
                }
                if frames.count == 1 { return }
                try? await Task.sleep(for: .seconds(next.hold + (opens ? 0.5 : 0)))
                if Task.isCancelled { return }
            }
        }
    }
}
