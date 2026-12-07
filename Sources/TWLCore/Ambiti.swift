import Foundation

/// Ambiti (fase 4): which project the time at the Mac went to.
/// Claude's sessions say it through their working directory (`cwd` in the transcripts; only times
/// and paths are read, never text). Apps that do not say it themselves (VS Code, Terminal, browsers…)
/// take the ambito of the Claude session active in that minute. `registro.py` mirrors this logic.
public enum Ambiti {
    public static let unassigned = "non attribuito"
    public static let fallback = "altro"
    public static let gap: TimeInterval = 5 * 60

    /// Apps that are an ambito by themselves.
    public static let fixed: [String: String] = [
        "com.google.antigravity": "antigravity",
    ]

    /// Apps used for any project: they take the ambito of the active Claude session.
    public static let inheriting: Set<String> = [
        "com.microsoft.VSCode", "com.apple.Terminal", "com.googlecode.iterm2", "com.anthropic.claudefordesktop",
        "com.apple.Safari", "com.google.Chrome", "company.thebrowser.Browser", "org.mozilla.firefox", "com.brave.Browser",
        "com.apple.finder", "com.apple.Preview",
    ]

    static let roots = ["/Projects/"]
    static let aliases = ["time-well-spent": "twl"]

    /// The project a working directory belongs to; nil for the workspace root and places outside it.
    public static func fromCwd(_ cwd: String) -> String? {
        if cwd.contains("/Projects/Focus") { return "focus" }
        for root in roots {
            guard let r = cwd.range(of: root) else { continue }
            guard let first = cwd[r.upperBound...].split(separator: "/").first.map(String.init),
                  !first.hasPrefix(".") else { return nil }
            return aliases[first] ?? first
        }
        return nil
    }

    public struct Stamp: Equatable {
        public var time: Date
        public var ambito: String
        public init(time: Date, ambito: String) { self.time = time; self.ambito = ambito }
    }

    public struct Block: Equatable {
        public var start: Date
        public var end: Date
        public var ambito: String
        public init(start: Date, end: Date, ambito: String) { self.start = start; self.end = end; self.ambito = ambito }
    }

    /// One stamp per transcript line with a timestamp. A line whose `cwd` names a project gets it;
    /// the others (workspace root, no cwd) get the project seen most often in the same transcript,
    /// or `altro`. A transcript of the focus project is all `focus`.
    public static func stamps(transcript: String, projectDir: String) -> [Stamp] {
        let focus = projectDir.contains("Projects-Focus")
        var raw: [(Date, String?)] = []
        for line in transcript.split(separator: "\n", omittingEmptySubsequences: true) {
            guard let ts = field(line, "\"timestamp\":\""), let t = parseTime(ts) else { continue }
            raw.append((t, focus ? "focus" : field(line, "\"cwd\":\"").flatMap(fromCwd)))
        }
        var counts: [String: Int] = [:]
        for (_, a) in raw { if let a = a { counts[a, default: 0] += 1 } }
        let dominant = counts.max { $0.value < $1.value || ($0.value == $1.value && $0.key > $1.key) }?.key ?? fallback
        return raw.map { Stamp(time: $0.0, ambito: $0.1 ?? dominant) }
    }

    /// Stretches per ambito; stamps less than `gap` apart are joined.
    public static func blocks(_ stamps: [Stamp], gap: TimeInterval = gap) -> [Block] {
        var out: [Block] = []
        for (ambito, group) in Dictionary(grouping: stamps, by: { $0.ambito }) {
            var current: Block?
            for s in group.sorted(by: { $0.time < $1.time }) {
                if let c = current, s.time.timeIntervalSince(c.end) < gap {
                    current!.end = s.time
                } else {
                    if let c = current { out.append(c) }
                    current = Block(start: s.time, end: s.time, ambito: ambito)
                }
            }
            if let c = current { out.append(c) }
        }
        return out.sorted { ($0.start, $0.ambito) < ($1.start, $1.ambito) }
    }

    /// The ambito of one moment spent in `bundleId`.
    public static func ambito(bundleId: String, at t: Date, blocks: [Block]) -> String {
        if let a = fixed[bundleId] { return a }
        guard inheriting.contains(bundleId) else { return unassigned }
        let active = blocks.filter { $0.start <= t && t <= $0.end.addingTimeInterval(60) }
        return active.max { $0.start < $1.start }?.ambito ?? unassigned
    }

    /// Minutes per ambito over the app stretches, cut in one-minute slices; largest first.
    public static func minutesByAmbito(apps: [AppInterval], blocks: [Block]) -> [(ambito: String, minutes: Int)] {
        var totals: [String: TimeInterval] = [:]
        for a in apps {
            var t = a.start
            while t < a.end {
                let next = min(a.end, t.addingTimeInterval(60))
                let mid = t.addingTimeInterval(next.timeIntervalSince(t) / 2)
                totals[ambito(bundleId: a.bundleId, at: mid, blocks: blocks), default: 0] += next.timeIntervalSince(t)
                t = next
            }
        }
        return totals.map { ($0.key, Int(($0.value / 60).rounded())) }
            .filter { $0.1 > 0 }
            .sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0 < $1.0 }
    }

    /// Minutes per ambito from Claude sessions alone, for days with no app-in-front samples.
    /// A minute counts when a block is active in it (with the same 1-min margin as `ambito`);
    /// two sessions at once count once, for the one started last.
    public static func minutesFromBlocks(_ blocks: [Block], dayStart: Date, dayEnd: Date) -> [String: Int] {
        let relevant = blocks.filter { $0.end.addingTimeInterval(60) >= dayStart && $0.start < dayEnd }
        var out: [String: Int] = [:]
        var t = dayStart
        while t < dayEnd {
            let mid = t.addingTimeInterval(30)
            if let b = relevant.filter({ $0.start <= mid && mid <= $0.end.addingTimeInterval(60) }).max(by: { $0.start < $1.start }) {
                out[b.ambito, default: 0] += 1
            }
            t = t.addingTimeInterval(60)
        }
        return out
    }

    // MARK: - Parsing

    private static func field(_ line: Substring, _ key: String) -> String? {
        guard let r = line.range(of: key) else { return nil }
        guard let end = line[r.upperBound...].firstIndex(of: "\"") else { return nil }
        return String(line[r.upperBound..<end])
    }

    private static let isoFractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    private static let iso = ISO8601DateFormatter()

    public static func parseTime(_ s: String) -> Date? {
        isoFractional.date(from: s) ?? iso.date(from: s)
    }
}
