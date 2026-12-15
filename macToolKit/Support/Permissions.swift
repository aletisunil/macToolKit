import AppKit
import ApplicationServices
import SwiftUI

@MainActor
enum Permissions {
    static var accessibilityGranted: Bool {
        AXIsProcessTrusted()
    }

    /// Shows the system prompt that offers to open Accessibility settings.
    static func requestAccessibility() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        AXIsProcessTrustedWithOptions(options)
    }

    /// Screen Recording is optional: without it the window switcher shows
    /// app icons instead of window previews.
    static var screenRecordingGranted: Bool {
        CGPreflightScreenCaptureAccess()
    }

    /// Shows the system prompt once per launch; afterwards the user has to
    /// flip the toggle in System Settings.
    static func requestScreenRecording() {
        CGRequestScreenCaptureAccess()
    }

    static func openScreenRecordingSettings() {
        let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!
        NSWorkspace.shared.open(url)
    }

    static func openAccessibilitySettings() {
        let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
        NSWorkspace.shared.open(url)
    }

    static func openExtensionsSettings() {
        let url = URL(string: "x-apple.systempreferences:com.apple.ExtensionsPreferences")!
        NSWorkspace.shared.open(url)
    }
}

/// Accessibility and Screen Recording, checked in one place. macOS sends no
/// notification when either is granted, so this polls - but only while
/// something needs to know: a feature waiting for Accessibility, or a window
/// that shows the state. Otherwise no timer runs.
@MainActor
final class PermissionMonitor: ObservableObject {
    static let shared = PermissionMonitor()

    @Published private(set) var accessibility = Permissions.accessibilityGranted
    @Published private(set) var screenRecording = Permissions.screenRecordingGranted

    /// A feature waiting for Accessibility. Cancel it to stop waiting.
    final class Wait {
        fileprivate let granted: @MainActor () -> Void
        fileprivate weak var monitor: PermissionMonitor?

        fileprivate init(granted: @escaping @MainActor () -> Void, monitor: PermissionMonitor) {
            self.granted = granted
            self.monitor = monitor
        }

        @MainActor func cancel() {
            monitor?.waits.removeAll { $0 === self }
            monitor?.updateTimer()
        }
    }

    private var waits: [Wait] = []
    private var watchers = 0
    private var timer: Timer?

    private init() {
        // Coming back from System Settings is when a grant most often lands.
        NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated { PermissionMonitor.shared.refresh() }
        }
    }

    /// Runs `granted` once, as soon as Accessibility is granted. Polls rather
    /// than calling `Permissions.requestAccessibility()` again, which would
    /// show the prompt each time.
    func whenAccessibilityGranted(_ granted: @escaping @MainActor () -> Void) -> Wait {
        let wait = Wait(granted: granted, monitor: self)
        waits.append(wait)
        refresh()
        return wait
    }

    /// A view that shows permission state is on screen; pair with
    /// `endWatching()`. Use the `watchesPermissions()` modifier.
    func beginWatching() {
        watchers += 1
        refresh()
    }

    func endWatching() {
        watchers = max(0, watchers - 1)
        updateTimer()
    }

    func refresh() {
        let accessibility = Permissions.accessibilityGranted
        let screenRecording = Permissions.screenRecordingGranted
        if self.accessibility != accessibility { self.accessibility = accessibility }
        if self.screenRecording != screenRecording { self.screenRecording = screenRecording }
        if accessibility, !waits.isEmpty {
            let ready = waits
            waits.removeAll()
            ready.forEach { $0.granted() }
        }
        updateTimer()
    }

    fileprivate func updateTimer() {
        let needed = !waits.isEmpty || watchers > 0
        if needed, timer == nil {
            timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { _ in
                MainActor.assumeIsolated { PermissionMonitor.shared.refresh() }
            }
        } else if !needed, let timer {
            timer.invalidate()
            self.timer = nil
        }
    }
}

extension View {
    /// Keeps `PermissionMonitor.shared` current while this view is on screen.
    func watchesPermissions() -> some View {
        onAppear { PermissionMonitor.shared.beginWatching() }
            .onDisappear { PermissionMonitor.shared.endWatching() }
    }
}
