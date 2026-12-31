import AppKit
import SwiftUI

/// Colors of the setup. The page is the app's own window color, cream or
/// dark. The stage is the slate of the app icon, and its tiles are the icon's.
enum OnboardingPalette {
    static let text = dynamic("onboardingText", light: 0x22232A, dark: 0xF4F4F2)
    static let softText = dynamic("onboardingSoftText", light: 0x5E5B55, dark: 0xB4B4B1)
    static let card = dynamic("onboardingCard", light: 0xFDFBF5, dark: 0x292A2D)
    static let border = dynamic("onboardingBorder", light: 0xD9D1C1, dark: 0x424347)
    static let selectedBorder = dynamic("onboardingSelectedBorder", light: 0x414858, dark: 0xB9C1D3)
    static let problem = dynamic("onboardingProblem", light: 0xA6362B, dark: 0xFF8B80)
    /// The tiles while they stand on the page instead of the stage.
    static let ink = dynamic("onboardingInk", light: 0x343B4B, dark: 0xF2F0EA)
    static let button = dynamic("onboardingButton", light: 0x343B4B, dark: 0xF2F0EA)
    static let buttonText = dynamic("onboardingButtonText", light: 0xFFFFFF, dark: 0x262A34)

    // The stage looks the same in light and dark, like the icon.
    static let slateTop = fixed(0x414858)
    static let slateBottom = fixed(0x2B303D)
    static let paper = fixed(0xF4F1EA)
    static let paperText = fixed(0x2A2F3B)
    static let paperLine = fixed(0xCFCABD)
    static let dim = fixed(0x596174)
    static let faint = fixed(0x7F889C)

    static let indigo = fixed(0x6C6AE8)
    static let green = fixed(0x3DA564)
    static let teal = fixed(0x2A9FA3)
    static let purple = fixed(0x9F5FD6)
    static let blue = fixed(0x3F83EA)
    static let orange = fixed(0xEE8A2B)
    static let steel = fixed(0x7684A3)

    private static func fixed(_ hex: Int) -> Color { Color(nsColor: color(hex)) }

    private static func dynamic(_ name: String, light: Int, dark: Int) -> Color {
        Color(nsColor: NSColor(name: name) { appearance in
            color(appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light)
        })
    }

    private static func color(_ hex: Int) -> NSColor {
        NSColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255,
                green: CGFloat(hex >> 8 & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255,
                alpha: 1)
    }
}

extension Font {
    /// New York, the system serif.
    static func onboardingSerif(_ size: CGFloat) -> Font { .system(size: size, design: .serif) }
}

@MainActor
var onboardingReducesMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

/// `withAnimation`, or no animation at all with Reduce Motion.
@MainActor
func withOnboardingMotion(_ animation: Animation, _ change: () -> Void) {
    withAnimation(onboardingReducesMotion ? nil : animation, change)
}

struct OnboardingPrimaryButtonStyle: ButtonStyle {
    var isLarge = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: isLarge ? 16 : 14, weight: .semibold))
            .foregroundStyle(OnboardingPalette.buttonText)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, isLarge ? 24 : 18)
            .frame(height: isLarge ? 48 : 40)
            .background(
                RoundedRectangle(cornerRadius: isLarge ? 12 : 10, style: .continuous)
                    .fill(OnboardingPalette.button)
            )
            .opacity(!isEnabled ? 0.45 : configuration.isPressed ? 0.8 : 1)
            .contentShape(Rectangle())
    }
}

struct OnboardingQuietButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14))
            .foregroundStyle(OnboardingPalette.softText)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 12)
            .frame(height: 40)
            .opacity(configuration.isPressed ? 0.6 : 1)
            .contentShape(Rectangle())
    }
}

/// Fades a page's content in from slightly below. With Reduce Motion it is
/// simply there.
private struct OnboardingRise: ViewModifier {
    let delay: Double
    let blur: CGFloat
    @State private var isShown = onboardingReducesMotion

    func body(content: Content) -> some View {
        content
            .opacity(isShown ? 1 : 0)
            .offset(y: isShown ? 0 : 14)
            .blur(radius: isShown ? 0 : blur)
            .onAppear {
                guard !isShown else { return }
                withAnimation(.timingCurve(0.2, 0.7, 0.2, 1, duration: blur > 0 ? 1 : 0.6).delay(delay)) {
                    isShown = true
                }
            }
    }
}

extension View {
    func onboardingRise(delay: Double = 0.18, blur: CGFloat = 0) -> some View {
        modifier(OnboardingRise(delay: delay, blur: blur))
    }
}
