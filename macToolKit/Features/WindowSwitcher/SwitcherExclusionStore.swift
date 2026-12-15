import AppKit
import Foundation

/// Per-app switcher exceptions, AltTab-style: hide an app's windows from the
/// list, and/or stop intercepting the trigger while the app is frontmost
/// (essential for VMs and remote desktops that need the real Cmd-Tab).
struct SwitcherExclusion: Codable, Identifiable, Equatable {
    var id: UUID
    var bundleID: String
    var name: String
    /// Don't show this app's windows in the switcher.
    var hideWindows: Bool
    /// Pass the trigger chord through while this app is frontmost.
    var dontIntercept: Bool

    init(id: UUID = UUID(), bundleID: String, name: String,
         hideWindows: Bool = true, dontIntercept: Bool = false) {
        self.id = id
        self.bundleID = bundleID
        self.name = name
        self.hideWindows = hideWindows
        self.dontIntercept = dontIntercept
    }
}

@MainActor
final class SwitcherExclusionStore: ObservableObject {
    @Published var entries: [SwitcherExclusion] {
        didSet { save() }
    }

    init() {
        entries = UserDefaults.standard[.switcherExclusions]
    }

    private func save() {
        UserDefaults.standard[.switcherExclusions] = entries
    }

    var hiddenBundleIDs: Set<String> {
        Set(entries.filter(\.hideWindows).map(\.bundleID))
    }

    var dontInterceptBundleIDs: Set<String> {
        Set(entries.filter(\.dontIntercept).map(\.bundleID))
    }

    func add(bundleID: String, name: String) {
        guard !entries.contains(where: { $0.bundleID == bundleID }) else { return }
        entries.append(SwitcherExclusion(bundleID: bundleID, name: name))
    }
}
