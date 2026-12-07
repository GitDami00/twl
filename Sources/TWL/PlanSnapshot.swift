import AppKit
import SwiftUI
import TWLCore

/// `TWL --snapshot-plan <folder>`: draws the "Piano" slide with a sample plan into
/// piano-light.png and piano-dark.png, then quits. Reads and writes nothing in Application Support.
enum PlanSnapshot {
    static func runIfAsked() {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--snapshot-plan"), i + 1 < args.count else { return }
        let dir = URL(fileURLWithPath: args[i + 1], isDirectory: true)
        let model = TodayModel()
        let today = Fmt.todayKey
        var p = DayPlan()
        let sample: [PlanBlock] = [
            PlanBlock(start: 8 * 60 + 30, end: 13 * 60, name: "Focus", color: "blue"),
            PlanBlock(start: 13 * 60, end: 14 * 60, name: "Pranzo", color: "gray"),
            PlanBlock(start: 14 * 60 + 30, end: 17 * 60, name: "Focus", color: "blue"),
            PlanBlock(start: 18 * 60, end: 19 * 60 + 30, name: "Allenamento", color: "green"),
            PlanBlock(start: 21 * 60 + 30, end: 22 * 60 + 30, name: "Lettura", color: "orange"),
        ]
        for w in 1...5 { p.modello[String(w)] = sample }
        p.giorni[today] = sample
        if let ws = HoursSummary.weekStart(today) { p.settimane[ws] = ["Prima bozza completa", "Due allenamenti"] }
        model.previewPlan(p)
        let form = PlanForm()
        form.selected = sample[1]
        let shots: [(String, NSAppearance.Name, Bool)] = [("piano-light", .aqua, false), ("piano-dark", .darkAqua, false),
                                                          ("etichette-light", .aqua, true), ("etichette-dark", .darkAqua, true)]
        for (name, look, tags) in shots {
            if tags { form.startTags(p.etichette) } else { form.editingTags = false }
            let view = PlanSlide(model: model, form: form, checkin: CheckinForm())
                .padding(20)
                .frame(width: 760)
                .background(Color(NSColor.windowBackgroundColor))
            let host = NSHostingView(rootView: view)
            host.appearance = NSAppearance(named: look)
            let size = host.fittingSize
            let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
            window.appearance = NSAppearance(named: look)
            window.contentView = host
            host.frame = NSRect(origin: .zero, size: size)
            host.layoutSubtreeIfNeeded()
            RunLoop.current.run(until: Date().addingTimeInterval(0.5))
            guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { continue }
            NSAppearance(named: look)?.performAsCurrentDrawingAppearance {
                host.cacheDisplay(in: host.bounds, to: rep)
            }
            try? rep.representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent("\(name).png"))
        }
        exit(0)
    }
}
