import Foundation

// Every setting the app keeps in its standard defaults, each with its type
// and default value in one place. Read and write them through the typed
// subscript - `defaults[.showInDock]` - never with a bare string key: a typo
// in a key, or a default given differently in two places, fails silently.
//
// The key names are the app's stored data and the E2E scripts write them
// with `defaults write`, so a name never changes.
//
// Peek's settings are separate: they live in the app-group suite the Quick
// Look extension reads (PeekPreferences).

/// A setting: its defaults key and the value it has until the user sets one.
struct DefaultsKey<Value: DefaultsValue> {
    let name: String
    let defaultValue: Value

    init(_ name: String, default defaultValue: Value) {
        self.name = name
        self.defaultValue = defaultValue
    }
}

extension UserDefaults {
    subscript<Value>(key: DefaultsKey<Value>) -> Value {
        get { Value.read(from: self, key: key.name) ?? key.defaultValue }
        set { newValue.write(to: self, key: key.name) }
    }
}

// MARK: Value types

/// A type a `DefaultsKey` can hold. `read` returns nil when nothing usable
/// is stored, and the key's default applies.
protocol DefaultsValue {
    static func read(from defaults: UserDefaults, key: String) -> Self?
    func write(to defaults: UserDefaults, key: String)
}

// The typed getters also accept a value stored as a string, the way a bare
// `defaults write <domain> <key> 1.5` stores it.

extension Bool: DefaultsValue {
    static func read(from defaults: UserDefaults, key: String) -> Bool? {
        defaults.object(forKey: key) == nil ? nil : defaults.bool(forKey: key)
    }
    func write(to defaults: UserDefaults, key: String) { defaults.set(self, forKey: key) }
}

extension Double: DefaultsValue {
    static func read(from defaults: UserDefaults, key: String) -> Double? {
        defaults.object(forKey: key) == nil ? nil : defaults.double(forKey: key)
    }
    func write(to defaults: UserDefaults, key: String) { defaults.set(self, forKey: key) }
}

extension Int: DefaultsValue {
    static func read(from defaults: UserDefaults, key: String) -> Int? {
        defaults.object(forKey: key) == nil ? nil : defaults.integer(forKey: key)
    }
    func write(to defaults: UserDefaults, key: String) { defaults.set(self, forKey: key) }
}

/// A string enum, stored as its raw value. An unknown raw value reads as the
/// default.
protocol StringDefaultsValue: DefaultsValue, RawRepresentable where RawValue == String {}

extension StringDefaultsValue {
    static func read(from defaults: UserDefaults, key: String) -> Self? {
        defaults.string(forKey: key).flatMap(Self.init(rawValue:))
    }
    func write(to defaults: UserDefaults, key: String) { defaults.set(rawValue, forKey: key) }
}

/// A list of records, stored as JSON data. Data that no longer decodes reads
/// as the default.
extension Array: DefaultsValue where Element: Codable {
    static func read(from defaults: UserDefaults, key: String) -> [Element]? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode([Element].self, from: data)
    }
    func write(to defaults: UserDefaults, key: String) {
        if let data = try? JSONEncoder().encode(self) {
            defaults.set(data, forKey: key)
        }
    }
}

extension AppearanceMode: StringDefaultsValue {}
extension OnboardingStep: StringDefaultsValue {}
extension ColorTemperatureMode: StringDefaultsValue {}
extension ScrollSmoothness: StringDefaultsValue {}
extension SwitcherScreenChoice: StringDefaultsValue {}
extension ThumbnailSize: StringDefaultsValue {}
extension SwitcherAlignment: StringDefaultsValue {}
extension SwitcherTheme: StringDefaultsValue {}

// MARK: Keys

// App and feature switches (AppState).
extension DefaultsKey where Value == Bool {
    static var hasCompletedOnboarding: Self { .init("hasCompletedOnboarding", default: false) }
    static var showInDock: Self { .init("showInDock", default: true) }
    static var colorTemperatureEnabled: Self { .init("colorTemperatureEnabled", default: false) }
    static var scrollReverserEnabled: Self { .init("scrollReverserEnabled", default: false) }
    static var smoothScrollingEnabled: Self { .init("smoothScrollingEnabled", default: false) }
    static var rewritelyEnabled: Self { .init("rewritelyEnabled", default: false) }
    static var windowSwitcherEnabled: Self { .init("windowSwitcherEnabled", default: false) }
    static var audioPriorityEnabled: Self { .init("audioPriorityEnabled", default: false) }
    static var quitOnCloseEnabled: Self { .init("quitOnCloseEnabled", default: false) }
    static var maximizeWindowsEnabled: Self { .init("maximizeWindowsEnabled", default: false) }
    static var sideButtonsEnabled: Self { .init("sideButtonsEnabled", default: false) }
    static var finderCutPasteEnabled: Self { .init("finderCutPasteEnabled", default: false) }
}

extension DefaultsKey where Value == OnboardingStep {
    /// The page an unfinished setup continues on.
    static var onboardingStep: Self { .init("onboardingStep", default: .welcome) }
}

extension DefaultsKey where Value == AppearanceMode {
    static var appearanceMode: Self { .init("appearanceMode", default: .system) }
}

// Color Temperature.
extension DefaultsKey where Value == ColorTemperatureMode {
    static var colorTempMode: Self { .init("colorTempMode", default: .manual) }
}
extension DefaultsKey where Value == Double {
    static var colorTempKelvin: Self { .init("colorTempKelvin", default: 3400) }
}
extension DefaultsKey where Value == Bool {
    static var colorTempUseLocation: Self { .init("colorTempUseLocation", default: false) }
}
extension DefaultsKey where Value == Int {
    /// Minutes from midnight, used when there is no location.
    static var colorTempSunrise: Self { .init("colorTempSunrise", default: 7 * 60) }
    static var colorTempSunset: Self { .init("colorTempSunset", default: 19 * 60) }
}

// Scroll Reverser and Smooth Scrolling.
extension DefaultsKey where Value == Bool {
    static var scrollReverseTrackpad: Self { .init("scrollReverseTrackpad", default: true) }
    static var scrollReverseMouse: Self { .init("scrollReverseMouse", default: true) }
    static var scrollReverseVertical: Self { .init("scrollReverseVertical", default: true) }
    static var scrollReverseHorizontal: Self { .init("scrollReverseHorizontal", default: false) }
}
extension DefaultsKey where Value == ScrollSmoothness {
    static var smoothScrollSmoothness: Self { .init("smoothScrollSmoothness", default: .medium) }
}
extension DefaultsKey where Value == Double {
    static var smoothScrollSpeed: Self { .init("smoothScrollSpeed", default: 1) }
}

// Window Switcher.
extension DefaultsKey where Value == Bool {
    static var switcherIncludeMinimized: Self { .init("switcherIncludeMinimized", default: true) }
    static var switcherIncludeHidden: Self { .init("switcherIncludeHidden", default: true) }
    static var switcherIncludeOtherSpaces: Self { .init("switcherIncludeOtherSpaces", default: true) }
    static var switcherIncludeFullscreen: Self { .init("switcherIncludeFullscreen", default: true) }
    static var switcherFadeIn: Self { .init("switcherFadeIn", default: true) }
    static var switcherAssistiveFocus: Self { .init("switcherAssistiveFocus", default: false) }
}
extension DefaultsKey where Value == Double {
    static var switcherShowDelay: Self { .init("switcherShowDelay", default: 0) }
}
extension DefaultsKey where Value == SwitcherScreenChoice {
    static var switcherScreen: Self { .init("switcherScreen", default: .mouse) }
}
extension DefaultsKey where Value == ThumbnailSize {
    static var switcherThumbnailSize: Self { .init("switcherThumbnailSize", default: .medium) }
}
extension DefaultsKey where Value == SwitcherAlignment {
    static var switcherAlignment: Self { .init("switcherAlignment", default: .leading) }
}
extension DefaultsKey where Value == SwitcherTheme {
    static var switcherTheme: Self { .init("switcherTheme", default: .system) }
}
extension DefaultsKey where Value == [ShortcutSlot] {
    /// An empty list reads as one default slot (ShortcutStore).
    static var switcherShortcuts: Self { .init("switcherShortcuts", default: []) }
}
extension DefaultsKey where Value == [SwitcherExclusion] {
    /// Stored under its original name, so lists saved before the rename load.
    static var switcherExclusions: Self { .init("switcherBlacklist", default: []) }
}

// Rewritely.
extension DefaultsKey where Value == [RewriteTrigger] {
    static var rewriteTriggers: Self {
        .init("rewriteTriggers", default: TriggerStore.defaultTriggers)
    }
}

// App lists: exceptions to the mouse and window features (AppListStore).
extension DefaultsKey where Value == [AppRef] {
    static var smoothScrollExceptions: Self { .init("smoothScrollExceptions", default: []) }
    static var quitOnCloseExceptions: Self { .init("quitOnCloseExceptions", default: []) }
    /// Seeded with the apps that handle the side buttons themselves
    /// (SideButtonsController).
    static func sideButtonsExceptions(default apps: [AppRef]) -> Self {
        .init("sideButtonsExceptions", default: apps)
    }
}

// Audio Priority.
extension DefaultsKey where Value == Bool {
    static var audioPriorityAlertSounds: Self { .init("audioPriorityAlertSounds", default: true) }
}
extension DefaultsKey where Value == [AudioDeviceRef] {
    static var audioPriorityOutputs: Self { .init("audioPriorityOutputs", default: []) }
    static var audioPriorityInputs: Self { .init("audioPriorityInputs", default: []) }
}
