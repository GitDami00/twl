import AppKit
import SwiftUI
import TWLCore

/// Tells him when a block of today's Piano ends or the next one starts (19 nov, his request).
/// Every 15 s it reads piano.json and, the first time a new minute is seen, looks for a change
/// on that minute. Minutes passed while the Mac slept are skipped: an alert for a block that
/// started an hour ago would be noise. The banner sits top-right, never takes focus, and goes
/// away on its own after 10 s or on a click.
final class PlanAlertController {
    private let settings: SettingsStore
    private var timer: Timer?
    private var lastMinute: Int?
    private var lastDay: String?
    private var panel: NSPanel?
    private var hideWork: DispatchWorkItem?

    private var planURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("TWL/piano.json")
    }

    init(settings: SettingsStore) { self.settings = settings }

    func start() {
        let t = Timer(timeInterval: 15, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        tick()
    }

    private func tick(now: Date = Date()) {
        let cal = Calendar.current
        let minute = cal.component(.hour, from: now) * 60 + cal.component(.minute, from: now)
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        let day = f.string(from: now)
        defer { lastMinute = minute; lastDay = day }
        // First tick after launch, or after a sleep that crossed more than one minute: no alert.
        guard let last = lastMinute, lastDay == day, minute == last + 1 else { return }
        guard settings.planAlertsEnabled,
              let data = try? Data(contentsOf: planURL),
              let plan = DayPlan.decode(data),
              let change = PlanTransition.at(minute, in: plan.blocks(for: day)) else { return }
        show(change)
    }

    /// For the menu: shows what the banner looks like, with the next change of today if any.
    func preview() {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        let blocks = (try? Data(contentsOf: planURL)).flatMap(DayPlan.decode)?.blocks(for: f.string(from: Date())) ?? []
        let cal = Calendar.current
        let now = cal.component(.hour, from: Date()) * 60 + cal.component(.minute, from: Date())
        let next = PlanTransition.all(in: blocks).first { $0.minute > now }
            ?? PlanTransition(minute: now, ending: nil, starting: PlanBlock(start: now, end: now + 60, name: "Esempio", color: "blue"))
        show(next)
    }

    private func show(_ change: PlanTransition) {
        let msg = change.message
        let color = Self.color(change.starting?.color ?? change.ending?.color ?? "gray")
        let view = PlanBanner(title: msg.title, detail: msg.detail, color: color) { [weak self] in self?.hide() }
        let host = NSHostingView(rootView: view)
        host.frame = NSRect(x: 0, y: 0, width: 340, height: 72)

        let p = panel ?? {
            let p = NSPanel(contentRect: host.frame, styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
            p.level = .statusBar
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = true
            p.hidesOnDeactivate = false
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            return p
        }()
        p.contentView = host
        p.setContentSize(host.frame.size)
        if let screen = NSScreen.main {
            let v = screen.visibleFrame
            p.setFrameOrigin(NSPoint(x: v.maxX - host.frame.width - 16, y: v.maxY - host.frame.height - 12))
        }
        panel = p
        p.alphaValue = 1
        p.orderFrontRegardless()
        if settings.soundEnabled { NSSound(named: NSSound.Name("Glass"))?.play() }

        hideWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.hide() }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 10, execute: work)
    }

    private func hide() {
        hideWork?.cancel()
        panel?.orderOut(nil)
    }

    static func color(_ name: String) -> Color {
        switch name {
        case "blue": return Color(nsColor: .systemBlue)
        case "purple": return Color(nsColor: .systemPurple)
        case "green": return Color(nsColor: .systemGreen)
        case "orange": return Color(nsColor: .systemOrange)
        case "teal": return Color(nsColor: .systemTeal)
        case "pink": return Color(nsColor: .systemPink)
        case "yellow": return Color(nsColor: .systemYellow)
        default: return Color(nsColor: .systemGray)
        }
    }
}

private struct PlanBanner: View {
    let title: String
    let detail: String
    let color: Color
    let onClose: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 3).fill(color).frame(width: 6)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 14, weight: .semibold))
                Text(detail).font(.system(size: 12)).foregroundColor(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(width: 340, height: 72)
        .background(VisualEffect())
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .contentShape(Rectangle())
        .onTapGesture { onClose() }
    }
}

private struct VisualEffect: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .popover
        v.blendingMode = .behindWindow
        v.state = .active
        return v
    }
    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}
