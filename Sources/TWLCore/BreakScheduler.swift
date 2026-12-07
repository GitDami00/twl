import Foundation

/// Input signals injected into the break scheduler at each evaluation.
public struct SystemSnapshot: Equatable {
    public var idleSeconds: TimeInterval
    public var isMicInUse: Bool
    public var isLockedOrAsleep: Bool

    public init(
        idleSeconds: TimeInterval = 0,
        isMicInUse: Bool = false,
        isLockedOrAsleep: Bool = false
    ) {
        self.idleSeconds = idleSeconds
        self.isMicInUse = isMicInUse
        self.isLockedOrAsleep = isLockedOrAsleep
    }
}

/// Actions emitted by the state machine when transitions occur.
public enum SchedulerEffect: Equatable {
    case showPanel(duration: TimeInterval, isLongBreak: Bool, pomodoroIndex: Int, mode: AppMode)
    case closePanel(completed: Bool)
    case sessionCompleted(SessionRecord)
}

/// Pure, deterministic state machine governing both Continuous Break Reminder
/// and Pomodoro Timer cycles, with smart signals (idle, mic, lock/sleep).
public final class BreakScheduler {
    public enum PauseReason: Equatable {
        case idle
        case lockedOrAsleep
        case manual
    }

    public enum Phase: Equatable {
        case disabled
        case paused(until: Date)
        case focus(startedAt: Date, dueAt: Date, pomodoroIndex: Int)
        case focusPaused(remaining: TimeInterval, pomodoroIndex: Int, reason: PauseReason)
        case waitingForMic(nextCheckAt: Date, isLongBreak: Bool, pomodoroIndex: Int)
        case onBreak(startedAt: Date, endsAt: Date, isLongBreak: Bool, pomodoroIndex: Int)
        case waitingForUserStart(isFocus: Bool, pomodoroIndex: Int)
    }

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "HH:mm"
        return formatter
    }()

    public var mode: AppMode
    public var focusDuration: TimeInterval
    public var shortBreakDuration: TimeInterval
    public var longBreakDuration: TimeInterval
    public var longBreakInterval: Int
    public var autoStartNextPhase: Bool
    public var idleResetThreshold: TimeInterval
    public var snoozeDuration: TimeInterval
    public var micRecheckInterval: TimeInterval

    public private(set) var isEnabled: Bool
    public private(set) var phase: Phase
    public private(set) var isPanelVisible: Bool = false
    public private(set) var currentPomodoroIndex: Int = 1

    public init(
        now: Date,
        mode: AppMode = .breakReminder,
        focusDuration: TimeInterval = 20 * 60,
        shortBreakDuration: TimeInterval = 2 * 60,
        longBreakDuration: TimeInterval = 15 * 60,
        longBreakInterval: Int = 4,
        autoStartNextPhase: Bool = true,
        idleResetThreshold: TimeInterval = 5 * 60,
        snoozeDuration: TimeInterval = 5 * 60,
        micRecheckInterval: TimeInterval = 60,
        isEnabled: Bool = true,
        pausedUntil: Date? = nil
    ) {
        self.mode = mode
        self.focusDuration = focusDuration
        self.shortBreakDuration = shortBreakDuration
        self.longBreakDuration = longBreakDuration
        self.longBreakInterval = max(1, longBreakInterval)
        self.autoStartNextPhase = autoStartNextPhase
        self.idleResetThreshold = idleResetThreshold
        self.snoozeDuration = snoozeDuration
        self.micRecheckInterval = micRecheckInterval
        self.isEnabled = isEnabled
        self.currentPomodoroIndex = 1

        if !isEnabled {
            self.phase = .disabled
        } else if let until = pausedUntil, until > now {
            self.phase = .paused(until: until)
        } else {
            self.phase = .focus(
                startedAt: now,
                dueAt: now.addingTimeInterval(focusDuration),
                pomodoroIndex: 1
            )
        }
    }

    /// Switches operative mode (Break Reminder vs Pomodoro Timer).
    @discardableResult
    public func switchMode(to newMode: AppMode, now: Date) -> [SchedulerEffect] {
        guard mode != newMode else { return [] }
        mode = newMode
        var effects: [SchedulerEffect] = []
        if isPanelVisible {
            isPanelVisible = false
            effects.append(.closePanel(completed: false))
        }

        if isEnabled && !isPaused(at: now) {
            phase = .focus(
                startedAt: now,
                dueAt: now.addingTimeInterval(focusDuration),
                pomodoroIndex: 1
            )
            currentPomodoroIndex = 1
        }
        return effects
    }

    /// Evaluates the state machine at `now` with the current system signals.
    @discardableResult
    public func evaluate(now: Date, signals: SystemSnapshot) -> [SchedulerEffect] {
        var effects: [SchedulerEffect] = []

        // 1. Switched off: show nothing, close any open panel.
        if !isEnabled {
            if isPanelVisible {
                isPanelVisible = false
                effects.append(.closePanel(completed: false))
            }
            phase = .disabled
            return effects
        }

        // 2. Paused: check if pause is still active or has expired.
        if case .paused(let until) = phase {
            if now < until {
                if isPanelVisible {
                    isPanelVisible = false
                    effects.append(.closePanel(completed: false))
                }
                return effects
            } else {
                // Pause expired; resume fresh focus/work
                phase = .focus(
                    startedAt: now,
                    dueAt: now.addingTimeInterval(focusDuration),
                    pomodoroIndex: currentPomodoroIndex
                )
            }
        }

        // 3. Screen locked or Mac asleep
        if signals.isLockedOrAsleep {
            switch phase {
            case .focus(let startedAt, let dueAt, let idx):
                if isPanelVisible {
                    isPanelVisible = false
                    effects.append(.closePanel(completed: false))
                }
                let remaining = max(1, dueAt.timeIntervalSince(now))
                _ = startedAt
                phase = .focusPaused(remaining: remaining, pomodoroIndex: idx, reason: .lockedOrAsleep)
                return effects
            case .onBreak:
                if isPanelVisible {
                    isPanelVisible = false
                    effects.append(.closePanel(completed: false))
                }
            default:
                break
            }
        }

        // 4. Handle Phase transitions
        switch phase {
        case .focus(let startedAt, let dueAt, let idx):
            // Check idle: user away for >= idleResetThreshold
            if signals.idleSeconds >= idleResetThreshold {
                if isPanelVisible {
                    isPanelVisible = false
                    effects.append(.closePanel(completed: false))
                }
                let idleStart = now.addingTimeInterval(-signals.idleSeconds)
                let remaining = max(1, dueAt.timeIntervalSince(idleStart))
                phase = .focusPaused(remaining: remaining, pomodoroIndex: idx, reason: .idle)
                return effects
            }

            // Check if focus reached due time
            if now >= dueAt {
                let isLong = (mode == .pomodoro) && (idx % longBreakInterval == 0)
                if signals.isMicInUse {
                    phase = .waitingForMic(
                        nextCheckAt: now.addingTimeInterval(micRecheckInterval),
                        isLongBreak: isLong,
                        pomodoroIndex: idx
                    )
                } else {
                    effects.append(contentsOf: completeFocusAndStartBreak(
                        startedAt: startedAt,
                        endsAt: now,
                        index: idx,
                        isLong: isLong
                    ))
                }
            }

        case .focusPaused(let remaining, let idx, let reason):
            switch reason {
            case .lockedOrAsleep:
                if !signals.isLockedOrAsleep {
                    let dueAt = now.addingTimeInterval(remaining)
                    let startedAt = dueAt.addingTimeInterval(-focusDuration)
                    phase = .focus(startedAt: startedAt, dueAt: dueAt, pomodoroIndex: idx)
                }
            case .idle:
                if !signals.isLockedOrAsleep && signals.idleSeconds < idleResetThreshold {
                    let dueAt = now.addingTimeInterval(remaining)
                    let startedAt = dueAt.addingTimeInterval(-focusDuration)
                    phase = .focus(startedAt: startedAt, dueAt: dueAt, pomodoroIndex: idx)
                }
            case .manual:
                break
            }

        case .waitingForMic(let nextCheckAt, let isLong, let idx):
            if now >= nextCheckAt {
                if signals.isMicInUse {
                    phase = .waitingForMic(
                        nextCheckAt: now.addingTimeInterval(micRecheckInterval),
                        isLongBreak: isLong,
                        pomodoroIndex: idx
                    )
                } else {
                    let startedAt = now.addingTimeInterval(-focusDuration)
                    effects.append(contentsOf: completeFocusAndStartBreak(
                        startedAt: startedAt,
                        endsAt: now,
                        index: idx,
                        isLong: isLong
                    ))
                }
            }

        case .onBreak(let startedAt, let endsAt, let isLong, let idx):
            if now >= endsAt {
                isPanelVisible = false
                effects.append(.closePanel(completed: true))

                let actualDuration = now.timeIntervalSince(startedAt)
                let breakRecord = SessionRecord(
                    startedAt: startedAt,
                    endedAt: now,
                    type: isLong ? .longBreak : .shortBreak,
                    plannedDuration: endsAt.timeIntervalSince(startedAt),
                    actualDuration: actualDuration,
                    completed: true,
                    pomodoroIndex: idx,
                    mode: mode
                )
                effects.append(.sessionCompleted(breakRecord))

                // Determine next pomodoro index
                let nextIdx = isLong ? 1 : (idx + 1)
                currentPomodoroIndex = nextIdx

                // In Break Reminder mode, it is ALWAYS 100% automatic
                if mode == .breakReminder || autoStartNextPhase {
                    phase = .focus(
                        startedAt: now,
                        dueAt: now.addingTimeInterval(focusDuration),
                        pomodoroIndex: nextIdx
                    )
                } else {
                    phase = .waitingForUserStart(isFocus: true, pomodoroIndex: nextIdx)
                }
            }

        case .waitingForUserStart:
            break

        case .disabled, .paused:
            break
        }

        return effects
    }

    /// User pressed "Skip" on break or focus.
    @discardableResult
    public func skip(now: Date) -> [SchedulerEffect] {
        var effects: [SchedulerEffect] = []

        switch phase {
        case .onBreak(let startedAt, let endsAt, let isLong, let idx):
            if isPanelVisible {
                isPanelVisible = false
                effects.append(.closePanel(completed: false))
            }
            let record = SessionRecord(
                startedAt: startedAt,
                endedAt: now,
                type: isLong ? .longBreak : .shortBreak,
                plannedDuration: endsAt.timeIntervalSince(startedAt),
                actualDuration: now.timeIntervalSince(startedAt),
                completed: false,
                pomodoroIndex: idx,
                mode: mode
            )
            effects.append(.sessionCompleted(record))

            let nextIdx = isLong ? 1 : (idx + 1)
            currentPomodoroIndex = nextIdx
            phase = .focus(
                startedAt: now,
                dueAt: now.addingTimeInterval(focusDuration),
                pomodoroIndex: nextIdx
            )

        case .focus(let startedAt, let dueAt, let idx):
            let record = SessionRecord(
                startedAt: startedAt,
                endedAt: now,
                type: .focus,
                plannedDuration: focusDuration,
                actualDuration: now.timeIntervalSince(startedAt),
                completed: false,
                pomodoroIndex: idx,
                mode: mode
            )
            effects.append(.sessionCompleted(record))
            _ = dueAt

            let isLong = (mode == .pomodoro) && (idx % longBreakInterval == 0)
            let breakDur = isLong ? longBreakDuration : shortBreakDuration
            phase = .onBreak(
                startedAt: now,
                endsAt: now.addingTimeInterval(breakDur),
                isLongBreak: isLong,
                pomodoroIndex: idx
            )
            isPanelVisible = true
            effects.append(.showPanel(duration: breakDur, isLongBreak: isLong, pomodoroIndex: idx, mode: mode))

        default:
            break
        }

        return effects
    }

    /// User pressed "5 more minutes" (delays break and extends focus).
    @discardableResult
    public func snooze(now: Date) -> [SchedulerEffect] {
        var effects: [SchedulerEffect] = []
        if isPanelVisible {
            isPanelVisible = false
            effects.append(.closePanel(completed: false))
        }

        switch phase {
        case .onBreak(_, _, _, let idx), .waitingForMic(_, _, let idx):
            phase = .focus(
                startedAt: now,
                dueAt: now.addingTimeInterval(snoozeDuration),
                pomodoroIndex: idx
            )
        default:
            if isEnabled, !isPaused(at: now) {
                phase = .focus(
                    startedAt: now,
                    dueAt: now.addingTimeInterval(snoozeDuration),
                    pomodoroIndex: currentPomodoroIndex
                )
            }
        }
        return effects
    }

    /// Explicitly pause an active focus session.
    @discardableResult
    public func pauseFocus(now: Date) -> [SchedulerEffect] {
        guard case .focus(let startedAt, let dueAt, let idx) = phase else { return [] }
        _ = startedAt
        let remaining = max(1, dueAt.timeIntervalSince(now))
        phase = .focusPaused(remaining: remaining, pomodoroIndex: idx, reason: .manual)
        return []
    }

    /// Resume a paused focus session.
    @discardableResult
    public func resumeFocus(now: Date) -> [SchedulerEffect] {
        guard case .focusPaused(let remaining, let idx, _) = phase else { return [] }
        let dueAt = now.addingTimeInterval(remaining)
        let startedAt = dueAt.addingTimeInterval(-focusDuration)
        phase = .focus(startedAt: startedAt, dueAt: dueAt, pomodoroIndex: idx)
        return []
    }

    /// Start next focus session.
    @discardableResult
    public func startFocus(now: Date) -> [SchedulerEffect] {
        var effects: [SchedulerEffect] = []
        isEnabled = true
        if isPanelVisible {
            isPanelVisible = false
            effects.append(.closePanel(completed: false))
        }
        phase = .focus(
            startedAt: now,
            dueAt: now.addingTimeInterval(focusDuration),
            pomodoroIndex: currentPomodoroIndex
        )
        return effects
    }

    /// User clicked "Take a break now" in the menu bar.
    @discardableResult
    public func takeBreakNow(now: Date) -> [SchedulerEffect] {
        var effects: [SchedulerEffect] = []
        isEnabled = true
        if isPanelVisible {
            isPanelVisible = false
            effects.append(.closePanel(completed: false))
        }

        let isLong = (mode == .pomodoro) && (currentPomodoroIndex % longBreakInterval == 0)
        let breakDur = isLong ? longBreakDuration : shortBreakDuration
        phase = .onBreak(
            startedAt: now,
            endsAt: now.addingTimeInterval(breakDur),
            isLongBreak: isLong,
            pomodoroIndex: currentPomodoroIndex
        )
        isPanelVisible = true
        effects.append(.showPanel(duration: breakDur, isLongBreak: isLong, pomodoroIndex: currentPomodoroIndex, mode: mode))
        return effects
    }

    /// Resets the cycle to #1.
    @discardableResult
    public func resetCycle(now: Date) -> [SchedulerEffect] {
        var effects: [SchedulerEffect] = []
        currentPomodoroIndex = 1
        if isPanelVisible {
            isPanelVisible = false
            effects.append(.closePanel(completed: false))
        }
        phase = .focus(
            startedAt: now,
            dueAt: now.addingTimeInterval(focusDuration),
            pomodoroIndex: 1
        )
        return effects
    }

    /// Toggles reminders on/off.
    @discardableResult
    public func setEnabled(_ enabled: Bool, now: Date) -> [SchedulerEffect] {
        var effects: [SchedulerEffect] = []
        isEnabled = enabled
        if !enabled {
            if isPanelVisible {
                isPanelVisible = false
                effects.append(.closePanel(completed: false))
            }
            phase = .disabled
        } else {
            phase = .focus(
                startedAt: now,
                dueAt: now.addingTimeInterval(focusDuration),
                pomodoroIndex: currentPomodoroIndex
            )
        }
        return effects
    }

    /// Pauses reminders until a given date.
    @discardableResult
    public func pause(until: Date, now: Date) -> [SchedulerEffect] {
        var effects: [SchedulerEffect] = []
        isEnabled = true
        if isPanelVisible {
            isPanelVisible = false
            effects.append(.closePanel(completed: false))
        }
        phase = .paused(until: until)
        return effects
    }

    /// Notification that the screen locked or Mac / display went to sleep.
    @discardableResult
    public func handleLockOrSleep(now: Date) -> [SchedulerEffect] {
        guard isEnabled, !isPaused(at: now) else { return [] }
        var effects: [SchedulerEffect] = []
        if isPanelVisible {
            isPanelVisible = false
            effects.append(.closePanel(completed: false))
        }
        if case .focus(let startedAt, let dueAt, let idx) = phase {
            _ = startedAt
            let remaining = max(1, dueAt.timeIntervalSince(now))
            phase = .focusPaused(remaining: remaining, pomodoroIndex: idx, reason: .lockedOrAsleep)
        }
        return effects
    }

    /// Notification that the screen unlocked or Mac / display woke up.
    @discardableResult
    public func handleUnlockOrWake(now: Date) -> [SchedulerEffect] {
        var effects: [SchedulerEffect] = []
        if isPanelVisible {
            isPanelVisible = false
            effects.append(.closePanel(completed: false))
        }
        guard isEnabled, !isPaused(at: now) else { return effects }
        if case .focusPaused(let remaining, let idx, .lockedOrAsleep) = phase {
            let dueAt = now.addingTimeInterval(remaining)
            let startedAt = dueAt.addingTimeInterval(-focusDuration)
            phase = .focus(startedAt: startedAt, dueAt: dueAt, pomodoroIndex: idx)
        }
        return effects
    }

    /// Remaining seconds in the active phase.
    public func remainingSeconds(now: Date) -> TimeInterval {
        switch phase {
        case .focus(_, let dueAt, _):
            return max(0, dueAt.timeIntervalSince(now))
        case .focusPaused(let rem, _, _):
            return rem
        case .onBreak(_, let endsAt, _, _):
            return max(0, endsAt.timeIntervalSince(now))
        case .waitingForMic(let nextCheck, _, _):
            return max(0, nextCheck.timeIntervalSince(now))
        case .disabled, .paused, .waitingForUserStart:
            return 0
        }
    }

    /// Human-readable status string for the status bar menu.
    public func statusText(now: Date, calendar: Calendar = .current) -> String {
        if !isEnabled || phase == .disabled {
            return "Off"
        }
        if case .paused(let until) = phase, now < until {
            let formatter = Self.timeFormatter
            formatter.calendar = calendar
            return "Paused until \(formatter.string(from: until))"
        }

        switch phase {
        case .focus(_, let dueAt, let idx):
            let remaining = max(0, dueAt.timeIntervalSince(now))
            let minutes = max(1, Int(ceil(remaining / 60.0)))
            if mode == .breakReminder {
                return "Next break in \(minutes) min"
            } else {
                return "Focus #\(idx) (due in \(minutes)m)"
            }
        case .focusPaused(let rem, let idx, _):
            let minutes = max(1, Int(ceil(rem / 60.0)))
            if mode == .breakReminder {
                return "Break reminder paused (\(minutes)m left)"
            } else {
                return "Focus #\(idx) paused (\(minutes)m left)"
            }
        case .waitingForMic:
            return "Paused during call"
        case .onBreak(_, let endsAt, let isLong, _):
            let remaining = max(0, endsAt.timeIntervalSince(now))
            let minutes = max(1, Int(ceil(remaining / 60.0)))
            if mode == .breakReminder {
                return "Break in progress (\(minutes)m left)"
            } else {
                return isLong ? "Long Break (\(minutes)m left)" : "Short Break (\(minutes)m left)"
            }
        case .waitingForUserStart(let isFocus, let idx):
            return isFocus ? "Ready for Focus #\(idx)" : "Ready for Break"
        case .disabled, .paused:
            return "Off"
        }
    }

    /// Compact text for Menu Bar countdown.
    public func menuBarText(now: Date) -> String? {
        guard isEnabled else { return nil }
        if case .paused = phase { return nil }

        switch phase {
        case .focus(_, let dueAt, _):
            if mode == .breakReminder {
                return nil
            }
            let rem = max(0, Int(dueAt.timeIntervalSince(now)))
            let m = rem / 60
            let s = rem % 60
            return String(format: "%02d:%02d", m, s)
        case .focusPaused(let rem, _, _):
            if mode == .breakReminder {
                return nil
            }
            let total = max(0, Int(rem))
            let m = total / 60
            let s = total % 60
            return String(format: "⏸ %02d:%02d", m, s)
        case .onBreak(_, let endsAt, _, _):
            let rem = max(0, Int(endsAt.timeIntervalSince(now)))
            let m = rem / 60
            let s = rem % 60
            return String(format: "☕ %02d:%02d", m, s)
        case .waitingForMic:
            return "📞 Call"
        case .waitingForUserStart:
            return "▶ Ready"
        case .disabled, .paused:
            return nil
        }
    }

    /// Status bar icon symbol depending on mode and activity.
    public func statusSymbolName(now: Date) -> String {
        let active = isActivelyMonitoring(now: now)
        if mode == .breakReminder {
            return active ? "eye" : "eye.slash"
        } else {
            return active ? "timer" : "timer.slash"
        }
    }

    /// Whether the status bar icon should display active state.
    public func isActivelyMonitoring(now: Date) -> Bool {
        if !isEnabled { return false }
        if case .paused(let until) = phase, now < until { return false }
        return true
    }

    // MARK: - Private Helpers

    private func isPaused(at now: Date) -> Bool {
        if case .paused(let until) = phase, now < until {
            return true
        }
        return false
    }

    private func completeFocusAndStartBreak(
        startedAt: Date,
        endsAt: Date,
        index: Int,
        isLong: Bool
    ) -> [SchedulerEffect] {
        var effects: [SchedulerEffect] = []

        let record = SessionRecord(
            startedAt: startedAt,
            endedAt: endsAt,
            type: .focus,
            plannedDuration: focusDuration,
            actualDuration: endsAt.timeIntervalSince(startedAt),
            completed: true,
            pomodoroIndex: index,
            mode: mode
        )
        effects.append(.sessionCompleted(record))

        let breakDur = isLong ? longBreakDuration : shortBreakDuration
        phase = .onBreak(
            startedAt: endsAt,
            endsAt: endsAt.addingTimeInterval(breakDur),
            isLongBreak: isLong,
            pomodoroIndex: index
        )
        isPanelVisible = true
        effects.append(.showPanel(duration: breakDur, isLongBreak: isLong, pomodoroIndex: index, mode: mode))

        return effects
    }
}
