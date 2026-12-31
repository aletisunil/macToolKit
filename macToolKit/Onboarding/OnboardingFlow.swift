import AppKit
import Combine
import ServiceManagement

/// The state and the actions behind the setup. Every choice is applied for
/// real as the user makes it, so a tool can be felt at once, and quitting at
/// any point keeps what was already done.
@MainActor
final class OnboardingFlow: ObservableObject {
    enum SwitchPhase {
        /// Nothing pressed yet.
        case waiting
        /// The switcher is up.
        case open
        /// Let go on this window, or cancelled.
        case stayed
        /// Another window is in front; the way back is still to come.
        case away
        case done
    }

    enum RewritePhase { case waiting, working, done, failed }

    @Published private(set) var step: OnboardingStep
    /// The tool the stage is showing.
    @Published private(set) var shownTool: OnboardingTool = .windowSwitcher
    /// A page shows its tools one after the other, until the user points at
    /// one or turns one on.
    @Published private(set) var isTouring = false

    @Published private(set) var hasAccess: Bool
    @Published private(set) var hasLimitedAccess: Bool
    @Published private(set) var askedForAccess = false

    @Published private(set) var switchPhase: SwitchPhase = .waiting
    @Published private(set) var isHoldKeyDown = false
    @Published private(set) var isCycleKeyDown = false

    @Published private(set) var rewritePhase: RewritePhase = .waiting
    @Published var draft = OnboardingFlow.draftExample

    @Published private(set) var opensAtLogin = SMAppService.mainApp.status == .enabled

    /// Why Rewritely cannot run on this Mac, or nil.
    @Published private(set) var rewritelyProblem = RewriteEngine.availabilityDescription()

    let appState: AppState
    /// Opened again by someone who has been through it.
    let isReplay: Bool
    private var isWindowKey = false
    /// The user has read which tools wait for Accessibility.
    private var hasExplainedAccess = false
    private let onFinish: () -> Void
    private let permissions = PermissionMonitor.shared
    private let defaults = UserDefaults.standard
    private var cancellables = Set<AnyCancellable>()
    private var keyMonitor: Any?
    private var lookTask: Task<Void, Never>?
    private var stayedTask: Task<Void, Never>?
    private var cycleKeyTask: Task<Void, Never>?

    static let draftExample = "can u send teh file before freinday"

    init(appState: AppState, onFinish: @escaping () -> Void) {
        self.appState = appState
        self.onFinish = onFinish
        isReplay = appState.hasCompletedOnboarding
        step = isReplay ? .welcome : defaults[.onboardingStep]
        hasAccess = permissions.accessibility && !permissions.accessibilityLimited
        hasLimitedAccess = permissions.accessibilityLimited
        observe()
        stepChanged()
    }

    private func observe() {
        // What the pages show lives in the app's own objects.
        let sources: [ObservableObjectPublisher] = [
            appState.objectWillChange, appState.colorTemperature.objectWillChange,
            appState.scrollTap.objectWillChange, appState.audioPriority.objectWillChange,
            appState.audioPriority.outputs.objectWillChange, permissions.objectWillChange,
            appState.rewritely.triggers.objectWillChange,
        ]
        for source in sources {
            source.sink { [weak self] in self?.objectWillChange.send() }.store(in: &cancellables)
        }

        permissions.beginWatching()
        permissions.$accessibility.combineLatest(permissions.$accessibilityLimited)
            .sink { [weak self] granted, limited in self?.accessChanged(granted: granted, limited: limited) }
            .store(in: &cancellables)

        let switcher = appState.windowSwitcher
        switcher.$shown.removeDuplicates().dropFirst()
            .sink { [weak self] shown in self?.switcherChanged(isShown: shown) }
            .store(in: &cancellables)
        switcher.$selection.dropFirst()
            .sink { [weak self] _ in self?.cycleKeyPressed() }
            .store(in: &cancellables)
        NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)
            .sink { [weak self] _ in MainActor.assumeIsolated { self?.isHoldKeyDown = false } }
            .store(in: &cancellables)
        NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
            .sink { [weak self] _ in MainActor.assumeIsolated { self?.refreshRewritelyProblem() } }
            .store(in: &cancellables)
        appState.rewritely.$rewrite.dropFirst()
            .sink { [weak self] state in self?.rewriteChanged(state) }
            .store(in: &cancellables)
    }

    /// The window is gone.
    func leave() {
        cancellables.removeAll()
        lookTask?.cancel()
        stayedTask?.cancel()
        cycleKeyTask?.cancel()
        permissions.endWatching()
        watchHoldKey(false)
    }

    // MARK: - Moving between pages

    /// Pages with nothing to say for the choices made so far are left out.
    private func isNeeded(_ step: OnboardingStep) -> Bool {
        switch step {
        case .access: !toolsNeedingAccess.isEmpty && !hasAccess
        case .trySwitcher: isOn(.windowSwitcher) && permissions.accessibility
        case .tryRewritely: isOn(.rewritely) && permissions.accessibility && rewritelyProblem == nil
            && triggerWord != nil
        default: true
        }
    }

    func goForward() {
        let all = OnboardingStep.allCases
        guard let index = all.firstIndex(of: step),
              let next = all[(index + 1)...].first(where: isNeeded) else { return }
        go(to: next)
    }

    func goBack() {
        let all = OnboardingStep.allCases
        guard let index = all.firstIndex(of: step),
              let previous = all[..<index].last(where: isNeeded) else { return }
        go(to: previous)
    }

    private func go(to newStep: OnboardingStep) {
        withOnboardingMotion(.easeOut(duration: 0.35)) { step = newStep }
        stepChanged()
    }

    private func stepChanged() {
        if !isReplay { defaults[.onboardingStep] = step }
        permissions.refresh()
        refreshRewritelyProblem()
        if step == .access || step == .done { hasExplainedAccess = true }
        lookTask?.cancel()
        // The switcher is suggested: it adds a shortcut nobody uses yet, and
        // changes nothing else. Every other tool changes something familiar,
        // so it is left to the user.
        if step == .windows, !isReplay,
           defaults.object(forKey: DefaultsKey<Bool>.windowSwitcherEnabled.name) == nil {
            appState.windowSwitcherEnabled = true
        }
        isTouring = step.tools.count > 1
        if let first = step.tools.first { shownTool = first }
        if step == .system { appState.audioPriority.refreshSnapshot() }
        if step == .trySwitcher { switchPhase = .waiting }
        if step == .tryRewritely {
            rewritePhase = .waiting
            draft = Self.draftExample
        }
        watchHoldKey(step == .trySwitcher)
    }

    func finish() { onFinish() }

    // MARK: - Tools

    func isOn(_ tool: OnboardingTool) -> Bool {
        tool.isOn.map { appState[keyPath: $0] } ?? true
    }

    func set(_ tool: OnboardingTool, on: Bool) {
        guard let isOn = tool.isOn, appState[keyPath: isOn] != on else { return }
        lookTask?.cancel()
        isTouring = false
        shownTool = tool
        if on {
            if tool == .audioPriority { appState.audioPriority.rankConnectedDevicesIfEmpty() }
            // Someone new gets the warm light in the evening, not at noon.
            if tool == .colorTemperature, !isReplay,
               defaults.object(forKey: DefaultsKey<ColorTemperatureMode>.colorTempMode.name) == nil {
                appState.colorTemperature.mode = .auto
            }
        }
        appState[keyPath: isOn] = on
        if on, tool == .colorTemperature { appState.colorTemperature.preview() }
    }

    /// The pointer is over a tool: shows it, once the pointer has settled.
    func look(at tool: OnboardingTool) {
        lookTask?.cancel()
        guard tool != shownTool else { return }
        lookTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(140))
            guard let self, !Task.isCancelled, self.step.tools.contains(tool) else { return }
            self.isTouring = false
            self.shownTool = tool
        }
    }

    /// The stage has shown the tool: on to the next one of the page.
    func showNextTool() {
        guard isTouring, let index = step.tools.firstIndex(of: shownTool) else { return }
        guard index + 1 < step.tools.count else {
            isTouring = false
            return
        }
        shownTool = step.tools[index + 1]
    }

    var toolsNeedingAccess: [OnboardingTool] {
        OnboardingTool.allCases.filter { $0.needsAccessibility && isOn($0) }
    }

    /// Tools are on that wait for Accessibility, and no page has said so yet.
    var leavesAccessUnexplained: Bool {
        !hasExplainedAccess && !hasAccess && !toolsNeedingAccess.isEmpty
    }

    // MARK: - Sound

    /// What is plugged in, in the order of the ranking.
    var outputs: [LiveAudioDevice] {
        let audio = appState.audioPriority
        let live = audio.snapshot.devices(for: .output)
        let ranked = audio.outputs.entries.compactMap { entry in live.first { $0.uid == entry.uid } }
        guard ranked.isEmpty else { return ranked }
        let inUse = audio.snapshot.defaultOutputUID
        return live.filter { $0.uid == inUse }
            + live.filter { $0.uid != inUse && ![.virtual, .aggregate].contains($0.transport) }
    }

    func putFirst(_ device: LiveAudioDevice) {
        let store = appState.audioPriority.outputs
        guard isOn(.audioPriority), let index = store.entries.firstIndex(where: { $0.uid == device.uid })
        else { return }
        var entries = store.entries
        entries.insert(entries.remove(at: index), at: 0)
        withOnboardingMotion(.spring(duration: 0.45, bounce: 0.15)) { store.entries = entries }
    }

    // MARK: - Accessibility

    func openAccessibilitySettings() {
        askedForAccess = true
        // Asking also puts macToolKit in the list, or behind its "+" button,
        // so the user finds it there.
        Permissions.requestAccessibility()
        Permissions.openAccessibilitySettings()
    }

    private func accessChanged(granted: Bool, limited: Bool) {
        let full = granted && !limited
        let isNew = full && !hasAccess
        if hasLimitedAccess != limited { hasLimitedAccess = limited }
        guard hasAccess != full else { return }
        withOnboardingMotion(.easeOut(duration: 0.35)) { hasAccess = full }
        // Back from System Settings, without having to look for the window.
        if isNew, askedForAccess, step == .access { OnboardingWindowController.shared.comeForward() }
    }

    func showWindowPreviews() {
        Permissions.requestScreenRecording()
        Permissions.openScreenRecordingSettings()
    }

    // MARK: - Trying the switcher

    /// The shortcut as it is set, which someone who replays may have changed.
    var shortcut: ShortcutSlot { appState.windowSwitcher.shortcuts.slots.first ?? ShortcutSlot() }

    /// The hold key moves on screen with the real one. The cycle key never
    /// gets here - the switcher keeps it - so that one follows the switcher.
    private func watchHoldKey(_ watch: Bool) {
        if watch, keyMonitor == nil {
            keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    let flags = CGEventFlags(rawValue: UInt64(event.modifierFlags.rawValue))
                    self.isHoldKeyDown = flags.contains(self.shortcut.holdModifier.cgFlag)
                }
                return event
            }
        } else if !watch, let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
            isHoldKeyDown = false
        }
    }

    private func cycleKeyPressed() {
        guard step == .trySwitcher else { return }
        isCycleKeyDown = true
        cycleKeyTask?.cancel()
        cycleKeyTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(160))
            guard !Task.isCancelled else { return }
            self?.isCycleKeyDown = false
        }
    }

    private func switcherChanged(isShown: Bool) {
        guard step == .trySwitcher else { return }
        stayedTask?.cancel()
        if isShown {
            cycleKeyPressed()
            if isWindowKey, switchPhase != .done { switchPhase = .open }
            return
        }
        guard switchPhase == .open else { return }
        // Another window takes a moment to come to the front.
        stayedTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(900))
            guard let self, !Task.isCancelled, self.switchPhase == .open else { return }
            self.switchPhase = self.isWindowKey ? .stayed : .away
        }
    }

    /// Follows the window, not the app: the switcher also goes to
    /// macToolKit's own Settings window. With VoiceOver support on, the open
    /// switcher takes the key state itself, which is no switch yet.
    func windowChanged(isKey: Bool) {
        isWindowKey = isKey
        guard step == .trySwitcher else { return }
        if !isKey, switchPhase == .open, !appState.windowSwitcher.shown {
            stayedTask?.cancel()
            switchPhase = .away
        } else if isKey, switchPhase == .away {
            withOnboardingMotion(.easeOut(duration: 0.35)) { switchPhase = .done }
        }
    }

    // MARK: - Trying Rewritely

    /// Nil when the user has removed every trigger.
    var triggerWord: String? { appState.rewritely.triggers.triggers.first?.word }

    /// It can change while the setup is open: the user turns Apple
    /// Intelligence on, or its model has arrived.
    private func refreshRewritelyProblem() {
        let problem = RewriteEngine.availabilityDescription()
        if rewritelyProblem != problem { rewritelyProblem = problem }
    }

    private func rewriteChanged(_ state: RewritelyController.RewriteState) {
        guard step == .tryRewritely else { return }
        switch state {
        case .idle:
            break
        case .working:
            // Not one in another app, while this page is open.
            if isWindowKey { rewritePhase = .working }
        case .done, .failed:
            guard rewritePhase == .working else { return }
            withOnboardingMotion(.easeOut(duration: 0.35)) { rewritePhase = state == .done ? .done : .failed }
        }
    }

    // MARK: - Last page

    func setOpensAtLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            NSSound.beep()
        }
        opensAtLogin = SMAppService.mainApp.status == .enabled
    }
}
