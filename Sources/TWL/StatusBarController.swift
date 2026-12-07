import AppKit
import TWLCore
import Foundation

final class StatusBarController: NSObject, NSMenuDelegate {
    private let statusItem: NSStatusItem
    private let menu = NSMenu()
    private let statusMenuItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let statsSummaryMenuItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let planAlertsItem = NSMenuItem(title: "Avvisi del piano", action: #selector(togglePlanAlerts), keyEquivalent: "")
    private let planPreviewItem = NSMenuItem(title: "Prova l'avviso", action: #selector(previewPlanAlert), keyEquivalent: "")
    var onPreviewPlanAlert: (() -> Void)?
    private let remindersOnItem = NSMenuItem(title: "Timer acceso", action: #selector(toggleRemindersOn), keyEquivalent: "")
    private let actionMenuItem = NSMenuItem(title: "", action: #selector(performMainAction), keyEquivalent: "")
    private let skipMenuItem = NSMenuItem(title: "Skip", action: #selector(skipCurrent), keyEquivalent: "")
    private let resetItem = NSMenuItem(title: "Reset Pomodoro Cycle", action: #selector(resetCycle), keyEquivalent: "")

    private let modeReminderItem = NSMenuItem(title: AppMode.breakReminder.displayName, action: #selector(selectBreakReminderMode), keyEquivalent: "")
    private let modePomodoroItem = NSMenuItem(title: AppMode.pomodoro.displayName, action: #selector(selectPomodoroMode), keyEquivalent: "")

    private let scheduler: BreakScheduler
    private let settings: SettingsStore
    private let historyStore: SessionHistoryStore
    private var lastSymbolName: String = ""
    private var lastStatusTitle: String = ""
    private var lastButtonTitle: String = ""

    var onStateChanged: (([SchedulerEffect]) -> Void)?

    init(scheduler: BreakScheduler, settings: SettingsStore, historyStore: SessionHistoryStore) {
        self.scheduler = scheduler
        self.settings = settings
        self.historyStore = historyStore
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()

        buildMenu()
        menu.delegate = self
        statusItem.menu = menu
        refreshUI()
    }

    func refreshUI(now: Date = Date()) {
        let symbolName = scheduler.statusSymbolName(now: now)
        if symbolName != lastSymbolName, let button = statusItem.button {
            lastSymbolName = symbolName
            let config = NSImage.SymbolConfiguration(pointSize: 13, weight: .regular)
            if let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: "TWL")?.withSymbolConfiguration(config) {
                image.isTemplate = true
                button.image = image
            } else {
                let isPomodoro = (settings.appMode == .pomodoro)
                button.title = scheduler.isActivelyMonitoring(now: now) ? (isPomodoro ? "🍅" : "BR") : (isPomodoro ? "🍅 (Off)" : "BR (Off)")
            }
        }

        // Countdown title next to icon (only in Pomodoro mode if enabled)
        if let button = statusItem.button {
            if settings.appMode == .pomodoro && settings.showTimerInMenuBar, let text = scheduler.menuBarText(now: now) {
                if text != lastButtonTitle {
                    lastButtonTitle = text
                    button.title = " " + text
                }
            } else {
                if lastButtonTitle != "" {
                    lastButtonTitle = ""
                    button.title = ""
                }
            }
        }

        // Status text in menu header
        let newStatus = scheduler.statusText(now: now)
        if newStatus != lastStatusTitle {
            lastStatusTitle = newStatus
            statusMenuItem.title = newStatus
        }

        // Daily summary in menu (only in Pomodoro mode)
        if settings.appMode == .pomodoro {
            statsSummaryMenuItem.isHidden = false
            let (todayCount, todaySecs) = historyStore.todayStats()
            let todayMins = Int(todaySecs / 60.0)
            let hours = todayMins / 60
            let mins = todayMins % 60
            let timeStr = hours > 0 ? "\(hours)h \(mins)m" : "\(mins)m"
            let target = settings.dailyTargetEnabled ? "/\(settings.dailyTarget)" : ""
            statsSummaryMenuItem.title = "Oggi: \(todayCount)\(target) 🍅 (\(timeStr))"
        } else {
            statsSummaryMenuItem.isHidden = true
        }

        remindersOnItem.state = scheduler.isEnabled ? .on : .off
        planAlertsItem.state = settings.planAlertsEnabled ? .on : .off

        // Mode checkmarks
        modeReminderItem.state = (settings.appMode == .breakReminder) ? .on : .off
        modePomodoroItem.state = (settings.appMode == .pomodoro) ? .on : .off

        // Contextual action button & items
        updateActionMenuLabels()
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        refreshUI(now: Date())
    }

    func popUpStatusMenu() {
        refreshUI(now: Date())
        statusItem.button?.performClick(nil)
    }

    private func updateActionMenuLabels() {
        let isPomodoro = (settings.appMode == .pomodoro)
        resetItem.isHidden = !isPomodoro

        if !isPomodoro {
            actionMenuItem.isHidden = true
            skipMenuItem.isHidden = (scheduler.phase != .onBreak(startedAt: Date(), endsAt: Date(), isLongBreak: false, pomodoroIndex: 0) && !scheduler.isPanelVisible)
            skipMenuItem.title = "Skip Break"
            return
        }

        switch scheduler.phase {
        case .focus:
            actionMenuItem.isHidden = false
            actionMenuItem.title = "Pause Focus"
            skipMenuItem.isHidden = false
            skipMenuItem.title = "Skip to Break"
        case .focusPaused:
            actionMenuItem.isHidden = false
            actionMenuItem.title = "Resume Focus"
            skipMenuItem.isHidden = false
            skipMenuItem.title = "Skip to Break"
        case .onBreak:
            actionMenuItem.isHidden = true
            skipMenuItem.isHidden = false
            skipMenuItem.title = "Skip Break"
        case .waitingForUserStart:
            actionMenuItem.isHidden = false
            actionMenuItem.title = "Start Focus #\(scheduler.currentPomodoroIndex)"
            skipMenuItem.isHidden = true
        case .waitingForMic:
            actionMenuItem.isHidden = true
            skipMenuItem.isHidden = true
        case .disabled, .paused:
            actionMenuItem.isHidden = true
            skipMenuItem.isHidden = true
        }
    }

    private func buildMenu() {
        // 1. Status line
        statusMenuItem.isEnabled = false
        menu.addItem(statusMenuItem)

        // 2. Daily summary line (hidden in Break Reminder mode)
        statsSummaryMenuItem.isEnabled = false
        menu.addItem(statsSummaryMenuItem)
        menu.addItem(.separator())

        // 3. Dynamic phase action (Pause/Resume/Start)
        actionMenuItem.target = self
        menu.addItem(actionMenuItem)

        // 4. Skip action
        skipMenuItem.target = self
        menu.addItem(skipMenuItem)

        // 5. Take a break now
        let takeBreakItem = NSMenuItem(title: "Take a break now", action: #selector(takeBreakNow), keyEquivalent: "")
        takeBreakItem.target = self
        menu.addItem(takeBreakItem)

        // 6. Reset cycle (hidden in Break Reminder mode)
        resetItem.target = self
        menu.addItem(resetItem)

        menu.addItem(.separator())

        // 7. Mode Selection Submenu
        let modeMenuItem = NSMenuItem(title: "Modalità", action: nil, keyEquivalent: "")
        let modeSubmenu = NSMenu(title: "Modalità")
        modePomodoroItem.target = self
        modeSubmenu.addItem(modePomodoroItem)
        modeReminderItem.target = self
        modeSubmenu.addItem(modeReminderItem)
        modeMenuItem.submenu = modeSubmenu
        menu.addItem(modeMenuItem)

        menu.addItem(.separator())

        // 8. Timer on/off
        remindersOnItem.target = self
        menu.addItem(remindersOnItem)

        // 9. Pause submenu
        let pauseMenuItem = NSMenuItem(title: "Pause", action: nil, keyEquivalent: "")
        let pauseSubmenu = NSMenu(title: "Pause")

        let pause1h = NSMenuItem(title: "1 hour", action: #selector(pauseOneHour), keyEquivalent: "")
        pause1h.target = self
        pauseSubmenu.addItem(pause1h)

        let pause2h = NSMenuItem(title: "2 hours", action: #selector(pauseTwoHours), keyEquivalent: "")
        pause2h.target = self
        pauseSubmenu.addItem(pause2h)

        let pauseTomorrow = NSMenuItem(title: "Until tomorrow", action: #selector(pauseUntilTomorrow), keyEquivalent: "")
        pauseTomorrow.target = self
        pauseSubmenu.addItem(pauseTomorrow)

        pauseMenuItem.submenu = pauseSubmenu
        menu.addItem(pauseMenuItem)

        menu.addItem(.separator())

        // 9b. Alerts when a block of today's Piano changes (19 nov)
        planAlertsItem.target = self
        menu.addItem(planAlertsItem)
        planPreviewItem.target = self
        menu.addItem(planPreviewItem)

        menu.addItem(.separator())

        // 10. Statistics & Preferences window
        let statsAndPrefsItem = NSMenuItem(
            title: "Oggi…",
            action: #selector(openToday),
            keyEquivalent: ","
        )
        statsAndPrefsItem.target = self
        menu.addItem(statsAndPrefsItem)

        menu.addItem(.separator())

        // 11. Quit
        let quitItem = NSMenuItem(title: "Quit TWL", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
    }

    @objc private func selectBreakReminderMode() {
        switchMode(to: .breakReminder)
    }

    @objc private func selectPomodoroMode() {
        switchMode(to: .pomodoro)
    }

    private func switchMode(to newMode: AppMode) {
        settings.appMode = newMode
        let now = Date()
        let effects = scheduler.switchMode(to: newMode, now: now)
        if !settings.isTestMode {
            scheduler.focusDuration = settings.effectiveFocusDuration
            scheduler.shortBreakDuration = settings.effectiveShortBreakDuration
            scheduler.longBreakDuration = settings.effectiveLongBreakDuration
            scheduler.longBreakInterval = settings.effectiveLongBreakInterval
            scheduler.autoStartNextPhase = settings.autoStartNextPhase
        }
        onStateChanged?(effects)
        refreshUI(now: now)
    }

    @objc private func performMainAction() {
        let now = Date()
        var effects: [SchedulerEffect] = []
        switch scheduler.phase {
        case .focus:
            effects = scheduler.pauseFocus(now: now)
        case .focusPaused:
            effects = scheduler.resumeFocus(now: now)
        case .waitingForUserStart:
            effects = scheduler.startFocus(now: now)
        default:
            break
        }
        onStateChanged?(effects)
        refreshUI(now: now)
    }

    @objc private func skipCurrent() {
        let now = Date()
        let effects = scheduler.skip(now: now)
        onStateChanged?(effects)
        refreshUI(now: now)
    }

    @objc private func takeBreakNow() {
        let now = Date()
        settings.remindersEnabled = true
        settings.pausedUntil = nil
        let effects = scheduler.takeBreakNow(now: now)
        onStateChanged?(effects)
        refreshUI(now: now)
    }

    @objc private func resetCycle() {
        let now = Date()
        let effects = scheduler.resetCycle(now: now)
        onStateChanged?(effects)
        refreshUI(now: now)
    }

    @objc private func togglePlanAlerts() {
        settings.planAlertsEnabled.toggle()
        refreshUI(now: Date())
    }

    @objc private func previewPlanAlert() {
        onPreviewPlanAlert?()
    }

    @objc private func toggleRemindersOn() {
        let now = Date()
        let newState = !scheduler.isEnabled
        settings.remindersEnabled = newState
        settings.pausedUntil = nil
        let effects = scheduler.setEnabled(newState, now: now)
        onStateChanged?(effects)
        refreshUI(now: now)
    }

    @objc private func pauseOneHour() {
        let now = Date()
        applyPause(until: now.addingTimeInterval(3600), now: now)
    }

    @objc private func pauseTwoHours() {
        let now = Date()
        applyPause(until: now.addingTimeInterval(7200), now: now)
    }

    @objc private func pauseUntilTomorrow() {
        let now = Date()
        let cal = Calendar.current
        let startOfToday = cal.startOfDay(for: now)
        let tomorrowMorning = cal.date(byAdding: DateComponents(day: 1, hour: 8), to: startOfToday)
            ?? now.addingTimeInterval(12 * 3600)
        applyPause(until: tomorrowMorning, now: now)
    }

    private func applyPause(until: Date, now: Date) {
        settings.remindersEnabled = true
        settings.pausedUntil = until
        let effects = scheduler.pause(until: until, now: now)
        onStateChanged?(effects)
        refreshUI(now: now)
    }

    @objc private func openToday() {
        TodayWindowController.shared.show(historyStore: historyStore, settings: settings)
    }

    @objc private func quitApp() {
        exit(0)
    }
}
