import Foundation

/// One stretch with the screen on.
public struct ScreenInterval: Equatable {
    public var start: Date
    public var end: Date
    public var ongoing: Bool

    public init(start: Date, end: Date, ongoing: Bool = false) {
        self.start = start
        self.end = end
        self.ongoing = ongoing
    }
}

/// The three figures the "Oggi" window shows. Same rules as `registro.py`:
/// start = first time the screen came on, end = last time it went off (nil while still on),
/// net work = screen on minus the breaks that fell while it was on.
public struct DayMetrics: Equatable {
    public var day: String
    public var start: Date
    public var end: Date?
    public var netMinutes: Int
    public var screenMinutes: Int
    public var breakMinutes: Int

    public var ongoing: Bool { end == nil }
}

public enum ScreenLog {
    private static let stamp: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return f
    }()

    /// Screen-on stretches from the text of `pmset -g log`. A restart closes an open stretch at
    /// the last event seen before it (registro.py refines this with `last`; here it is an estimate).
    public static func parse(_ log: String, now: Date) -> [ScreenInterval] {
        var out: [ScreenInterval] = []
        var on: Date?
        var lastSeen: Date?
        log.enumerateLines { line, _ in
            guard line.count >= 19, let t = stamp.date(from: String(line.prefix(19))) else { return }
            if line.contains("powerd process is started") {
                if let a = on { out.append(ScreenInterval(start: a, end: max(a, lastSeen ?? a))) }
                on = nil
            } else if line.contains("Display is turned on") {
                if on == nil { on = t }
            } else if line.contains("Display is turned off") || line.contains("Entering Sleep") {
                if let a = on { out.append(ScreenInterval(start: a, end: t)); on = nil }
            }
            lastSeen = t
        }
        if let a = on { out.append(ScreenInterval(start: a, end: max(a, now), ongoing: true)) }
        return out
    }

    /// Cuts stretches at local midnight and groups them by day key (yyyy-MM-dd).
    public static func splitByDay(_ intervals: [ScreenInterval], calendar: Calendar = .current) -> [String: [ScreenInterval]] {
        var days: [String: [ScreenInterval]] = [:]
        for iv in intervals {
            var a = iv.start
            while a < iv.end {
                let midnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: a)) ?? iv.end
                let cut = min(iv.end, midnight)
                days[DayActivity.dayKey(for: a, calendar: calendar), default: []]
                    .append(ScreenInterval(start: a, end: cut, ongoing: iv.ongoing && cut == iv.end))
                a = cut
            }
        }
        return days
    }

    /// Figures for one day. `breaks` are the timer's break records (any mode); only the part
    /// that overlaps a screen-on stretch is subtracted.
    public static func metrics(day: String, screen: [ScreenInterval], breaks: [(Date, Date)]) -> DayMetrics? {
        guard let first = screen.first, let last = screen.last else { return nil }
        let on = screen.reduce(0.0) { $0 + $1.end.timeIntervalSince($1.start) }
        var paused = 0.0
        for s in screen {
            for (c, d) in breaks {
                paused += max(0, min(s.end, d).timeIntervalSince(max(s.start, c)))
            }
        }
        let mins: (Double) -> Int = { Int(($0 / 60).rounded()) }
        return DayMetrics(day: day, start: first.start, end: last.ongoing ? nil : last.end,
                          netMinutes: mins(on - paused), screenMinutes: mins(on), breakMinutes: mins(paused))
    }
}
