import Foundation
import TWLCore

private var passedCount = 0
private var failedCount = 0

private func check(_ condition: @autoclosure () -> Bool, _ message: String, file: String = #file, line: Int = #line) {
    if condition() {
        passedCount += 1
        print("  [PASS] \(message)")
    } else {
        failedCount += 1
        print("  [FAIL] \(message) (\(file):\(line))")
    }
}

print("Running BreakScheduler Dual-Mode state machine tests...")

let t0 = Date(timeIntervalSince1970: 1_700_000_000)
let activeSignals = SystemSnapshot(idleSeconds: 0, isMicInUse: false, isLockedOrAsleep: false)

// Test 1: Standard focus session completion in Pomodoro mode (Focus #1 -> Short Break)
do {
    let s = BreakScheduler(
        now: t0,
        mode: .pomodoro,
        focusDuration: 25 * 60,
        shortBreakDuration: 5 * 60,
        longBreakDuration: 15 * 60,
        longBreakInterval: 4
    )
    let before = s.evaluate(now: t0.addingTimeInterval(24 * 60 + 50), signals: activeSignals)
    check(before.isEmpty && !s.isPanelVisible, "Test 1a: Does not show break before focus expires")

    let atDue = s.evaluate(now: t0.addingTimeInterval(25 * 60), signals: activeSignals)
    let hasShowPanel = atDue.contains(where: {
        if case .showPanel(let dur, let isLong, let idx, let mode) = $0 {
            return dur == 5 * 60 && !isLong && idx == 1 && mode == .pomodoro
        }
        return false
    })
    let hasSessionCompleted = atDue.contains(where: {
        if case .sessionCompleted(let rec) = $0 {
            return rec.type == .focus && rec.completed && rec.pomodoroIndex == 1 && rec.mode == .pomodoro
        }
        return false
    })
    check(hasShowPanel && hasSessionCompleted && s.isPanelVisible, "Test 1b: Focus #1 ends at 25m, emits completed record and short break (5m)")
}

// Test 2: Long break triggers on 4th Pomodoro (Focus #4 -> Long Break)
do {
    let s = BreakScheduler(
        now: t0,
        mode: .pomodoro,
        focusDuration: 20 * 60,
        shortBreakDuration: 5 * 60,
        longBreakDuration: 15 * 60,
        longBreakInterval: 4,
        autoStartNextPhase: true
    )

    var curTime = t0
    // Simulate 3 full cycles
    for idx in 1...3 {
        // Run focus
        curTime = curTime.addingTimeInterval(20 * 60)
        _ = s.evaluate(now: curTime, signals: activeSignals)
        // Run break
        curTime = curTime.addingTimeInterval(5 * 60)
        _ = s.evaluate(now: curTime, signals: activeSignals)
        check(s.currentPomodoroIndex == idx + 1, "Test 2: Pomodoro cycle advanced to #\(idx + 1)")
    }

    // Now on Focus #4
    check(s.currentPomodoroIndex == 4, "Test 2a: Currently on Focus #4")
    curTime = curTime.addingTimeInterval(20 * 60)
    let at4thDue = s.evaluate(now: curTime, signals: activeSignals)

    let is4thLongBreak = at4thDue.contains(where: {
        if case .showPanel(let dur, let isLong, let idx, let mode) = $0 {
            return dur == 15 * 60 && isLong && idx == 4 && mode == .pomodoro
        }
        return false
    })
    check(is4thLongBreak, "Test 2b: 4th Pomodoro triggers Long Break (15m, isLongBreak = true)")
}

// Test 3: Auto-pause on idle (>= 5 minutes), preserves remaining focus time
do {
    let s = BreakScheduler(
        now: t0,
        focusDuration: 25 * 60,
        idleResetThreshold: 5 * 60
    )

    // User is active for 10 minutes, then idle for 5 minutes (at t0 + 15m)
    let at15m = s.evaluate(now: t0.addingTimeInterval(15 * 60), signals: SystemSnapshot(idleSeconds: 300))
    check(at15m.isEmpty && !s.isPanelVisible, "Test 3a: Panel stays hidden when idle >= 5m")
    if case .focusPaused(let remaining, let idx, let reason) = s.phase {
        check(reason == .idle && idx == 1, "Test 3b: Phase entered .focusPaused with reason .idle")
        check(abs(remaining - 15 * 60) < 2, "Test 3c: Preserves remaining focus time (~15 min, got \(remaining)s)")
    } else {
        check(false, "Test 3b: Expected .focusPaused phase, got \(s.phase)")
    }

    // User returns at t0 + 25m (idleSeconds drops to 0)
    let returnTime = t0.addingTimeInterval(25 * 60)
    let returned = s.evaluate(now: returnTime, signals: activeSignals)
    check(returned.isEmpty, "Test 3d: No effects immediately on return")
    if case .focus(_, let dueAt, _) = s.phase {
        let expectedDue = returnTime.addingTimeInterval(15 * 60)
        check(abs(dueAt.timeIntervalSince(expectedDue)) < 2, "Test 3e: Focus resumes with 15 minutes left")
    } else {
        check(false, "Test 3e: Focus did not resume on return")
    }
}

// Test 4: Screen locked / asleep pauses focus and resumes on unlock
do {
    let s = BreakScheduler(now: t0, focusDuration: 25 * 60)

    // Lock screen at 15m
    let lockEval = s.evaluate(now: t0.addingTimeInterval(15 * 60), signals: SystemSnapshot(isLockedOrAsleep: true))
    check(lockEval.isEmpty && !s.isPanelVisible, "Test 4a: Hidden on screen lock")
    if case .focusPaused(let rem, _, let reason) = s.phase {
        check(reason == .lockedOrAsleep && abs(rem - 10 * 60) < 2, "Test 4b: Paused with 10m left on lock")
    } else {
        check(false, "Test 4b: Expected .focusPaused on lock")
    }

    // Unlock at 30m
    let unlockTime = t0.addingTimeInterval(30 * 60)
    let unlockEval = s.evaluate(now: unlockTime, signals: activeSignals)
    check(unlockEval.isEmpty, "Test 4c: No effects on unlock")
    if case .focus(_, let dueAt, _) = s.phase {
        check(abs(dueAt.timeIntervalSince(unlockTime.addingTimeInterval(10 * 60))) < 2, "Test 4d: Resumes with remaining 10 minutes")
    } else {
        check(false, "Test 4d: Expected .focus to resume after unlock")
    }
}

// Test 5: Mic in use when focus ends -> postponed until mic release
do {
    let s = BreakScheduler(now: t0, focusDuration: 25 * 60, micRecheckInterval: 60)
    let dueTime = t0.addingTimeInterval(25 * 60)
    let atDueWithMic = s.evaluate(now: dueTime, signals: SystemSnapshot(isMicInUse: true))
    check(atDueWithMic.isEmpty && !s.isPanelVisible, "Test 5a: Break postponed when mic is in use")

    let at60s = s.evaluate(now: dueTime.addingTimeInterval(60), signals: SystemSnapshot(isMicInUse: false))
    let breakShown = at60s.contains(where: {
        if case .showPanel = $0 { return true }
        return false
    })
    check(breakShown && s.isPanelVisible, "Test 5b: Break shown after mic released at recheck")
}

// Test 6: Skip and Snooze
do {
    let s = BreakScheduler(now: t0, focusDuration: 25 * 60, snoozeDuration: 5 * 60)
    let dueTime = t0.addingTimeInterval(25 * 60)
    _ = s.evaluate(now: dueTime, signals: activeSignals)
    check(s.isPanelVisible, "Test 6a: Panel visible during break")

    let snoozeEffects = s.snooze(now: dueTime)
    check(!s.isPanelVisible && snoozeEffects.contains(.closePanel(completed: false)), "Test 6b: Snooze closes break panel")
    if case .focus(_, let dueAt, _) = s.phase {
        check(dueAt == dueTime.addingTimeInterval(5 * 60), "Test 6c: Snooze gives 5 more minutes of focus")
    } else {
        check(false, "Test 6c: Expected .focus phase after snooze")
    }
}

// Test 7: Break Reminder Mode (Continuous 100% automatic, Eye Rest, no long breaks)
do {
    let s = BreakScheduler(
        now: t0,
        mode: .breakReminder,
        focusDuration: 20 * 60,
        shortBreakDuration: 2 * 60
    )
    check(s.statusSymbolName(now: t0) == "eye", "Test 7a: Uses 'eye' icon in Break Reminder mode")
    check(s.statusText(now: t0) == "Next break in 20 min", "Test 7b: Status shows simple 'Next break in 20 min'")

    // After 20m of work -> break shown
    let at20m = s.evaluate(now: t0.addingTimeInterval(20 * 60), signals: activeSignals)
    let hasEyeBreak = at20m.contains(where: {
        if case .showPanel(let dur, let isLong, _, let mode) = $0 {
            return dur == 2 * 60 && !isLong && mode == .breakReminder
        }
        return false
    })
    check(hasEyeBreak && s.isPanelVisible, "Test 7c: Shows 2-min eye rest break panel")

    // After 2m break ends -> ALWAYS resumes next 20m work automatically without requiring clicks!
    let at22m = s.evaluate(now: t0.addingTimeInterval(22 * 60), signals: activeSignals)
    check(!s.isPanelVisible, "Test 7d: Break panel closes automatically at 2:00")
    if case .focus(_, let dueAt, _) = s.phase {
        check(dueAt == t0.addingTimeInterval(42 * 60), "Test 7e: Next 20-minute work interval starts automatically without manual click")
    } else {
        check(false, "Test 7e: Expected .focus phase to restart automatically in Break Reminder mode")
    }
}

// Test 8: History written before `mode` existed still decodes (as Pomodoro)
do {
    let legacy = """
    [{"actualDuration":1500.1,"completed":true,"endedAt":815498931.08,"id":"DA6B3454-02F8-4951-99CB-B30042219520",
      "plannedDuration":1200,"pomodoroIndex":1,"startedAt":815497430.97,"type":"focus"}]
    """
    let recs = try? JSONDecoder().decode([SessionRecord].self, from: Data(legacy.utf8))
    check(recs?.count == 1 && recs?.first?.mode == .pomodoro, "Test 8a: Legacy record without 'mode' decodes as .pomodoro")
    if let rec = recs?.first, let data = try? JSONEncoder().encode([rec]),
       let back = try? JSONDecoder().decode([SessionRecord].self, from: data) {
        check(back == [rec], "Test 8b: Record round-trips with 'mode' written")
    } else {
        check(false, "Test 8b: Record round-trips with 'mode' written")
    }
}

// Test 9: Foreground-app stretches
do {
    let t0 = Date(timeIntervalSince1970: 1_793_800_000)
    var d = DayActivity(day: DayActivity.dayKey(for: t0))
    d.add(app: "Word", bundleId: "com.microsoft.Word", at: t0, step: 60)
    d.add(app: "Word", bundleId: "com.microsoft.Word", at: t0.addingTimeInterval(60), step: 60)
    d.add(app: "Word", bundleId: "com.microsoft.Word", at: t0.addingTimeInterval(121), step: 60)
    check(d.apps.count == 1 && d.apps[0].end == t0.addingTimeInterval(181), "Test 9a: Same app on consecutive samples extends one stretch")
    d.add(app: "Claude", bundleId: "com.anthropic.claudefordesktop", at: t0.addingTimeInterval(180), step: 60)
    check(d.apps.count == 2 && d.apps[1].start == t0.addingTimeInterval(181), "Test 9b: Switching app starts a new stretch, never before the last one ends")
    d.add(app: "Claude", bundleId: "com.anthropic.claudefordesktop", at: t0.addingTimeInterval(900), step: 60)
    check(d.apps.count == 3, "Test 9c: A gap (idle or locked) starts a new stretch even for the same app")
    let m = d.minutesByApp()
    check(m.first?.app == "Word" && m.first?.minutes == 3 && m.last?.minutes == 2, "Test 9d: Minutes per app, largest first")
    if let data = try? DayActivity.makeEncoder().encode(d),
       let back = try? DayActivity.makeDecoder().decode(DayActivity.self, from: data) {
        check(back.apps.count == 3 && abs(back.apps[0].start.timeIntervalSince(d.apps[0].start)) < 1, "Test 9e: Day file round-trips with local timestamps")
        check(String(data: data, encoding: .utf8)?.contains("Z\"") == false, "Test 9f: Timestamps carry no zone suffix")
    } else {
        check(false, "Test 9e: Day file round-trips with local timestamps")
    }
}

// Test 10: Screen log and the day's figures
do {
    let log = """
    2026-11-04 09:13:02 +0100 Notification       \tDisplay is turned on
    2026-11-04 12:39:10 +0100 Sleep              \tEntering Sleep state due to 'Idle Sleep'
    2026-11-04 14:00:00 +0100 Notification       \tDisplay is turned on
    2026-11-04 14:15:00 +0100 Notification       \tDisplay is turned off
    2026-11-04 14:16:00 +0100 Notification       \tDisplay is turned on
    2026-11-04 14:20:00 +0100 Notification       \tDisplay is turned on
    2026-11-04 15:00:00 +0100 Assertions         \tsomething else
    2026-11-04 15:10:00 +0100 Start              \tpowerd process is started
    2026-11-04 15:30:00 +0100 Notification       \tDisplay is turned on
    garbage line
    """
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.dateFormat = "yyyy-MM-dd HH:mm"
    let at = { f.date(from: "2026-11-04 " + $0)! }
    let iv = ScreenLog.parse(log, now: at("16:00"))
    check(iv.count == 4, "Test 10a: Four screen-on stretches (a second 'on' does not open a new one)")
    check(iv.count == 4 && iv[0].start == at("09:13").addingTimeInterval(2) && iv[1].end == at("14:15"), "Test 10b: Off and sleep close a stretch")
    check(iv.count == 4 && iv[2].end == at("15:00") && !iv[2].ongoing, "Test 10c: A restart closes the open stretch at the last event before it")
    check(iv.count == 4 && iv[3].ongoing && iv[3].end == at("16:00"), "Test 10d: A stretch still open runs to now and is ongoing")

    let screen = [ScreenInterval(start: at("09:00"), end: at("10:00")), ScreenInterval(start: at("11:00"), end: at("12:00"), ongoing: true)]
    let breaks = [(at("09:50"), at("10:10")), (at("10:30"), at("10:40"))]
    let m = ScreenLog.metrics(day: "2026-11-04", screen: screen, breaks: breaks)
    check(m?.screenMinutes == 120 && m?.breakMinutes == 10 && m?.netMinutes == 110, "Test 10e: Net work = screen on minus the part of breaks that fell while it was on")
    check(m?.start == at("09:00") && m?.ongoing == true, "Test 10f: Start is the first stretch; no end while the last one is ongoing")
    check(ScreenLog.metrics(day: "x", screen: [], breaks: []) == nil, "Test 10g: No screen, no figures")

    let night = [ScreenInterval(start: at("23:30"), end: at("23:30").addingTimeInterval(3600))]
    let byDay = ScreenLog.splitByDay(night)
    check(byDay["2026-11-04"]?.first?.end == f.date(from: "2026-11-05 00:00") && byDay["2026-11-05"]?.count == 1, "Test 10h: A stretch across midnight is cut in two days")
}

// Test 11: Check-ins keep the page's format
do {
    let json = """
    [{"id":"202611041300","opened":"2026-11-04","aim":"Understand 3.2.2","reached":"yes","closed":"2026-11-04","extra":"kept"},
     {"id":"202611041700","opened":"2026-11-04T17:00","aim":"Build the window"}]
    """
    let rows = Checkins.decode(Data(json.utf8)) ?? []
    check(rows.count == 2 && (Checkins.openOne(rows)?["id"] as? String) == "202611041700", "Test 11a: The open session is the last one not closed")
    let closed = Checkins.merge(rows, fields: ["id": "202611041700", "reached": "partly", "calm": 4, "closed": "2026-11-04T18:00"])
    check(Checkins.openOne(closed) == nil && Checkins.closed(closed).count == 2, "Test 11b: Closing merges into the same row")
    check((closed[1]["aim"] as? String) == "Build the window" && (closed[1]["calm"] as? Int) == 4, "Test 11c: Merge keeps the earlier fields")
    let aside = Checkins.merge(rows, fields: ["id": "202611041700", "setAside": true])
    check(Checkins.openOne(aside) == nil && Checkins.closed(aside).count == 1, "Test 11d: An aim set aside is neither open nor closed")
    let added = Checkins.merge(rows, fields: ["id": "202611030900", "opened": "2026-11-03T09:00", "aim": "Early"])
    check(added.count == 3 && (added[0]["id"] as? String) == "202611030900", "Test 11e: A new row is added and the list stays sorted by opened")
    if let data = Checkins.encode(closed), let back = Checkins.decode(data) {
        check((back[0]["extra"] as? String) == "kept", "Test 11f: Fields this code does not know survive a save")
    } else {
        check(false, "Test 11f: Fields this code does not know survive a save")
    }
    let d = Date(timeIntervalSince1970: 1_793_800_000)
    check(Checkins.id(for: d) == Checkins.stamp(d).filter(\.isNumber) && Checkins.id(for: d).count == 12, "Test 11g: Id is the opened stamp without separators")
    check(AppMode.pomodoro.displayName == "Pomodoro" && AppMode.breakReminder.displayName == "Promemoria", "Test 11h: Mode names are Pomodoro and Promemoria")
}

// Test 12: Ambiti from Claude's working directory and from the app in front
do {
    check(Ambiti.fromCwd("/Users/x/Projects/twl/Sources/TWL") == "twl", "Test 12a: A project subfolder is its ambito")
    check(Ambiti.fromCwd("/Users/x/Projects/time-well-spent") == "twl" && Ambiti.fromCwd("/Users/x/Projects/game/app") == "game", "Test 12b: time-well-spent counts as twl; other projects keep their folder name")
    check(Ambiti.fromCwd("/Users/x/Projects") == nil && Ambiti.fromCwd("/Users/x/Projects/.claude/skills") == nil && Ambiti.fromCwd("/tmp") == nil, "Test 12c: Root, hidden folders and outside places say nothing")

    let transcript = """
    {"type":"user","cwd":"/Users/x/Projects","timestamp":"2026-11-04T17:00:00.000Z"}
    {"type":"assistant","cwd":"/Users/x/Projects/blog","timestamp":"2026-11-04T17:02:00.000Z"}
    {"type":"assistant","cwd":"/Users/x/Projects/blog","timestamp":"2026-11-04T17:03:00Z"}
    {"type":"assistant","cwd":"/Users/x/Projects/twl","timestamp":"2026-11-04T17:20:00.000Z"}
    {"type":"summary","summary":"no time here"}
    """
    let st = Ambiti.stamps(transcript: transcript, projectDir: "-Users-x-Projects")
    check(st.count == 4 && st[0].ambito == "blog" && st[3].ambito == "twl", "Test 12d: Root lines take the transcript's main project; lines without a timestamp are skipped")
    check(Ambiti.stamps(transcript: transcript, projectDir: "-Users-x-Projects-Focus").allSatisfy { $0.ambito == "focus" }, "Test 12e: A focus transcript is all focus")
    check(Ambiti.stamps(transcript: #"{"cwd":"/Users/x/Projects","timestamp":"2026-11-04T17:00:00Z"}"#, projectDir: "p").first?.ambito == "altro", "Test 12f: Only the root seen: altro")

    let bl = Ambiti.blocks(st)
    check(bl.count == 2 && bl[0].ambito == "blog" && bl[0].end.timeIntervalSince(bl[0].start) == 180, "Test 12g: Stamps under 5 min apart form one block per ambito")

    let base = Ambiti.parseTime("2026-11-04T17:00:00Z")!
    let at = { (m: Double) in base.addingTimeInterval(m * 60) }
    let apps = [
        AppInterval(app: "Code", bundleId: "com.microsoft.VSCode", start: at(0), end: at(5)),           // 0-3 blog (+1 min margin to 4), then 1 unassigned
        AppInterval(app: "Antigravity", bundleId: "com.google.antigravity", start: at(5), end: at(8)),  // antigravity
        AppInterval(app: "Messages", bundleId: "com.apple.MobileSMS", start: at(19), end: at(21)),     // never inherits
        AppInterval(app: "Code", bundleId: "com.microsoft.VSCode", start: at(30), end: at(32)),        // no session active
    ]
    let byAmbito = Dictionary(uniqueKeysWithValues: Ambiti.minutesByAmbito(apps: apps, blocks: bl).map { ($0.ambito, $0.minutes) })
    check(byAmbito["blog"] == 4 && byAmbito["antigravity"] == 3, "Test 12h: VS Code takes the active session's ambito; Antigravity is its own")
    check(byAmbito[Ambiti.unassigned] == 5 && byAmbito["twl"] == nil, "Test 12i: Other apps and minutes with no session are non attribuito")
}

// Test 13: Roadmap read from twl-roadmap.py's file
do {
    let json = """
    {"updated":"2026-11-12T15:40","start":"2026-11-12","source":"x","phases":[],
     "plan":[{"day":"2026-11-12","words":189},{"day":"2026-11-13","words":378},{"day":"2026-11-14","words":568}],
     "written":[{"day":"2026-11-12","words":367},{"day":"2026-11-13","words":500}],
     "chapters":[{"id":"2","title":"Ch. 2","target":3600,"words":1697,"due":"2026-11-23","status":"in corso"}],
     "milestones":[{"date":"2026-11-23","label":"Ch. 2 a Derchi"},{"date":"2027-03-15","label":"Discussione"}]}
    """
    let r = Roadmap.decode(Data(json.utf8))
    check(r != nil && r!.chapters.first?.words == 1697, "Test 13a: The file decodes, unknown keys ignored")
    if let r = r {
        check(r.planned(by: "2026-11-11") == 0 && r.planned(by: "2026-11-13") == 378 && r.planned(by: "2027-02-01") == 568, "Test 13b: Plan is 0 before the start, the total after the end")
        check(r.lead(on: "2026-11-12") == 178 && r.lead(on: "2026-11-14") == -68, "Test 13c: Lead is written minus planned; a day with no count keeps the last one")
        check(r.writtenOn("2026-11-12") == 367 && r.writtenOn("2026-11-13") == 133 && r.writtenOn("2026-11-14") == 0, "Test 13d: Words of one day")
        check(r.nextMilestone(from: "2026-11-24")?.label == "Discussione" && Roadmap.days(from: "2026-11-12", to: "2026-11-23") == 11, "Test 13e: Next milestone and days left")
    }
}

// Test 20: The chapter to aim at follows the plan's phase (25 nov)
do {
    let json = """
    {"updated":"x","start":"2026-11-12","plan":[],"written":[],"milestones":[],
     "phases":[{"label":"Ch. 2","from":"2026-11-12","to":"2026-11-23","words":1},{"label":"Ch. 4","from":"2026-11-24","to":"2026-12-18","words":1},
               {"label":"pausa","from":"2026-12-19","to":"2026-12-27","words":0},{"label":"Ch. 5","from":"2026-12-28","to":"2027-01-07","words":1}],
     "chapters":[{"id":"2","title":"Ch. 2","target":1,"words":1,"due":"2026-11-23","status":"in corso"},
                 {"id":"4","title":"Ch. 4","target":1,"words":0,"due":"2026-12-18","status":"in corso"},
                 {"id":"5","title":"Ch. 5","target":1,"words":0,"due":"2027-01-07","status":"da iniziare"}]}
    """
    if let r = Roadmap.decode(Data(json.utf8)) {
        check(r.currentChapter(on: "2026-11-20")?.id == "2" && r.currentChapter(on: "2026-11-25")?.id == "4", "Test 20a: The chapter of today's phase, even with an earlier one still in corso")
        check(r.currentChapter(on: "2026-12-22")?.id == "5", "Test 20b: In a pause, the next phase's chapter")
        var noPhases = r; noPhases.phases = nil
        check(noPhases.currentChapter(on: "2026-11-25")?.id == "4", "Test 20c: Without phases, the open chapter with the nearest due date ahead")
    } else { check(false, "Test 20: decode") }
}

// Test 14: Hours, compared on the same weekdays
do {
    // Thu 12 Nov 2026; Monday is 9 Nov; last week's same days are 2-5 Nov.
    let days = [
        DayHours(day: "2026-11-02", minutes: ["focus": 100]),
        DayHours(day: "2026-11-05", minutes: ["focus": 200, "twl": 50]),
        DayHours(day: "2026-11-06", minutes: ["focus": 999]),          // Friday: outside the same-days window
        DayHours(day: "2026-11-09", minutes: ["focus": 300, "non attribuito": 30]),
        DayHours(day: "2026-11-11", minutes: ["focus": 60]),
        DayHours(day: "2026-11-12", minutes: ["focus": 120, "blog": 60]),
    ]
    check(HoursSummary.weekStart("2026-11-12") == "2026-11-09" && HoursSummary.weekStart("2026-11-15") == "2026-11-09", "Test 14a: The week starts on Monday (Sunday belongs to the week before it)")
    let w = HoursSummary.weekToDate(days, today: "2026-11-12")
    check(w.now == 570 && w.before == 350 && w.change == 220, "Test 14b: This week to date against the same weekdays last week")
    check(HoursSummary.weekToDate(days, today: "2026-11-12", focusOnly: true) == HoursSummary.Pair(now: 480, before: 300), "Test 14c: Focus only")
    check(HoursSummary.average(days, before: "2026-11-12") == 410, "Test 14d: Average over active days of the 7 before today (5-11 Nov: 250, 999, 330, 60), today excluded")
    let last = HoursSummary.lastDays(days, today: "2026-11-12", n: 14)
    check(last.count == 14 && last.first?.day == "2026-10-30" && last.last?.total == 180 && last[12].total == 60 && last[11].total == 0, "Test 14e: Fourteen days, empty ones filled with zero")
}

// Test 15: Weekly recap
do {
    let days = [
        DayHours(day: "2026-11-09", minutes: ["focus": 300, "altro": 30]),
        DayHours(day: "2026-11-15", minutes: ["focus": 60]),
        DayHours(day: "2026-11-16", minutes: ["focus": 999]),
    ]
    let w = HoursSummary.week(days, monday: "2026-11-09")
    check(w.count == 7 && w.first?.day == "2026-11-09" && w.last?.day == "2026-11-15" && w.map(\.total).reduce(0, +) == 390, "Test 15a: A week runs Monday to Sunday, the next Monday excluded")
    check(HoursSummary.shift("2026-11-09", by: -7) == "2026-11-02" && HoursSummary.shift("2026-12-28", by: 6) == "2027-01-03", "Test 15b: Shifting days crosses months and years")
    check(HoursSummary.sum(days, from: "2026-11-09", to: "2026-11-15", focusOnly: true) == 360, "Test 15c: Focus minutes of a range")
    let json = """
    {"updated":"x","start":"2026-11-12","plan":[{"day":"2026-11-12","words":189},{"day":"2026-11-13","words":378},{"day":"2026-11-16","words":946}],
     "written":[{"day":"2026-11-12","words":367},{"day":"2026-11-14","words":700}],"chapters":[],"milestones":[]}
    """
    if let r = Roadmap.decode(Data(json.utf8)) {
        check(r.writtenBetween("2026-11-09", "2026-11-15", dayBefore: "2026-11-08") == 700 && r.plannedBetween("2026-11-09", "2026-11-15", dayBefore: "2026-11-08") == 378, "Test 15d: Words written and planned in one week")
    } else { check(false, "Test 15d: decode") }
}

// Test 16: Days before the app samples, from Claude sessions only
do {
    let base = Ambiti.parseTime("2026-10-20T08:00:00Z")!
    let at = { (m: Double) in base.addingTimeInterval(m * 60) }
    let blocks = [
        Ambiti.Block(start: at(0), end: at(10), ambito: "focus"),       // 0-10 (+1 margin) = 11 min
        Ambiti.Block(start: at(5), end: at(7), ambito: "jobs"),    // overlaps: started last, wins 5-8
        Ambiti.Block(start: at(100), end: at(100), ambito: "focus"),    // a single line: 1 min
    ]
    let m = Ambiti.minutesFromBlocks(blocks, dayStart: at(-60), dayEnd: at(300))
    check(m["jobs"] == 3 && m["focus"] == 8 + 1, "Test 16a: Minutes from blocks, each minute counted once, the later session winning")
    check(Ambiti.minutesFromBlocks(blocks, dayStart: at(200), dayEnd: at(300)).isEmpty, "Test 16b: A day with no session has no minutes")

    let days = [
        DayHours(day: "2026-11-02", minutes: ["focus": 100], claudeOnly: true),
        DayHours(day: "2026-11-05", minutes: ["focus": 200]),
        DayHours(day: "2026-11-09", minutes: ["focus": 300]),
        DayHours(day: "2026-11-11", minutes: ["focus": 60]),
    ]
    check(!HoursSummary.weekToDate(days, today: "2026-11-12").comparable, "Test 16c: A week against one with Claude-only days is not comparable")
    check(HoursSummary.weekToDate(days, today: "2026-11-19").comparable, "Test 16d: Two weeks measured the same way are comparable")
    check(HoursSummary.average(days, before: "2026-11-06") == 200, "Test 16e: Claude-only days stay out of the average")
    let old = try? JSONDecoder().decode(DayHours.self, from: Data(#"{"day":"2026-11-05","minutes":{"focus":1}}"#.utf8))
    check(old?.claudeOnly == false, "Test 16f: Cached days written before the flag read as measured at the Mac")
}

// Test 17: The day plan (Master Plan in time slots)
do {
    let study = PlanBlock(start: 9 * 60, end: 12 * 60, name: "Focus da solo", color: "blue")
    let lunch = PlanBlock(start: 12 * 60 + 30, end: 13 * 60 + 30, name: "Pranzo", color: "gray")
    var p = DayPlan(modello: ["3": [study, lunch]])   // Wednesday
    check(DayPlan.weekday("2026-11-16") == "1" && DayPlan.weekday("2026-11-18") == "3" && DayPlan.weekday("2026-11-22") == "7", "Test 17a: Weekdays run 1 Monday to 7 Sunday")
    check(p.blocks(for: "2026-11-18") == [study, lunch] && !p.isOwn("2026-11-18") && p.blocks(for: "2026-11-19").isEmpty, "Test 17b: A day with no plan of its own shows its weekday's model")
    let claude = PlanBlock(start: 11 * 60, end: 13 * 60, name: "Focus con Claude", color: "purple")
    p = p.adding(claude, to: "2026-11-18")!
    let day = p.blocks(for: "2026-11-18")
    check(p.isOwn("2026-11-18") && day.count == 3 && day[0].end == 11 * 60 && day[1] == claude && day[2].start == 13 * 60 && day[2].end == 13 * 60 + 30, "Test 17c: A new block cuts the ones it overlaps")
    check(p.modello["3"] == [study, lunch] && p.blocks(for: "2026-11-25") == [study, lunch], "Test 17d: Editing a day leaves the model untouched")
    check(p.adding(PlanBlock(start: 600, end: 600, name: "x", color: "blue"), to: "2026-11-18") == nil, "Test 17e: An empty block is refused")
    let inside = p.adding(PlanBlock(start: 9 * 60 + 30, end: 10 * 60, name: "Pausa", color: "teal"), to: "2026-11-18")!.blocks(for: "2026-11-18")
    check(inside.count == 5 && inside[0].end == 9 * 60 + 30 && inside[2].start == 10 * 60 && inside[2].name == "Focus da solo", "Test 17f: A block inside another splits it in two")
    let removed = p.removing(claude, from: "2026-11-18")
    check(removed.blocks(for: "2026-11-18").count == 2, "Test 17g: Removing a block")
    check(p.savingAsModel("2026-11-18").blocks(for: "2026-11-25") == day && p.resetting("2026-11-18").blocks(for: "2026-11-18") == [study, lunch], "Test 17h: A day becomes its weekday's model; resetting brings the model back")
    let sums = DayPlan.minutesByName(day)
    check(sums.first?.name == "Focus da solo" && sums.first?.minutes == 120 && sums.count == 3, "Test 17i: Minutes per block name")
    let old = DayPlan.decode(Data(#"{"modello":{"1":[{"start":540,"end":600,"color":"mauve"}]}}"#.utf8))
    check(old?.giorni.isEmpty == true && old?.settimane.isEmpty == true && old?.modello["1"]?.first?.color == "gray" && old?.modello["1"]?.first?.name == "", "Test 17j: Missing fields and unknown colours read with a fallback")
    var w = DayPlan()
    w.settimane["2026-11-16"] = ["Prima bozza completa"]
    check(w.encoded().flatMap(DayPlan.decode) == w, "Test 17k: The file round-trips")
    check(PlanBlock.clock(9 * 60 + 5) == "09:05", "Test 17l: Clock format")
}

// Test 18: Plan alerts — when the day's blocks change (19 nov)
do {
    let a = PlanBlock(start: 9 * 60, end: 12 * 60, name: "Focus da solo", color: "blue")
    let lunch = PlanBlock(start: 12 * 60, end: 13 * 60, name: "Pranzo", color: "gray")
    let b = PlanBlock(start: 14 * 60, end: 17 * 60, name: "Focus con Claude", color: "purple")
    let all = PlanTransition.all(in: [b, a, lunch])
    check(all.map { $0.minute } == [540, 720, 780, 840, 1020], "Test 18a: One change per boundary, in order, whatever the file's order")
    let noon = PlanTransition.at(720, in: [a, lunch, b])
    check(noon?.ending == a && noon?.starting == lunch && noon?.message.title == "Ora: Pranzo" && noon?.message.detail == "12:00–13:00 · finito: Focus da solo", "Test 18b: Back-to-back blocks give one alert naming both")
    let gap = PlanTransition.at(780, in: [a, lunch, b])
    check(gap?.starting == nil && gap?.message.title == "Fine di Pranzo" && gap?.message.detail == "Libero fino alle 14:00", "Test 18c: A block followed by a gap says until when he is free")
    check(PlanTransition.at(1020, in: [a, lunch, b])?.message.detail == "Niente altro in piano oggi", "Test 18d: The last block says nothing else is planned")
    check(PlanTransition.at(600, in: [a, lunch, b]) == nil, "Test 18e: No alert in the middle of a block")
    let left = PlanBlock(start: 540, end: 600, name: "Focus da solo", color: "blue")
    let right = PlanBlock(start: 600, end: 720, name: "Focus da solo", color: "blue")
    check(PlanTransition.at(600, in: [left, right]) == nil, "Test 18f: Two pieces of the same block glued together are not a change")
    let today = DayPlan.decode(Data(#"{"giorni":{"2026-11-19":[{"start":580,"end":720,"name":"Focus da solo","color":"blue"}]}}"#.utf8))!.blocks(for: "2026-11-19")
    check(PlanTransition.all(in: today).map { $0.message.title } == ["Ora: Focus", "Fine di Focus"], "Test 18g: His plan of 19 nov gives a start and an end alert (old names read as Focus)")
}

// Test 19: Editable tags, one "Focus" (19 nov)
do {
    let old = DayPlan.decode(Data(#"{"giorni":{"2026-11-18":[{"start":540,"end":720,"name":"Focus con Claude","color":"purple"},{"start":720,"end":780,"name":"Focus da solo","color":"blue"},{"start":780,"end":840,"name":"Pranzo","color":"gray"}]},"modello":{"1":[{"start":540,"end":600,"name":"Focus da solo","color":"blue"}]}}"#.utf8))!
    check(old.etichette == PlanTag.defaults && old.etichette.first?.name == "Focus" && !old.etichette.contains { PlanTag.legacyFocusNames.contains($0.name) }, "Test 19a: A file without tags gets the defaults, with one Focus")
    let d = old.blocks(for: "2026-11-18")
    check(d.count == 2 && d[0] == PlanBlock(start: 540, end: 780, name: "Focus", color: "blue") && old.modello["1"]?.first?.name == "Focus", "Test 19b: The two old focus names become one Focus, glued back together")
    let saved = old.encoded().flatMap(DayPlan.decode)
    check(saved == old, "Test 19c: Tags round-trip in the file")
    let mine = DayPlan.decode(Data(#"{"etichette":[{"name":"Focus da solo","color":"blue"}],"giorni":{"2026-11-20":[{"start":540,"end":600,"name":"Focus da solo","color":"blue"}]}}"#.utf8))!
    check(mine.etichette.count == 1 && mine.blocks(for: "2026-11-20").first?.name == "Focus da solo", "Test 19d: A file with its own tags is left as he wrote it")
    var tags = old.etichette
    tags[0] = PlanTag(name: "Scrittura", color: "purple")
    tags.removeLast()
    let re = old.retagging(tags, renames: [(from: "Focus", to: tags[0]), (from: "Pranzo", to: PlanTag(name: "Pranzo", color: "yellow"))])!
    check(re.etichette.first == PlanTag(name: "Scrittura", color: "purple") && re.etichette.count == PlanTag.defaults.count - 1, "Test 19e: Renaming, recolouring and removing tags")
    check(re.blocks(for: "2026-11-18").map { $0.name } == ["Scrittura", "Pranzo"] && re.blocks(for: "2026-11-18")[1].color == "yellow" && re.modello["1"]?.first?.name == "Scrittura", "Test 19f: An edited tag changes its blocks on every day and in the model")
    check(old.retagging([PlanTag(name: "A", color: "blue"), PlanTag(name: "a ", color: "gray")], renames: []) == nil && old.retagging([PlanTag(name: " ", color: "blue")], renames: []) == nil, "Test 19g: Empty or repeated names are refused")
}

print("\nSelfTest summary:\(passedCount) passed, \(failedCount) failed.")
if failedCount > 0 {
    exit(1)
}
