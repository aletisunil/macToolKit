import SwiftUI

/// Centered About layout: glowing app icon, name + version, then eyebrow
/// sections (Powered by / Feedback & Support / Getting started) and a
/// copyright footer pinned at the bottom.
struct AboutPane: View {
    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 28)

            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 88, height: 88)
                .shadow(color: Color.accentColor.opacity(0.45), radius: 22)

            Text("macToolKit")
                .font(.system(size: 26, weight: .bold))
                .padding(.top, 14)
            Text("Version \(Bundle.main.shortVersion)")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .padding(.top, 3)

            Text("A small toolbox for your Mac")
                .font(.body)
                .foregroundStyle(.secondary)
                .padding(.top, 22)

            AboutSection("Tools") {
                // One line per sidebar group, so no line breaks mid-list.
                VStack(spacing: 3) {
                    Text("Window Switcher · Quit on Close · Maximize Windows")
                    Text("Scroll Reverser · Side Buttons · Rewritely · Peek · Cut & Paste")
                    Text("Color Temperature · Audio Priority")
                }
                .font(.footnote)
            }

            Spacer(minLength: 28)

            Text("© 2026 Sunil Aleti")
                .font(.footnote)
                .foregroundStyle(.tertiary)
                .padding(.bottom, 8)
        }
        .frame(maxWidth: .infinity, minHeight: 440)
    }
}

private struct AboutSection<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(spacing: 7) {
            Text(title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
            content
        }
        .padding(.top, 20)
    }
}
