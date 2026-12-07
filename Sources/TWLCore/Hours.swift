import Foundation

/// Active minutes of one day by ambito (from the app-in-front samples and Claude's sessions).
/// Closed days are cached in Application Support/TWL/giorni/ so the transcripts are read once.
public struct DayHours: Codable, Equatable {
    public var day: String
    public var minutes: [String: Int]
    /// True for days before TWL recorded the app in front (before `macSince`): only the time in
    /// Claude sessions is known, so these days undercount and are never compared with the others.
    public var claudeOnly: Bool

    /// First full day of app-in-front samples (TWL started recording at 17:58 on 4 Nov).
    public static let macSince = "2026-11-05"
    /// First day of Claude session logs on this Mac.
    public static let claudeSince = "2026-10-13"

    public init(day: String, minutes: [String: Int], claudeOnly: Bool = false) {
        self.day = day; self.minutes = minutes; self.claudeOnly = claudeOnly
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        day = try c.decode(String.self, forKey: .day)
        minutes = try c.decode([String: Int].self, forKey: .minutes)
        claudeOnly = try c.decodeIfPresent(Bool.self, forKey: .claudeOnly) ?? false
    }

    public var total: Int { minutes.values.reduce(0, +) }
    public var focus: Int { minutes["focus"] ?? 0 }
    public var other: Int { total - focus }
}

/// Comparisons for the "Ore" slide, all on the same footing: same weekdays, same kind of minutes.
public enum HoursSummary {
    public struct Pair: Equatable {
        public var now: Int
        public var before: Int
        /// False when one side has days measured from Claude sessions only and the other does not.
        public var comparable = true
        public var change: Int { now - before }
        public init(now: Int, before: Int, comparable: Bool = true) { self.now = now; self.before = before; self.comparable = comparable }
    }

    static func date(_ s: String) -> Date? { Roadmap.parse(s) }

    static func key(_ d: Date, _ cal: Calendar) -> String { DayActivity.dayKey(for: d, calendar: cal) }

    /// Monday of the week holding `day`.
    public static func weekStart(_ day: String, calendar: Calendar = .current) -> String? {
        var cal = calendar
        cal.firstWeekday = 2
        guard let d = date(day), let start = cal.dateInterval(of: .weekOfYear, for: d)?.start else { return nil }
        return key(start, cal)
    }

    /// This week from Monday to `today`, against the same weekdays of last week.
    public static func weekToDate(_ days: [DayHours], today: String, focusOnly: Bool = false, calendar: Calendar = .current) -> Pair {
        guard let mon = weekStart(today, calendar: calendar), let m = date(mon), let t = date(today),
              let prevMon = calendar.date(byAdding: .day, value: -7, to: m),
              let prevT = calendar.date(byAdding: .day, value: -7, to: t) else { return Pair(now: 0, before: 0) }
        let value: (DayHours) -> Int = { focusOnly ? $0.focus : $0.total }
        let sum: (String, String) -> Int = { a, b in days.filter { $0.day >= a && $0.day <= b }.map(value).reduce(0, +) }
        let (pa, pb) = (key(prevMon, calendar), key(prevT, calendar))
        return Pair(now: sum(mon, today), before: sum(pa, pb),
                    comparable: hasClaudeOnly(days, from: mon, to: today) == hasClaudeOnly(days, from: pa, to: pb))
    }

    /// Mean minutes over the days with any activity in the `n` days before `today` (today excluded).
    public static func average(_ days: [DayHours], before today: String, n: Int = 7, calendar: Calendar = .current) -> Int {
        guard let t = date(today), let from = calendar.date(byAdding: .day, value: -n, to: t) else { return 0 }
        let a = key(from, calendar)
        let active = days.filter { $0.day >= a && $0.day < today && $0.total > 0 && !$0.claudeOnly }
        return active.isEmpty ? 0 : Int((Double(active.map(\.total).reduce(0, +)) / Double(active.count)).rounded())
    }

    /// The day `n` days after `day` (negative goes back).
    public static func shift(_ day: String, by n: Int, calendar: Calendar = .current) -> String {
        guard let d = date(day), let s = calendar.date(byAdding: .day, value: n, to: d) else { return day }
        return key(s, calendar)
    }

    /// The seven days (Monday to Sunday) of the week starting `monday`, zero rows where there is no data.
    public static func week(_ days: [DayHours], monday: String, calendar: Calendar = .current) -> [DayHours] {
        lastDays(days, today: shift(monday, by: 6, calendar: calendar), n: 7, calendar: calendar)
    }

    /// Whether any day in the range was measured from Claude sessions only.
    public static func hasClaudeOnly(_ days: [DayHours], from: String, to: String) -> Bool {
        days.contains { $0.day >= from && $0.day <= to && $0.claudeOnly }
    }

    /// Minutes between two days, both included.
    public static func sum(_ days: [DayHours], from: String, to: String, focusOnly: Bool = false) -> Int {
        days.filter { $0.day >= from && $0.day <= to }.map { focusOnly ? $0.focus : $0.total }.reduce(0, +)
    }

    /// The last `n` days ending with `today`, with zero rows for days with no data.
    public static func lastDays(_ days: [DayHours], today: String, n: Int = 14, calendar: Calendar = .current) -> [DayHours] {
        guard let t = date(today) else { return [] }
        let byDay = Dictionary(days.map { ($0.day, $0) }, uniquingKeysWith: { a, _ in a })
        return (0..<n).reversed().compactMap { i in
            calendar.date(byAdding: .day, value: -i, to: t).map { key($0, calendar) }
        }.map { byDay[$0] ?? DayHours(day: $0, minutes: [:]) }
    }
}
