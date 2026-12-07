import Foundation

/// The writing-project roadmap, as `twl-roadmap.py` in the focus project writes it to
/// Application Support/TWL/roadmap.json: the plan (cumulative words to write since the start,
/// day by day), the words actually written at the end of each day, and each chapter's count.
public struct Roadmap: Codable, Equatable {
    public struct DayWords: Codable, Equatable {
        public var day: String
        public var words: Int
        public init(day: String, words: Int) { self.day = day; self.words = words }
    }
    public struct Chapter: Codable, Equatable {
        public var id: String
        public var title: String
        public var target: Int
        public var words: Int
        public var due: String
        public var status: String
    }
    public struct Phase: Codable, Equatable {
        public var label: String
        public var from: String
        public var to: String
        public var words: Int
    }
    public struct Milestone: Codable, Equatable {
        public var date: String
        public var label: String
    }

    public var updated: String
    public var start: String
    public var plan: [DayWords]
    public var written: [DayWords]
    public var chapters: [Chapter]
    public var milestones: [Milestone]
    public var phases: [Phase]?

    public static func decode(_ data: Data) -> Roadmap? { try? JSONDecoder().decode(Roadmap.self, from: data) }

    /// Words the plan expects by the end of `day` (0 before the start, the total after the end).
    public func planned(by day: String) -> Int {
        if let last = plan.last(where: { $0.day <= day }) { return last.words }
        return 0
    }

    /// Words written by the end of `day` (the latest count on or before it).
    public func written(by day: String) -> Int {
        written.last(where: { $0.day <= day })?.words ?? 0
    }

    /// Words written on `day` alone.
    public func writtenOn(_ day: String) -> Int {
        let before = written.last(where: { $0.day < day })?.words ?? 0
        return written(by: day) - before
    }

    /// Words written, and words the plan asked for, from `from` to `to` (both included).
    public func writtenBetween(_ from: String, _ to: String, dayBefore: String) -> Int { written(by: to) - written(by: dayBefore) }
    public func plannedBetween(_ from: String, _ to: String, dayBefore: String) -> Int { planned(by: to) - planned(by: dayBefore) }

    /// Positive = ahead of the plan, negative = behind, in words, at the end of `day`.
    public func lead(on day: String) -> Int { written(by: day) - planned(by: day) }

    /// Next milestone on or after `day`.
    public func nextMilestone(from day: String) -> Milestone? { milestones.first { $0.date >= day } }

    /// The phase holding `day` (a pause included), or the next one; the last after the end.
    public func phase(on day: String) -> Phase? {
        let ps = phases ?? []
        return ps.first { $0.from <= day && day <= $0.to } ?? ps.first { $0.from > day } ?? ps.last
    }

    /// The chapter to aim at on `day`: the one of the plan's phase holding it (after a pause,
    /// the next phase), matched by number ("Ch. 4" → id "4"), never one already sent. Without
    /// phases, the open chapter with the nearest due date not yet passed.
    public func currentChapter(on day: String) -> Chapter? {
        let open = chapters.filter { $0.status != "inviato" }
        let ps = phases ?? []
        let work = ps.filter { Roadmap.number($0.label) != nil }
        let phase = work.first { $0.from <= day && day <= $0.to } ?? work.first { $0.from > day }
        if let n = phase.flatMap({ Roadmap.number($0.label) }), let c = open.first(where: { $0.id == n }) { return c }
        return open.filter { $0.due >= day }.min { $0.due < $1.due } ?? open.first { $0.status == "in corso" }
    }

    /// "Ch. 4" → "4"; nil for a label with no chapter number (a pause).
    static func number(_ label: String) -> String? {
        let digits = label.drop { !$0.isNumber }.prefix { $0.isNumber }
        return digits.isEmpty ? nil : String(digits)
    }

    public var totalPlanned: Int { plan.last?.words ?? 0 }

    /// Whole days from `from` to `to` (yyyy-MM-dd), negative if `to` is earlier.
    public static func days(from: String, to: String) -> Int? {
        guard let a = parse(from), let b = parse(to) else { return nil }
        return Calendar.current.dateComponents([.day], from: a, to: b).day
    }

    public static func parse(_ s: String) -> Date? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f.date(from: s)
    }
}
