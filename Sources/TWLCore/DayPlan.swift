import Foundation

/// The Master Plan (his ADC course, 18 nov): a calendar in time slots, filled with coloured,
/// named blocks (studio, pranzo, allenamento…). Stored in Application Support/TWL/piano.json:
/// - `modello`: the usual week, one list of blocks per weekday ("1" Monday … "7" Sunday);
/// - `giorni`: the plan of a given day, once he edits it (otherwise the weekday's model shows);
/// - `settimane`: the 3–5 outcomes of a week, keyed by its Monday.
/// Every field is read with decodeIfPresent, so older or partial files stay readable.
public struct PlanBlock: Codable, Equatable, Hashable {
    /// Minutes from midnight.
    public var start: Int
    public var end: Int
    public var name: String
    /// One of `PlanBlock.colors`.
    public var color: String

    public static let colors = ["blue", "purple", "green", "orange", "teal", "pink", "yellow", "gray"]

    public init(start: Int, end: Int, name: String, color: String) {
        self.start = start; self.end = end; self.name = name; self.color = color
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        start = try c.decode(Int.self, forKey: .start)
        end = try c.decode(Int.self, forKey: .end)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        let col = try c.decodeIfPresent(String.self, forKey: .color) ?? "gray"
        color = Self.colors.contains(col) ? col : "gray"
    }

    public var minutes: Int { max(0, end - start) }

    /// "09:30"
    public static func clock(_ minutes: Int) -> String {
        String(format: "%02d:%02d", minutes / 60, minutes % 60)
    }
}

/// A ready-made name for a block, with its colour (editable; one "Focus" tag by default).
public struct PlanTag: Codable, Equatable, Hashable {
    public var name: String
    public var color: String

    public init(name: String, color: String) { self.name = name; self.color = color }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        let col = try c.decodeIfPresent(String.self, forKey: .color) ?? "gray"
        color = PlanBlock.colors.contains(col) ? col : "gray"
    }

    public static let defaults: [PlanTag] = [
        PlanTag(name: "Focus", color: "blue"), PlanTag(name: "Allenamento", color: "green"),
        PlanTag(name: "Lettura", color: "orange"), PlanTag(name: "Pranzo", color: "gray"),
        PlanTag(name: "Cena", color: "gray"), PlanTag(name: "Pausa", color: "teal"),
        PlanTag(name: "Altro", color: "pink"),
    ]

    /// The two focus names used until 19 nov, now one "Focus".
    public static let legacyFocusNames: Set<String> = ["Focus da solo", "Focus con Claude"]
}

public struct DayPlan: Codable, Equatable {
    public var modello: [String: [PlanBlock]]
    public var giorni: [String: [PlanBlock]]
    public var settimane: [String: [String]]
    /// The ready-made names he can pick, in his order.
    public var etichette: [PlanTag]

    public init(modello: [String: [PlanBlock]] = [:], giorni: [String: [PlanBlock]] = [:], settimane: [String: [String]] = [:], etichette: [PlanTag] = PlanTag.defaults) {
        self.modello = modello; self.giorni = giorni; self.settimane = settimane; self.etichette = etichette
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        modello = try c.decodeIfPresent([String: [PlanBlock]].self, forKey: .modello) ?? [:]
        giorni = try c.decodeIfPresent([String: [PlanBlock]].self, forKey: .giorni) ?? [:]
        settimane = try c.decodeIfPresent([String: [String]].self, forKey: .settimane) ?? [:]
        if let tags = try c.decodeIfPresent([PlanTag].self, forKey: .etichette) {
            etichette = tags
        } else {
            // A file from before the tags: "Focus da solo" and "Focus con Claude" become "Focus".
            etichette = PlanTag.defaults
            let focus = PlanTag(name: "Focus", color: "blue")
            modello = modello.mapValues { Self.merged($0, renaming: PlanTag.legacyFocusNames, to: focus) }
            giorni = giorni.mapValues { Self.merged($0, renaming: PlanTag.legacyFocusNames, to: focus) }
        }
    }

    /// Renames blocks, then glues back blocks of the same name and colour that touch.
    static func merged(_ list: [PlanBlock], renaming old: Set<String>, to tag: PlanTag) -> [PlanBlock] {
        var out: [PlanBlock] = []
        for var b in list.sorted(by: { $0.start < $1.start }) {
            if old.contains(b.name) { b.name = tag.name; b.color = tag.color }
            if let last = out.last, last.end == b.start, last.name == b.name, last.color == b.color {
                out[out.count - 1].end = b.end
            } else {
                out.append(b)
            }
        }
        return out
    }

    /// Replaces the tags. Each pair in `renames` says that blocks named `from` take the name and
    /// colour of `to`, in every day and in the model (a tag edited is edited everywhere).
    /// Nil if a name is empty or appears twice.
    public func retagging(_ tags: [PlanTag], renames: [(from: String, to: PlanTag)]) -> DayPlan? {
        let names = tags.map { $0.name.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard !names.contains(""), Set(names.map { $0.lowercased() }).count == names.count else { return nil }
        var out = self
        out.etichette = zip(tags, names).map { PlanTag(name: $1, color: $0.color) }
        let map = Dictionary(renames.map { ($0.from, PlanTag(name: $0.to.name.trimmingCharacters(in: .whitespacesAndNewlines), color: $0.to.color)) }, uniquingKeysWith: { a, _ in a })
        func apply(_ list: [PlanBlock]) -> [PlanBlock] {
            list.map { b in
                guard let t = map[b.name] else { return b }
                var c = b; c.name = t.name; c.color = t.color; return c
            }
        }
        out.modello = modello.mapValues(apply)
        out.giorni = giorni.mapValues(apply)
        return out
    }

    public static func decode(_ data: Data) -> DayPlan? { try? JSONDecoder().decode(DayPlan.self, from: data) }

    public func encoded() -> Data? {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try? e.encode(self)
    }

    /// "1" for Monday … "7" for Sunday, from a "yyyy-MM-dd" key.
    public static func weekday(_ day: String) -> String? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        guard let d = f.date(from: day) else { return nil }
        let w = Calendar(identifier: .gregorian).component(.weekday, from: d)   // 1 = Sunday
        return String((w + 5) % 7 + 1)
    }

    /// The day's own plan if he wrote one, otherwise the model of its weekday.
    public func blocks(for day: String) -> [PlanBlock] {
        if let own = giorni[day] { return own }
        return weekday(day).flatMap { modello[$0] } ?? []
    }

    /// Whether the day shows its own plan (true) or the weekday's model (false).
    public func isOwn(_ day: String) -> Bool { giorni[day] != nil }

    private func weekday(_ day: String) -> String? { Self.weekday(day) }

    /// Adds a block to a day, starting from what the day shows. Blocks that overlap it are cut
    /// around it (a later choice wins, as in a paper calendar). Nil if the block is empty.
    public func adding(_ b: PlanBlock, to day: String) -> DayPlan? {
        guard b.end > b.start, b.start >= 0, b.end <= 24 * 60 else { return nil }
        var out = self
        out.giorni[day] = Self.insert(b, into: blocks(for: day))
        return out
    }

    public func removing(_ b: PlanBlock, from day: String) -> DayPlan {
        var out = self
        var list = blocks(for: day)
        list.removeAll { $0 == b }
        out.giorni[day] = list
        return out
    }

    /// Makes the day's plan the model for its weekday.
    public func savingAsModel(_ day: String) -> DayPlan {
        guard let w = weekday(day) else { return self }
        var out = self
        out.modello[w] = blocks(for: day)
        return out
    }

    /// Drops the day's own plan, so the weekday's model shows again.
    public func resetting(_ day: String) -> DayPlan {
        var out = self
        out.giorni[day] = nil
        return out
    }

    static func insert(_ b: PlanBlock, into list: [PlanBlock]) -> [PlanBlock] {
        var out: [PlanBlock] = []
        for o in list {
            if o.end <= b.start || o.start >= b.end { out.append(o); continue }
            if o.start < b.start { var left = o; left.end = b.start; out.append(left) }
            if o.end > b.end { var right = o; right.start = b.end; out.append(right) }
        }
        out.append(b)
        return out.sorted { $0.start < $1.start }
    }

    /// Minutes per block name, largest first (a summary of the day, never a score).
    public static func minutesByName(_ list: [PlanBlock]) -> [(name: String, color: String, minutes: Int)] {
        var order: [String] = []
        var mins: [String: Int] = [:]
        var color: [String: String] = [:]
        for b in list {
            if mins[b.name] == nil { order.append(b.name); color[b.name] = b.color }
            mins[b.name, default: 0] += b.minutes
        }
        return order.map { ($0, color[$0] ?? "gray", mins[$0] ?? 0) }.sorted { $0.minutes > $1.minutes }
    }
}

/// A moment in the day where the plan changes: a block ends, a block starts, or both (19 nov,
/// his request: TWL tells him when the block he designed switches to the next task).
public struct PlanTransition: Equatable {
    /// Minutes from midnight.
    public var minute: Int
    public var ending: PlanBlock?
    public var starting: PlanBlock?
    /// The next block after `minute` when nothing starts now (for "free until 14:00").
    public var nextStart: Int?

    public init(minute: Int, ending: PlanBlock?, starting: PlanBlock?, nextStart: Int? = nil) {
        self.minute = minute; self.ending = ending; self.starting = starting; self.nextStart = nextStart
    }

    /// Every change in a day's blocks, in order. A block that runs on into one with the same
    /// name (a block cut in two and glued back) is not a change, so it is not announced.
    public static func all(in blocks: [PlanBlock]) -> [PlanTransition] {
        let list = blocks.filter { $0.end > $0.start }.sorted { $0.start < $1.start }
        let minutes = Set(list.flatMap { [$0.start, $0.end] }).sorted()
        var out: [PlanTransition] = []
        for m in minutes {
            let ending = list.last { $0.end == m }
            let starting = list.first { $0.start == m }
            if let e = ending, let s = starting, e.name == s.name { continue }
            // A block that ends inside another still running is not a change of task.
            if starting == nil, list.contains(where: { $0.start < m && $0.end > m }) { continue }
            let next = starting == nil ? list.first { $0.start > m }?.start : nil
            out.append(PlanTransition(minute: m, ending: ending, starting: starting, nextStart: next))
        }
        return out
    }

    /// The change that falls on this minute, if any.
    public static func at(_ minute: Int, in blocks: [PlanBlock]) -> PlanTransition? {
        all(in: blocks).first { $0.minute == minute }
    }

    /// Title and line for the banner, in Italian like the rest of the app.
    public var message: (title: String, detail: String) {
        if let s = starting {
            let range = "\(PlanBlock.clock(s.start))–\(PlanBlock.clock(s.end))"
            let was = ending.map { " · finito: \($0.name)" } ?? ""
            return ("Ora: \(s.name)", range + was)
        }
        let name = ending?.name ?? ""
        if let n = nextStart { return ("Fine di \(name)", "Libero fino alle \(PlanBlock.clock(n))") }
        return ("Fine di \(name)", "Niente altro in piano oggi")
    }
}
