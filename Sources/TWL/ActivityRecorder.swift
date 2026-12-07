import AppKit
import TWLCore

/// Every minute, notes which app is in front while he is active (idle under 5 minutes, screen
/// unlocked and awake). One file per day in Application Support/TWL/attivita/. Local only.
final class ActivityRecorder {
    static let step: TimeInterval = 60
    static let idleLimit: TimeInterval = 5 * 60

    private let monitor: SystemMonitor
    private let dir: URL
    private let queue = DispatchQueue(label: "com.damiano.twl.activity", qos: .utility)
    private var today: DayActivity?
    private var timer: Timer?

    init(monitor: SystemMonitor, directory: URL? = nil) {
        self.monitor = monitor
        if let directory = directory {
            dir = directory
        } else {
            let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            dir = support.appendingPathComponent("TWL/attivita", isDirectory: true)
        }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    func start() {
        timer?.invalidate()
        let t = Timer(timeInterval: Self.step, repeats: true) { [weak self] _ in self?.sample() }
        t.tolerance = 5
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func sample() {
        guard !monitor.isLockedOrAsleep, monitor.currentIdleSeconds() < Self.idleLimit,
              let front = NSWorkspace.shared.frontmostApplication else { return }
        let name = front.localizedName ?? front.bundleIdentifier ?? "?"
        let bundle = front.bundleIdentifier ?? name
        let now = Date()
        queue.async { [weak self] in self?.record(app: name, bundleId: bundle, at: now) }
    }

    private func record(app: String, bundleId: String, at time: Date) {
        let key = DayActivity.dayKey(for: time)
        if today?.day != key { today = load(key) }
        today?.add(app: app, bundleId: bundleId, at: time, step: Self.step)
        if let day = today { save(day) }
    }

    private func file(_ key: String) -> URL { dir.appendingPathComponent("\(key).json") }

    private func load(_ key: String) -> DayActivity {
        guard let data = try? Data(contentsOf: file(key)) else { return DayActivity(day: key) }
        if let day = try? DayActivity.makeDecoder().decode(DayActivity.self, from: data) { return day }
        // Unreadable: keep it aside rather than overwrite it.
        let aside = dir.appendingPathComponent("\(key).unreadable-\(Int(Date().timeIntervalSince1970)).json")
        try? FileManager.default.copyItem(at: file(key), to: aside)
        return DayActivity(day: key)
    }

    private func save(_ day: DayActivity) {
        guard let data = try? DayActivity.makeEncoder().encode(day) else { return }
        try? data.write(to: file(day.day), options: .atomic)
    }
}
