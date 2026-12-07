import Foundation
import TWLCore

/// What the "Oggi" window shows. Figures come from `pmset -g log` (read only) and the timer's
/// breaks; apps from TWL's own activity file; check-ins from Application Support/TWL/checkins.json.
final class TodayModel: ObservableObject {
    @Published private(set) var today: DayMetrics?
    @Published private(set) var pastDays: [DayMetrics] = []
    @Published private(set) var appsToday: [(app: String, minutes: Int)] = []
    @Published private(set) var ambitiToday: [(ambito: String, minutes: Int)] = []
    @Published private(set) var checkins: [Checkins.Row] = []
    @Published private(set) var loaded = false
    @Published private(set) var checkinsReadable = true
    @Published private(set) var roadmap: Roadmap?
    @Published private(set) var roadmapProblem: String?
    @Published private(set) var hours: [DayHours] = []
    @Published private(set) var plan = DayPlan()
    @Published private(set) var planReadable = true

    private let support: URL
    private let checkinsURL: URL
    private let queue = DispatchQueue(label: "com.damiano.twl.today", qos: .userInitiated)

    init() {
        support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("TWL", isDirectory: true)
        checkinsURL = support.appendingPathComponent("checkins.json")
        try? FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
    }

    // MARK: - Figures

    func refresh(sessions: [SessionRecord]) {
        let breaks = sessions.filter { $0.type != .focus }.map { ($0.startedAt, $0.endedAt) }
        queue.async { [weak self] in
            guard let self = self else { return }
            let now = Date()
            let todayKey = DayActivity.dayKey(for: now)
            let byDay = ScreenLog.splitByDay(ScreenLog.parse(Self.pmsetLog(), now: now))
            let all = byDay.keys.sorted(by: >).compactMap { ScreenLog.metrics(day: $0, screen: byDay[$0] ?? [], breaks: breaks) }
            let day = self.loadActivity(todayKey)
            let apps = day?.minutesByApp().filter { $0.minutes > 0 } ?? []
            let ambiti = Ambiti.minutesByAmbito(apps: day?.apps ?? [], blocks: Ambiti.blocks(Self.claudeStamps(since: Calendar.current.startOfDay(for: now))))
            let rows = self.readCheckins()
            let plan = self.readPlan()
            var days = self.closedDayHours(before: todayKey)
            days.append(DayHours(day: todayKey, minutes: Dictionary(ambiti.map { ($0.ambito, $0.minutes) }, uniquingKeysWith: +)))
            DispatchQueue.main.async {
                self.hours = days
                self.today = all.first { $0.day == todayKey }
                self.pastDays = all.filter { $0.day != todayKey }
                self.appsToday = apps
                self.ambitiToday = ambiti
                if let rows = rows { self.checkins = rows }
                self.checkinsReadable = rows != nil
                if let plan = plan { self.plan = plan }
                self.planReadable = plan != nil
                self.loaded = true
            }
        }
    }

    private static func pmsetLog() -> String {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        p.arguments = ["-g", "log"]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return "" }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()   // read before waiting: the log is large
        p.waitUntilExit()
        return String(decoding: data, as: UTF8.self)
    }

    private func loadActivity(_ key: String) -> DayActivity? {
        let url = support.appendingPathComponent("attivita/\(key).json")
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? DayActivity.makeDecoder().decode(DayActivity.self, from: data)
    }

    /// Times and working directories from Claude Code's transcripts touched since `since` (read only, never text).
    private static func claudeStamps(since: Date) -> [Ambiti.Stamp] {
        let root = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/projects", isDirectory: true)
        guard let projects = try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) else { return [] }
        var out: [Ambiti.Stamp] = []
        for dir in projects {
            guard let files = FileManager.default.enumerator(at: dir, includingPropertiesForKeys: [.contentModificationDateKey]) else { continue }
            for case let f as URL in files where f.pathExtension == "jsonl" {
                guard let mod = try? f.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate, mod >= since,
                      let data = try? Data(contentsOf: f) else { continue }
                out += Ambiti.stamps(transcript: String(decoding: data, as: UTF8.self), projectDir: dir.lastPathComponent).filter { $0.time >= since }
            }
        }
        return out
    }

    // MARK: - Hours per day

    /// Closed days from the cache in giorni/; missing days are computed in one pass over Claude's
    /// transcripts, then frozen. Today is never cached. Days from `DayHours.macSince` use the
    /// app-in-front samples; earlier days (back to `DayHours.claudeSince`) the Claude sessions alone.
    private func closedDayHours(before todayKey: String) -> [DayHours] {
        let cacheDir = support.appendingPathComponent("giorni", isDirectory: true)
        try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
        var keys: [String] = []
        var k = DayHours.claudeSince
        while k < todayKey { keys.append(k); k = HoursSummary.shift(k, by: 1) }
        var out: [DayHours] = []
        var missing: [String] = []
        for k in keys {
            if let data = try? Data(contentsOf: cacheDir.appendingPathComponent("\(k).json")),
               let d = try? JSONDecoder().decode(DayHours.self, from: data),
               d.claudeOnly == (k < DayHours.macSince) {
                out.append(d)
            } else {
                missing.append(k)
            }
        }
        if let first = missing.first, let since = Roadmap.parse(first) {
            let blocks = Ambiti.blocks(Self.claudeStamps(since: since))
            let enc = JSONEncoder()
            enc.outputFormatting = [.prettyPrinted, .sortedKeys]
            for k in missing {
                let d: DayHours
                if k < DayHours.macSince {
                    guard let a = Roadmap.parse(k), let b = Roadmap.parse(HoursSummary.shift(k, by: 1)) else { continue }
                    d = DayHours(day: k, minutes: Ambiti.minutesFromBlocks(blocks, dayStart: a, dayEnd: b), claudeOnly: true)
                } else {
                    let apps = loadActivity(k)?.apps ?? []
                    d = DayHours(day: k, minutes: Dictionary(Ambiti.minutesByAmbito(apps: apps, blocks: blocks).map { ($0.ambito, $0.minutes) }, uniquingKeysWith: +))
                }
                out.append(d)
                if let data = try? enc.encode(d) { try? data.write(to: cacheDir.appendingPathComponent("\(k).json"), options: .atomic) }
            }
        }
        return out.sorted { $0.day < $1.day }
    }

    // MARK: - Roadmap

    /// Runs the focus project's twl-roadmap.py (it counts the chapter files and their git
    /// history), then reads the file it writes. If the script cannot run, the last file is shown.
    func refreshRoadmap() {
        queue.async { [weak self] in
            guard let self = self else { return }
            let script = FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Projects/Focus/twl-roadmap.py")
            var problem: String?
            if FileManager.default.fileExists(atPath: script.path) {
                let p = Process()
                p.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
                p.arguments = [script.path]
                p.standardOutput = FileHandle.nullDevice
                p.standardError = FileHandle.nullDevice
                do {
                    try p.run()
                    p.waitUntilExit()
                    if p.terminationStatus != 0 { problem = "twl-roadmap.py si è fermato con un errore: mostro l'ultimo conteggio." }
                } catch {
                    problem = "Non riesco a lanciare twl-roadmap.py: mostro l'ultimo conteggio."
                }
            } else {
                problem = "Non trovo twl-roadmap.py nella cartella del progetto principale: mostro l'ultimo conteggio."
            }
            let data = try? Data(contentsOf: self.support.appendingPathComponent("roadmap.json"))
            let r = data.flatMap(Roadmap.decode)
            if r == nil { problem = "Manca roadmap.json: lancia twl-roadmap.py dalla cartella del progetto principale." }
            DispatchQueue.main.async {
                if let r = r { self.roadmap = r }
                self.roadmapProblem = problem
            }
        }
    }

    // MARK: - Check-ins

    /// nil means the file exists but cannot be read: then nothing is written over it.
    private func readCheckins() -> [Checkins.Row]? {
        guard FileManager.default.fileExists(atPath: checkinsURL.path) else { return [] }
        guard let data = try? Data(contentsOf: checkinsURL) else { return nil }
        return Checkins.decode(data)
    }

    /// Re-reads the file first (a focus session may have written to it), merges, writes in one step.
    func saveCheckin(_ fields: Checkins.Row, completion: @escaping (Bool) -> Void) {
        queue.async { [weak self] in
            guard let self = self, let rows = self.readCheckins() else {
                DispatchQueue.main.async { completion(false) }
                return
            }
            let merged = Checkins.merge(rows, fields: fields)
            let ok = (Checkins.encode(merged).map { (try? $0.write(to: self.checkinsURL, options: .atomic)) != nil }) ?? false
            DispatchQueue.main.async {
                if ok { self.checkins = merged }
                completion(ok)
            }
        }
    }

    // MARK: - Day plan

    private var planURL: URL { support.appendingPathComponent("piano.json") }

    /// nil means the file exists but cannot be read: then nothing is written over it.
    private func readPlan() -> DayPlan? {
        guard FileManager.default.fileExists(atPath: planURL.path) else { return DayPlan() }
        return (try? Data(contentsOf: planURL)).flatMap(DayPlan.decode)
    }

    /// For `--snapshot-plan` only: shows a plan without writing it.
    func previewPlan(_ p: DayPlan) { plan = p }

    /// Shows the change at once, then writes it in one step.
    func savePlan(_ p: DayPlan, completion: @escaping (Bool) -> Void = { _ in }) {
        guard planReadable else { completion(false); return }
        plan = p
        queue.async { [weak self] in
            guard let self = self else { return }
            let ok = (p.encoded().map { (try? $0.write(to: self.planURL, options: .atomic)) != nil }) ?? false
            DispatchQueue.main.async { completion(ok) }
        }
    }
}
