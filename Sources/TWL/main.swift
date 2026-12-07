import AppKit
import TWLCore
import Darwin
import Foundation

final class AppDelegate: NSObject, NSApplicationDelegate {
    private static let reopenNotification = NSNotification.Name("com.damiano.twl.reopen")

    private var lockFileDescriptor: Int32 = -1
    private var settings: SettingsStore!
    private var historyStore: SessionHistoryStore!
    private var scheduler: BreakScheduler!
    private var systemMonitor: SystemMonitor!
    private var panelController: BreakPanelController!
    private var statusBarController: StatusBarController!

    private var evaluationTimer: Timer?
    private var activityRecorder: ActivityRecorder?
    private var planAlerts: PlanAlertController?
    private var breakCountdownTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Ensure no Dock icon appears even if launched directly as a binary during testing.
        NSApp.setActivationPolicy(.accessory)
        PlanSnapshot.runIfAsked()

        let isTestMode = CommandLine.arguments.contains("--test")
        let isBackgroundLaunch = CommandLine.arguments.contains("--background")

        // Enforce a single running instance (unless running a standalone --test cycle)
        if !isTestMode && !acquireSingleInstanceLock() {
            DistributedNotificationCenter.default().postNotificationName(
                Self.reopenNotification,
                object: nil,
                userInfo: nil,
                deliverImmediately: true
            )
            exit(0)
        }

        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(handleExternalReopen(_:)),
            name: Self.reopenNotification,
            object: nil
        )

        settings = SettingsStore(isTestMode: isTestMode)
        historyStore = SessionHistoryStore.shared

        let now = Date()
        scheduler = BreakScheduler(
            now: now,
            mode: settings.appMode,
            focusDuration: settings.effectiveFocusDuration,
            shortBreakDuration: settings.effectiveShortBreakDuration,
            longBreakDuration: settings.effectiveLongBreakDuration,
            longBreakInterval: settings.effectiveLongBreakInterval,
            autoStartNextPhase: settings.autoStartNextPhase,
            idleResetThreshold: 5 * 60,
            snoozeDuration: 5 * 60,
            micRecheckInterval: 60,
            isEnabled: isTestMode ? true : settings.remindersEnabled,
            pausedUntil: isTestMode ? nil : settings.pausedUntil
        )

        systemMonitor = SystemMonitor()
        panelController = BreakPanelController()

        panelController.onSkip = { [weak self] in
            guard let self = self else { return }
            let effects = self.scheduler.skip(now: Date())
            self.applyEffects(effects)
            self.statusBarController.refreshUI()
        }

        panelController.onSnooze = { [weak self] in
            guard let self = self else { return }
            let effects = self.scheduler.snooze(now: Date())
            self.applyEffects(effects)
            self.statusBarController.refreshUI()
        }

        systemMonitor.onLockOrSleep = { [weak self] in
            guard let self = self else { return }
            let effects = self.scheduler.handleLockOrSleep(now: Date())
            self.applyEffects(effects)
            self.statusBarController.refreshUI()
        }

        systemMonitor.onUnlockOrWake = { [weak self] in
            guard let self = self else { return }
            let effects = self.scheduler.handleUnlockOrWake(now: Date())
            self.applyEffects(effects)
            self.statusBarController.refreshUI()
        }

        statusBarController = StatusBarController(
            scheduler: scheduler,
            settings: settings,
            historyStore: historyStore
        )
        statusBarController.onStateChanged = { [weak self] effects in
            self?.applyEffects(effects)
        }

        TodayWindowController.shared.onSettingsChanged = { [weak self] in
            guard let self = self else { return }
            if !self.settings.isTestMode {
                self.scheduler.mode = self.settings.appMode
                self.scheduler.focusDuration = self.settings.effectiveFocusDuration
                self.scheduler.shortBreakDuration = self.settings.effectiveShortBreakDuration
                self.scheduler.longBreakDuration = self.settings.effectiveLongBreakDuration
                self.scheduler.longBreakInterval = self.settings.effectiveLongBreakInterval
                self.scheduler.autoStartNextPhase = self.settings.autoStartNextPhase
            }
            self.statusBarController.refreshUI()
        }

        startEvaluationTimer(isTestMode: isTestMode)
        if !isTestMode {
            activityRecorder = ActivityRecorder(monitor: systemMonitor)
            activityRecorder?.start()
            planAlerts = PlanAlertController(settings: settings)
            planAlerts?.start()
            statusBarController.onPreviewPlanAlert = { [weak self] in self?.planAlerts?.preview() }
        }

        if isTestMode {
            print("[TWL] Started in --test mode (focus: 20s, break: 15s, longBreak: 25s)")
            fflush(stdout)
        } else if !isBackgroundLaunch {
            scheduleMenuPopUp()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        scheduleMenuPopUp()
        return true
    }

    @objc private func handleExternalReopen(_ notification: Notification) {
        scheduleMenuPopUp()
    }

    private func scheduleMenuPopUp() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            NSApp.activate(ignoringOtherApps: true)
            self?.statusBarController?.popUpStatusMenu()
        }
    }

    private func acquireSingleInstanceLock() -> Bool {
        let lockPath = "/tmp/com.damiano.twl.lock"
        let fd = open(lockPath, O_CREAT | O_RDWR, 0o600)
        guard fd >= 0 else { return true }
        if flock(fd, LOCK_EX | LOCK_NB) == 0 {
            lockFileDescriptor = fd
            return true
        }
        close(fd)
        return false
    }

    private func startEvaluationTimer(isTestMode: Bool) {
        evaluationTimer?.invalidate()
        let interval: TimeInterval = 1.0
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            self?.evaluateCurrentState()
        }
        RunLoop.main.add(timer, forMode: .common)
        evaluationTimer = timer
    }

    private func startBreakTimer() {
        breakCountdownTimer?.invalidate()
        let timer = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
            self?.evaluateCurrentState()
        }
        RunLoop.main.add(timer, forMode: .common)
        breakCountdownTimer = timer
    }

    private func stopBreakTimer() {
        breakCountdownTimer?.invalidate()
        breakCountdownTimer = nil
    }

    private func evaluateCurrentState() {
        let now = Date()
        let snapshot = SystemSnapshot(
            idleSeconds: systemMonitor.currentIdleSeconds(),
            isMicInUse: systemMonitor.isDefaultMicrophoneInUse(),
            isLockedOrAsleep: systemMonitor.isLockedOrAsleep
        )
        let effects = scheduler.evaluate(now: now, signals: snapshot)
        if !effects.isEmpty {
            applyEffects(effects)
        }
        statusBarController.refreshUI(now: now)
    }

    private func applyEffects(_ effects: [SchedulerEffect]) {
        for effect in effects {
            switch effect {
            case .showPanel(let duration, let isLongBreak, let pomodoroIndex, let mode):
                panelController.show(
                    duration: duration,
                    isLongBreak: isLongBreak,
                    pomodoroIndex: pomodoroIndex,
                    mode: mode,
                    playSound: settings.soundEnabled
                )
                startBreakTimer()
                if settings.isTestMode, let frame = panelController.windowFrame {
                    let frontApp = NSWorkspace.shared.frontmostApplication?.localizedName ?? "none"
                    print("[TWL] Panel shown at frame=\(frame), frontmostApp=\(frontApp), isAppActive=\(NSApp.isActive)")
                    fflush(stdout)
                }
            case .sessionCompleted(let record):
                historyStore.addRecord(record)
                if settings.isTestMode {
                    print("[TWL] Session completed: \(record.type.rawValue) #\(record.pomodoroIndex), completed=\(record.completed)")
                    fflush(stdout)
                }
            case .closePanel(let completed):
                stopBreakTimer()
                panelController.hide(playCompletionSound: completed && settings.soundEnabled)
                if settings.isTestMode {
                    print("[TWL] Panel closed (completed=\(completed))")
                    fflush(stdout)
                }
            }
        }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
