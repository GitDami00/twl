import Foundation

/// One stretch of time with the same app in front. Only the app's name and bundle id:
/// never window titles or content.
public struct AppInterval: Codable, Equatable {
    public var app: String
    public var bundleId: String
    public var start: Date
    public var end: Date

    public init(app: String, bundleId: String, start: Date, end: Date) {
        self.app = app
        self.bundleId = bundleId
        self.start = start
        self.end = end
    }
}

/// What was in front during one local day. Written by TWL, read by the workspace's register.
public struct DayActivity: Codable, Equatable {
    public var day: String          // yyyy-MM-dd, local time
    public var apps: [AppInterval]

    public init(day: String, apps: [AppInterval] = []) {
        self.day = day
        self.apps = apps
    }

    /// Credits one sample of `step` seconds to the app in front at `time`.
    /// The same app sampled again within 1.5 steps extends its stretch; otherwise a new one starts.
    /// A stretch never starts before the previous one ends.
    public mutating func add(app: String, bundleId: String, at time: Date, step: TimeInterval) {
        if var last = apps.last {
            let contiguous = time.timeIntervalSince(last.end) <= step * 0.5
            if last.bundleId == bundleId && contiguous {
                last.end = max(last.end, time.addingTimeInterval(step))
                apps[apps.count - 1] = last
                return
            }
            let start = max(time, last.end)
            apps.append(AppInterval(app: app, bundleId: bundleId, start: start, end: max(start, time.addingTimeInterval(step))))
        } else {
            apps.append(AppInterval(app: app, bundleId: bundleId, start: time, end: time.addingTimeInterval(step)))
        }
    }

    /// Minutes per app over the day, largest first. Totals are allowed; comparisons between days are not made here.
    public func minutesByApp() -> [(app: String, minutes: Int)] {
        var totals: [String: TimeInterval] = [:]
        for a in apps { totals[a.app, default: 0] += a.end.timeIntervalSince(a.start) }
        return totals.map { ($0.key, Int(($0.value / 60).rounded())) }.sorted { $0.minutes > $1.minutes }
    }

    public static func dayKey(for date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// Local-time stamps without a zone ("2026-11-04T17:58:00"), so the Python register reads them as is.
    public static func makeEncoder() -> JSONEncoder {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .formatted(localFormatter)
        return e
    }

    public static func makeDecoder() -> JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .formatted(localFormatter)
        return d
    }

    private static let localFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return f
    }()
}
