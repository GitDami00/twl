import Foundation
import TWLCore

public struct DaySummary: Identifiable, Equatable {
    public var id: String { dateString }
    public let date: Date
    public let dateString: String
    public let dayOfWeek: String
    public let pomodoroCount: Int
    public let focusMinutes: Int

    public init(date: Date, dateString: String, dayOfWeek: String, pomodoroCount: Int, focusMinutes: Int) {
        self.date = date
        self.dateString = dateString
        self.dayOfWeek = dayOfWeek
        self.pomodoroCount = pomodoroCount
        self.focusMinutes = focusMinutes
    }
}

public final class SessionHistoryStore: ObservableObject {
    public static let shared = SessionHistoryStore()

    private let fileURL: URL
    private let queue = DispatchQueue(label: "com.damiano.twl.session-history", qos: .utility)
    @Published public private(set) var sessions: [SessionRecord] = []

    public init(fileURL: URL? = nil) {
        if let fileURL = fileURL {
            self.fileURL = fileURL
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            let dir = appSupport.appendingPathComponent("TWL", isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            self.fileURL = dir.appendingPathComponent("sessions.json")
            // First run of TWL: copy (never move) BreakReminder's history, which stays untouched.
            let legacy = appSupport.appendingPathComponent("BreakReminder/sessions.json")
            if !FileManager.default.fileExists(atPath: self.fileURL.path),
               FileManager.default.fileExists(atPath: legacy.path) {
                try? FileManager.default.copyItem(at: legacy, to: self.fileURL)
            }
        }
        loadSessions()
    }

    public func addRecord(_ record: SessionRecord) {
        queue.async { [weak self] in
            guard let self = self else { return }
            var list = self.sessions
            list.append(record)
            self.saveSessions(list)
            DispatchQueue.main.async {
                self.sessions = list
            }
        }
    }

    private func loadSessions() {
        guard FileManager.default.fileExists(atPath: fileURL.path),
              let data = try? Data(contentsOf: fileURL) else {
            self.sessions = []
            return
        }
        do {
            self.sessions = try JSONDecoder().decode([SessionRecord].self, from: data)
        } catch {
            // Never let the next save overwrite a history we could not read: keep a copy aside first.
            let stamp = Int(Date().timeIntervalSince1970)
            let backup = fileURL.deletingLastPathComponent().appendingPathComponent("sessions.unreadable-\(stamp).json")
            try? FileManager.default.copyItem(at: fileURL, to: backup)
            print("[TWL] sessions.json could not be read (\(error)); copy kept at \(backup.path)")
            self.sessions = []
        }
    }

    private func saveSessions(_ list: [SessionRecord]) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(list) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    // MARK: - Analytics & Metrics

    public func todayStats() -> (completedPomodoros: Int, totalFocusSeconds: TimeInterval) {
        let cal = Calendar.current
        let todaySessions = sessions.filter {
            cal.isDateInToday($0.startedAt) && $0.type == .focus && $0.completed
        }
        let totalSecs = todaySessions.reduce(0.0) { $0 + $1.actualDuration }
        return (todaySessions.count, totalSecs)
    }

    public func dailyStats(lastDays: Int = 7) -> [DaySummary] {
        let cal = Calendar.current
        let now = Date()
        let dayFormatter = DateFormatter()
        dayFormatter.dateFormat = "EEE"
        let fullFormatter = DateFormatter()
        fullFormatter.dateFormat = "yyyy-MM-dd"

        var summaries: [DaySummary] = []

        for offset in (0..<lastDays).reversed() {
            guard let targetDate = cal.date(byAdding: .day, value: -offset, to: now) else { continue }
            let dayStart = cal.startOfDay(for: targetDate)
            guard let dayEnd = cal.date(byAdding: .day, value: 1, to: dayStart) else { continue }

            let daySessions = sessions.filter {
                $0.type == .focus && $0.completed && $0.startedAt >= dayStart && $0.startedAt < dayEnd
            }
            let totalMins = Int(daySessions.reduce(0.0) { $0 + $1.actualDuration } / 60.0)
            let summary = DaySummary(
                date: targetDate,
                dateString: fullFormatter.string(from: targetDate),
                dayOfWeek: dayFormatter.string(from: targetDate),
                pomodoroCount: daySessions.count,
                focusMinutes: totalMins
            )
            summaries.append(summary)
        }

        return summaries
    }

    public func recentRecords(limit: Int = 15) -> [SessionRecord] {
        return Array(sessions.suffix(limit).reversed())
    }

    // MARK: - Export

    public func exportCSV() -> String {
        let isoFormatter = ISO8601DateFormatter()
        var csv = "ID,Type,StartedAt,EndedAt,PlannedDurationMinutes,ActualDurationMinutes,Completed,PomodoroIndex\n"
        for s in sessions {
            let plannedMins = String(format: "%.1f", s.plannedDuration / 60.0)
            let actualMins = String(format: "%.1f", s.actualDuration / 60.0)
            let line = "\(s.id.uuidString),\(s.type.rawValue),\(isoFormatter.string(from: s.startedAt)),\(isoFormatter.string(from: s.endedAt)),\(plannedMins),\(actualMins),\(s.completed),\(s.pomodoroIndex)\n"
            csv.append(line)
        }
        return csv
    }

    public func exportJSON() -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(sessions),
              let string = String(data: data, encoding: .utf8) else {
            return "[]"
        }
        return string
    }
}
