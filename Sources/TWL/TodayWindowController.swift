import AppKit
import SwiftUI

/// The "Oggi" window: today's figures, the session check-in, what he understood, and settings.
final class TodayWindowController: NSWindowController, NSWindowDelegate {
    static let shared = TodayWindowController()

    private var hostingController: NSHostingController<TodayView>?
    private let model = TodayModel()
    private let tab = TodayTab()
    private let form = CheckinForm()
    private let range = RoadmapRange()
    private let hover = HoursHover()
    private let week = WeekCursor()
    private let plan = PlanForm()
    private var lastShownDay = ""
    private var keyMonitor: Any?
    private weak var historyStore: SessionHistoryStore?
    var onSettingsChanged: (() -> Void)?

    convenience init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 760, height: 820),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "TWL — Oggi"
        window.minSize = NSSize(width: 680, height: 520)
        window.center()
        window.isReleasedWhenClosed = false
        self.init(window: window)
        window.delegate = self
    }

    func show(historyStore: SessionHistoryStore, settings: SettingsStore) {
        self.historyStore = historyStore
        let view = TodayView(
            model: model,
            tab: tab,
            form: form,
            historyStore: historyStore,
            settings: settings,
            onSettingsChanged: { [weak self] in self?.onSettingsChanged?() },
            range: range,
            hover: hover,
            week: week,
            plan: plan
        )
        if hostingController == nil {
            let hc = NSHostingController(rootView: view)
            window?.contentViewController = hc
            window?.setContentSize(NSSize(width: 760, height: 820))
            hostingController = hc
        } else {
            hostingController?.rootView = view
        }
        model.refresh(sessions: historyStore.sessions)
        model.refreshRoadmap()
        // The first opening of a day starts on the plan (the morning ritual, phase 6).
        if lastShownDay != Fmt.todayKey {
            lastShownDay = Fmt.todayKey
            tab.go(.piano)
            plan.pick(Fmt.todayKey)
        }
        installKeyMonitor()
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    /// Coming back to the window re-reads everything: the day moves on, and a focus session
    /// may have written a check-in in the meantime.
    func windowDidBecomeKey(_ notification: Notification) {
        if let store = historyStore { model.refresh(sessions: store.sessions) }
        model.refreshRoadmap()
    }

    /// ← and → move between slides, unless he is typing in a field.
    private func installKeyMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self = self, let w = self.window, w.isKeyWindow, !(w.firstResponder is NSText),
                  event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty else { return event }
            switch event.keyCode {
            case 123: self.tab.move(-1); return nil
            case 124: self.tab.move(1); return nil
            default: return event
            }
        }
    }
}

final class TodayTab: ObservableObject {
    @Published var selected = 0
    @Published var settings = false

    var current: Slide { Slide(rawValue: selected) ?? .oggi }

    func go(_ s: Slide) { settings = false; selected = s.rawValue }

    func move(_ step: Int) {
        guard !settings else { return }
        selected = min(Slide.allCases.count - 1, max(0, selected + step))
    }
}
