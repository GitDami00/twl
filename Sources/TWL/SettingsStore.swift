import Foundation
import TWLCore

public final class SettingsStore: ObservableObject {
    public static let allowedReminderIntervals = [15, 20, 30, 45]
    public static let allowedReminderBreaks = [1, 2, 3, 5]

    public static let allowedFocusMinutes = [15, 20, 25, 30, 45, 50, 60]
    public static let allowedShortBreakMinutes = [2, 3, 5, 10]
    public static let allowedLongBreakMinutes = [10, 15, 20, 30]
    public static let allowedLongBreakIntervals = [2, 3, 4, 5, 6]
    public static let allowedDailyTargets = [4, 6, 8, 10, 12, 16]

    private enum Keys {
        static let appMode = "appMode"
        static let remindersEnabled = "remindersEnabled"
        static let reminderIntervalMinutes = "reminderIntervalMinutes"
        static let reminderBreakMinutes = "reminderBreakMinutes"
        static let focusMinutes = "focusMinutes"
        static let shortBreakMinutes = "shortBreakMinutes"
        static let longBreakMinutes = "longBreakMinutes"
        static let longBreakInterval = "longBreakInterval"
        static let dailyTarget = "dailyTarget"
        static let dailyTargetEnabled = "dailyTargetEnabled"
        static let autoStartNextPhase = "autoStartNextPhase"
        static let showTimerInMenuBar = "showTimerInMenuBar"
        static let soundEnabled = "soundEnabled"
        static let planAlertsEnabled = "planAlertsEnabled"
        static let startAtLogin = "startAtLogin"
        static let pausedUntilTimestamp = "pausedUntilTimestamp"

        // Legacy keys
        static let legacyIntervalMinutes = "intervalMinutes"
        static let legacyBreakLengthMinutes = "breakLengthMinutes"
    }

    private let defaults: UserDefaults
    public let isTestMode: Bool

    public init(defaults: UserDefaults = .standard, isTestMode: Bool = false) {
        self.defaults = defaults
        self.isTestMode = isTestMode

        defaults.register(defaults: [
            Keys.appMode: AppMode.breakReminder.rawValue,
            Keys.remindersEnabled: true,
            Keys.reminderIntervalMinutes: 20,
            Keys.reminderBreakMinutes: 2,
            Keys.focusMinutes: 25,
            Keys.shortBreakMinutes: 5,
            Keys.longBreakMinutes: 15,
            Keys.longBreakInterval: 4,
            Keys.dailyTarget: 8,
            Keys.dailyTargetEnabled: false,
            Keys.autoStartNextPhase: true,
            Keys.showTimerInMenuBar: true,
            Keys.soundEnabled: true,
            Keys.planAlertsEnabled: true,
            Keys.startAtLogin: true
        ])
        if !isTestMode && defaults == .standard { importBreakReminderSettingsOnce() }
    }

    /// TWL has a new bundle id, so its settings start empty. On first run, copy (never move)
    /// what he had set in BreakReminder. That app was Pomodoro only, so no saved mode means Pomodoro.
    private func importBreakReminderSettingsOnce() {
        let marker = "importedFromBreakReminder"
        guard !defaults.bool(forKey: marker),
              // persistentDomain holds only what was saved; dictionaryRepresentation would mix in
              // this app's registered defaults (e.g. appMode = reminder) and copy them as his settings.
              let legacy = UserDefaults.standard.persistentDomain(forName: "com.damiano.break-overlay") else { return }
        let keys = [Keys.appMode, Keys.remindersEnabled, Keys.reminderIntervalMinutes, Keys.reminderBreakMinutes,
                    Keys.focusMinutes, Keys.shortBreakMinutes, Keys.longBreakMinutes, Keys.longBreakInterval,
                    Keys.dailyTarget, Keys.autoStartNextPhase, Keys.showTimerInMenuBar, Keys.soundEnabled, Keys.startAtLogin]
        var copied = false
        for key in keys {
            if let value = legacy[key] { defaults.set(value, forKey: key); copied = true }
        }
        if copied && legacy[Keys.appMode] == nil { defaults.set(AppMode.pomodoro.rawValue, forKey: Keys.appMode) }
        defaults.set(true, forKey: marker)
    }

    public var appMode: AppMode {
        get {
            guard let raw = defaults.string(forKey: Keys.appMode),
                  let mode = AppMode(rawValue: raw) else {
                return .breakReminder
            }
            return mode
        }
        set {
            defaults.set(newValue.rawValue, forKey: Keys.appMode)
            objectWillChange.send()
        }
    }

    /// Banner when a block of today's Piano ends or the next starts (19 nov). On by default.
    public var planAlertsEnabled: Bool {
        get { defaults.bool(forKey: Keys.planAlertsEnabled) }
        set {
            defaults.set(newValue, forKey: Keys.planAlertsEnabled)
            objectWillChange.send()
        }
    }

    public var remindersEnabled: Bool {
        get { defaults.bool(forKey: Keys.remindersEnabled) }
        set {
            defaults.set(newValue, forKey: Keys.remindersEnabled)
            objectWillChange.send()
        }
    }

    public var reminderIntervalMinutes: Int {
        get {
            let val = defaults.integer(forKey: Keys.reminderIntervalMinutes)
            return val > 0 ? val : 20
        }
        set {
            guard !isTestMode else { return }
            defaults.set(newValue, forKey: Keys.reminderIntervalMinutes)
            objectWillChange.send()
        }
    }

    public var reminderBreakMinutes: Int {
        get {
            let val = defaults.integer(forKey: Keys.reminderBreakMinutes)
            return val > 0 ? val : 2
        }
        set {
            guard !isTestMode else { return }
            defaults.set(newValue, forKey: Keys.reminderBreakMinutes)
            objectWillChange.send()
        }
    }

    public var focusMinutes: Int {
        get {
            let val = defaults.integer(forKey: Keys.focusMinutes)
            return val > 0 ? val : 25
        }
        set {
            guard !isTestMode else { return }
            defaults.set(newValue, forKey: Keys.focusMinutes)
            objectWillChange.send()
        }
    }

    public var shortBreakMinutes: Int {
        get {
            let val = defaults.integer(forKey: Keys.shortBreakMinutes)
            return val > 0 ? val : 5
        }
        set {
            guard !isTestMode else { return }
            defaults.set(newValue, forKey: Keys.shortBreakMinutes)
            objectWillChange.send()
        }
    }

    public var longBreakMinutes: Int {
        get {
            let val = defaults.integer(forKey: Keys.longBreakMinutes)
            return val > 0 ? val : 15
        }
        set {
            guard !isTestMode else { return }
            defaults.set(newValue, forKey: Keys.longBreakMinutes)
            objectWillChange.send()
        }
    }

    public var longBreakInterval: Int {
        get {
            let val = defaults.integer(forKey: Keys.longBreakInterval)
            return val > 0 ? val : 4
        }
        set {
            guard !isTestMode else { return }
            defaults.set(newValue, forKey: Keys.longBreakInterval)
            objectWillChange.send()
        }
    }

    public var dailyTarget: Int {
        get {
            let val = defaults.integer(forKey: Keys.dailyTarget)
            return val > 0 ? val : 8
        }
        set {
            guard !isTestMode else { return }
            defaults.set(newValue, forKey: Keys.dailyTarget)
            objectWillChange.send()
        }
    }

    /// Off by default: TWL shows totals, not targets (his rule). He can turn it on.
    public var dailyTargetEnabled: Bool {
        get { defaults.bool(forKey: Keys.dailyTargetEnabled) }
        set {
            defaults.set(newValue, forKey: Keys.dailyTargetEnabled)
            objectWillChange.send()
        }
    }

    public var autoStartNextPhase: Bool {
        get { defaults.bool(forKey: Keys.autoStartNextPhase) }
        set {
            guard !isTestMode else { return }
            defaults.set(newValue, forKey: Keys.autoStartNextPhase)
            objectWillChange.send()
        }
    }

    public var showTimerInMenuBar: Bool {
        get { defaults.bool(forKey: Keys.showTimerInMenuBar) }
        set {
            defaults.set(newValue, forKey: Keys.showTimerInMenuBar)
            objectWillChange.send()
        }
    }

    public var soundEnabled: Bool {
        get { defaults.bool(forKey: Keys.soundEnabled) }
        set {
            defaults.set(newValue, forKey: Keys.soundEnabled)
            objectWillChange.send()
        }
    }

    public var startAtLogin: Bool {
        get { defaults.bool(forKey: Keys.startAtLogin) }
        set {
            defaults.set(newValue, forKey: Keys.startAtLogin)
            objectWillChange.send()
        }
    }

    public var pausedUntil: Date? {
        get {
            let ts = defaults.double(forKey: Keys.pausedUntilTimestamp)
            guard ts > 0 else { return nil }
            let date = Date(timeIntervalSince1970: ts)
            if date <= Date() {
                defaults.removeObject(forKey: Keys.pausedUntilTimestamp)
                return nil
            }
            return date
        }
        set {
            if let date = newValue {
                defaults.set(date.timeIntervalSince1970, forKey: Keys.pausedUntilTimestamp)
            } else {
                defaults.removeObject(forKey: Keys.pausedUntilTimestamp)
            }
            objectWillChange.send()
        }
    }

    // MARK: - Legacy compatibility

    public var intervalMinutes: Int {
        get { reminderIntervalMinutes }
        set { reminderIntervalMinutes = newValue }
    }

    public var breakLengthMinutes: Int {
        get { reminderBreakMinutes }
        set { reminderBreakMinutes = newValue }
    }

    public var effectiveWorkInterval: TimeInterval {
        effectiveFocusDuration
    }

    public var effectiveBreakDuration: TimeInterval {
        effectiveShortBreakDuration
    }

    // MARK: - Effective values (taking mode and --test into account)

    public var effectiveFocusDuration: TimeInterval {
        if isTestMode { return 20 }
        if appMode == .breakReminder {
            return TimeInterval(reminderIntervalMinutes * 60)
        }
        return TimeInterval(focusMinutes * 60)
    }

    public var effectiveShortBreakDuration: TimeInterval {
        if isTestMode { return 15 }
        if appMode == .breakReminder {
            return TimeInterval(reminderBreakMinutes * 60)
        }
        return TimeInterval(shortBreakMinutes * 60)
    }

    public var effectiveLongBreakDuration: TimeInterval {
        if isTestMode { return 25 }
        return TimeInterval(longBreakMinutes * 60)
    }

    public var effectiveLongBreakInterval: Int {
        if isTestMode { return 2 }
        return longBreakInterval
    }
}
