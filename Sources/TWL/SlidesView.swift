import AppKit
import Charts
import SwiftUI
import TWLCore

/// The slides of the "Oggi" window. To add one: a case here, its title, and its view in TodayView.slide(_:).
enum Slide: Int, CaseIterable {
    case piano, oggi, roadmap, ore, settimana

    var title: String {
        switch self {
        case .piano: return "Piano"
        case .oggi: return "Oggi"
        case .roadmap: return "Roadmap"
        case .ore: return "Ore"
        case .settimana: return "Settimana"
        }
    }
}

/// Two series, validated for colour-blind separation in light and dark (dataviz validator, 12 nov).
enum TWLPalette {
    static let focus = dynamic(light: 0x2F6FDB, dark: 0x4C8DF6)
    static let other = dynamic(light: 0xD9822B, dark: 0xC47A2C)

    private static func dynamic(light: Int, dark: Int) -> Color {
        Color(NSColor(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                           blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        })
    }
}

enum Fmt {
    static func duration(_ minutes: Int) -> String {
        let m = abs(minutes)
        return m >= 60 ? "\(m / 60)h \(String(format: "%02d", m % 60))" : "\(m) min"
    }

    static func signedDuration(_ minutes: Int) -> String { (minutes >= 0 ? "+" : "−") + duration(minutes) }

    static func words(_ n: Int) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.locale = Locale(identifier: "it_IT")
        return f.string(from: NSNumber(value: n)) ?? "\(n)"
    }

    static func day(_ key: String, _ format: String = "d MMM") -> String {
        guard let d = Roadmap.parse(key) else { return key }
        let f = DateFormatter()
        f.locale = Locale(identifier: "it_IT")
        f.dateFormat = format
        return f.string(from: d)
    }

    static var todayKey: String { DayActivity.dayKey(for: Date()) }
}

// MARK: - Shared pieces

struct Card<Content: View>: View {
    let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }
    var body: some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(NSColor.controlBackgroundColor))
            .cornerRadius(12)
    }
}

/// One figure with what it is compared against, and the difference with an arrow (never colour alone).
struct CompareTile: View {
    let label: String
    let value: String
    let against: String
    let change: Int
    let changeText: String
    var comparable = true

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label.uppercased()).font(.caption).foregroundColor(.secondary)
            Text(value).font(.system(size: 26, weight: .bold, design: .rounded)).monospacedDigit()
            HStack(spacing: 4) {
                if comparable {
                    Image(systemName: change > 0 ? "arrow.up.right" : change < 0 ? "arrow.down.right" : "equal")
                    Text(changeText).monospacedDigit()
                } else {
                    Image(systemName: "exclamationmark.triangle")
                    Text("non confrontabile")
                }
            }
            .font(.subheadline.weight(.semibold))
            Text(against).font(.caption).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Shortcuts on the Oggi slide

struct OverviewCards: View {
    @ObservedObject var model: TodayModel
    @ObservedObject var tab: TodayTab

    var body: some View {
        HStack(spacing: 12) {
            shortcut(.roadmap, icon: "map", lines: roadmapLines)
            shortcut(.ore, icon: "clock", lines: hoursLines)
            shortcut(.settimana, icon: "calendar", lines: weekLines)
        }
    }

    private var roadmapLines: [String] {
        guard let r = model.roadmap else { return ["Lettura in corso…"] }
        let t = Fmt.todayKey
        let lead = r.lead(on: t)
        var out = ["\(Fmt.words(r.writtenOn(t))) parole oggi"]
        out.append(lead >= 0 ? "\(Fmt.words(lead)) parole avanti sul piano" : "\(Fmt.words(-lead)) parole indietro sul piano")
        if let m = r.nextMilestone(from: t), let d = Roadmap.days(from: t, to: m.date) {
            out.append("\(m.label): \(d == 0 ? "oggi" : "tra \(d) g")")
        }
        return out
    }

    private var hoursLines: [String] {
        guard let today = model.hours.last(where: { $0.day == Fmt.todayKey }) else { return ["Lettura in corso…"] }
        let avg = HoursSummary.average(model.hours, before: Fmt.todayKey)
        let w = HoursSummary.weekToDate(model.hours, today: Fmt.todayKey)
        return ["\(Fmt.duration(today.total)) oggi, focus \(Fmt.duration(today.focus))",
                "media 7 giorni: \(Fmt.duration(avg))",
                w.comparable ? "settimana: \(Fmt.signedDuration(w.change)) sulla scorsa" : "settimana: non confrontabile con la scorsa"]
    }

    private var weekLines: [String] {
        let t = Fmt.todayKey
        guard !model.hours.isEmpty, let mon = HoursSummary.weekStart(t) else { return ["Lettura in corso…"] }
        let w = HoursSummary.weekToDate(model.hours, today: t)
        var out = ["\(Fmt.duration(w.now)) da lunedì", w.comparable ? "\(Fmt.signedDuration(w.change)) sulla scorsa" : "non confrontabile con la scorsa"]
        if let r = model.roadmap, t >= r.start {
            out.append("\(Fmt.words(r.writtenBetween(mon, t, dayBefore: HoursSummary.shift(mon, by: -1)))) parole")
        }
        return out
    }

    private func shortcut(_ slide: Slide, icon: String, lines: [String]) -> some View {
        Button { tab.go(slide) } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Label(slide.title, systemImage: icon).font(.headline)
                    Spacer()
                    Image(systemName: "chevron.right").foregroundColor(.secondary)
                }
                ForEach(lines, id: \.self) { Text($0).font(.subheadline).foregroundColor(.secondary).lineLimit(1) }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(NSColor.controlBackgroundColor))
            .cornerRadius(12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Apri la slide \(slide.title)")
    }
}

// MARK: - Roadmap slide

final class RoadmapRange: ObservableObject {
    @Published var wholePlan = false
}

struct RoadmapSlide: View {
    @ObservedObject var model: TodayModel
    @ObservedObject var range: RoadmapRange

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if let p = model.roadmapProblem {
                Text(p).font(.caption).foregroundColor(.orange)
            }
            if let r = model.roadmap {
                tiles(r)
                chartCard(r)
                chapters(r)
                milestones(r)
                Text("Parole contate dai file dei capitoli del progetto principale (titoli e note esclusi), confrontate con il piano. Aggiornato \(r.updated.replacingOccurrences(of: "T", with: " alle ")).")
                    .font(.caption).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
            } else if model.roadmapProblem == nil {
                Text("Lettura in corso…").foregroundColor(.secondary)
            }
        }
    }

    private func tiles(_ r: Roadmap) -> some View {
        let t = Fmt.todayKey
        let written = r.written(by: t), planned = r.planned(by: t), lead = r.lead(on: t)
        let ch = r.currentChapter(on: t)
        return Card {
            HStack(alignment: .top, spacing: 16) {
                CompareTile(label: "Scritte dal \(Fmt.day(r.start))", value: Fmt.words(written),
                            against: "piano a oggi: \(Fmt.words(planned))", change: lead,
                            changeText: lead >= 0 ? "\(Fmt.words(lead)) avanti" : "\(Fmt.words(-lead)) indietro")
                CompareTile(label: "Oggi", value: Fmt.words(r.writtenOn(t)),
                            against: "il piano chiede \(Fmt.words(dailyPlan(r, t))) al giorno in questa fase",
                            change: r.writtenOn(t) - dailyPlan(r, t),
                            changeText: "\(Fmt.words(r.writtenOn(t) - dailyPlan(r, t))) sul piano del giorno")
                if let c = ch {
                    let left = Roadmap.days(from: t, to: c.due) ?? 0
                    CompareTile(label: c.title, value: "\(Fmt.words(c.words)) / \(Fmt.words(c.target))",
                                against: "consegna \(Fmt.day(c.due)), tra \(left) g · servono \(Fmt.words(max(0, c.target - c.words) / max(1, left + 1))) al giorno",
                                change: c.words >= c.target ? 1 : 0,
                                changeText: "\(Int((Double(c.words) / Double(max(1, c.target)) * 100).rounded()))%")
                }
            }
        }
    }

    private func dailyPlan(_ r: Roadmap, _ day: String) -> Int {
        guard let p = r.phase(on: day), let n = Roadmap.days(from: p.from, to: p.to) else { return 0 }
        return Int((Double(p.words) / Double(n + 1)).rounded())
    }

    private struct Point: Identifiable {
        let id = UUID()
        let date: Date
        let words: Int
        let series: String
    }

    private func chartCard(_ r: Roadmap) -> some View {
        let t = Fmt.todayKey
        let phase = r.phase(on: t)
        let from = range.wholePlan ? r.start : (phase?.from ?? r.start)
        let to = range.wholePlan ? (r.plan.last?.day ?? t) : (phase?.to ?? t)
        let startWords = range.wholePlan ? 0 : r.planned(by: Fmt.dayBefore(from))
        var points: [Point] = []
        // The plan, from the evening before the window (so the line starts where the phase starts).
        if let d0 = Roadmap.parse(Fmt.dayBefore(from)) { points.append(Point(date: d0, words: startWords, series: "Piano")) }
        for p in r.plan where p.day >= from && p.day <= to {
            if let d = Roadmap.parse(p.day) { points.append(Point(date: d, words: p.words, series: "Piano")) }
        }
        if let d0 = Roadmap.parse(Fmt.dayBefore(from)) { points.append(Point(date: d0, words: r.written(by: Fmt.dayBefore(from)), series: "Scritte")) }
        for w in r.written where w.day >= from && w.day <= to {
            if let d = Roadmap.parse(w.day) { points.append(Point(date: d, words: w.words, series: "Scritte")) }
        }
        let top = max(r.planned(by: to), r.written(by: t))
        return Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(range.wholePlan ? "Parole: piano e scritte, tutto il piano" : "Parole: piano e scritte, fase \(phase?.label ?? "")").font(.headline)
                    Spacer()
                    Picker("", selection: $range.wholePlan) {
                        Text("Questa fase").tag(false)
                        Text("Tutto il piano").tag(true)
                    }
                    .pickerStyle(.segmented).labelsHidden().frame(width: 220)
                }
                Chart {
                    ForEach(points) { p in
                        LineMark(x: .value("Giorno", p.date), y: .value("Parole", p.words), series: .value("Serie", p.series))
                            .foregroundStyle(by: .value("Serie", p.series))
                            .lineStyle(p.series == "Piano" ? StrokeStyle(lineWidth: 2, dash: [5, 4]) : StrokeStyle(lineWidth: 2.5))
                            .interpolationMethod(.linear)
                    }
                    if let last = points.last(where: { $0.series == "Scritte" }) {
                        PointMark(x: .value("Giorno", last.date), y: .value("Parole", last.words))
                            .foregroundStyle(TWLPalette.focus)
                            .symbolSize(60)
                            .annotation(position: .top, alignment: .trailing) {
                                Text(Fmt.words(last.words)).font(.caption.weight(.semibold))
                            }
                    }
                    if let today = Roadmap.parse(t) {
                        RuleMark(x: .value("Oggi", today))
                            .foregroundStyle(Color.secondary.opacity(0.4))
                            .lineStyle(StrokeStyle(lineWidth: 1))
                            .annotation(position: .top, alignment: .leading) { Text("oggi").font(.caption2).foregroundColor(.secondary) }
                    }
                }
                .chartForegroundStyleScale(["Piano": Color.secondary, "Scritte": TWLPalette.focus])
                .chartYScale(domain: startWords...max(startWords + 50, Int(Double(top) * 1.08)))
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: range.wholePlan ? 6 : 7)) { _ in
                        AxisGridLine().foregroundStyle(Color.secondary.opacity(0.15))
                        AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading) { _ in
                        AxisGridLine().foregroundStyle(Color.secondary.opacity(0.15))
                        AxisValueLabel()
                    }
                }
                .chartLegend(position: .bottom, alignment: .leading)
                .frame(height: 220)
                Text("Parole cumulate dal \(Fmt.day(r.start)). Se la linea piena è sopra la tratteggiata, sei avanti.")
                    .font(.caption).foregroundColor(.secondary)
            }
        }
    }

    private func chapters(_ r: Roadmap) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                Text("Capitoli").font(.headline)
                ForEach(r.chapters, id: \.id) { c in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(c.title).fontWeight(.semibold)
                            Spacer()
                            Text("\(Fmt.words(c.words)) / \(Fmt.words(c.target))").monospacedDigit().foregroundColor(.secondary)
                        }
                        GeometryReader { g in
                            ZStack(alignment: .leading) {
                                RoundedRectangle(cornerRadius: 4).fill(Color.secondary.opacity(0.15))
                                RoundedRectangle(cornerRadius: 4).fill(TWLPalette.focus)
                                    .frame(width: c.words == 0 ? 0 : max(4, g.size.width * min(1, CGFloat(c.words) / CGFloat(max(1, c.target)))))
                            }
                        }
                        .frame(height: 8)
                        Text(chapterNote(c)).font(.caption).foregroundColor(.secondary)
                    }
                }
            }
        }
    }

    private func chapterNote(_ c: Roadmap.Chapter) -> String {
        if c.status == "inviato" { return "✓ inviato a Derchi" }
        let left = Roadmap.days(from: Fmt.todayKey, to: c.due) ?? 0
        let when = left >= 0 ? "consegna \(Fmt.day(c.due)), tra \(left) g" : "consegna \(Fmt.day(c.due)), passata da \(-left) g"
        return c.status == "in corso" ? "In corso · \(when)" : "Da iniziare · \(when)"
    }

    private func milestones(_ r: Roadmap) -> some View {
        let t = Fmt.todayKey
        let next = r.milestones.filter { $0.date >= t }
        return Card {
            VStack(alignment: .leading, spacing: 8) {
                Text("Prossime date").font(.headline)
                ForEach(next, id: \.date) { m in
                    HStack {
                        Text(Fmt.day(m.date, "EEE d MMM")).monospacedDigit().foregroundColor(.secondary).frame(width: 110, alignment: .leading)
                        Text(m.label)
                        Spacer()
                        Text("tra \(Roadmap.days(from: t, to: m.date) ?? 0) g").monospacedDigit().foregroundColor(.secondary)
                    }
                    .font(.subheadline)
                }
            }
        }
    }
}

extension Fmt {
    static func dayBefore(_ key: String) -> String {
        guard let d = Roadmap.parse(key), let b = Calendar.current.date(byAdding: .day, value: -1, to: d) else { return key }
        return DayActivity.dayKey(for: b)
    }
}

// MARK: - Hours slide

final class HoursHover: ObservableObject {
    @Published var day: String?
}

struct HoursSlide: View {
    @ObservedObject var model: TodayModel
    @ObservedObject var hover: HoursHover

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if model.hours.isEmpty {
                Text(model.loaded ? "Ancora niente di misurato." : "Lettura in corso… (la prima volta legge le sessioni di Claude dei giorni passati)")
                    .foregroundColor(.secondary)
            } else {
                tiles
                chartCard
                Text("Minuti attivi al Mac: un campione al minuto dell'app in primo piano, solo mentre sei attivo. Focus = progetto principale (sessioni di Claude nella sua cartella e app che le accompagnano); altro = tutto il resto. I dati partono dal primo giorno di uso.")
                    .font(.caption).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var tiles: some View {
        let t = Fmt.todayKey
        let today = model.hours.last { $0.day == t } ?? DayHours(day: t, minutes: [:])
        let avg = HoursSummary.average(model.hours, before: t)
        let w = HoursSummary.weekToDate(model.hours, today: t)
        let wt = HoursSummary.weekToDate(model.hours, today: t, focusOnly: true)
        let span = HoursSummary.weekStart(t) == t ? "lun" : "lun–\(Fmt.day(t, "EEE"))"
        return Card {
            HStack(alignment: .top, spacing: 16) {
                CompareTile(label: "Oggi", value: Fmt.duration(today.total),
                            against: "media dei 7 giorni prima: \(Fmt.duration(avg))",
                            change: today.total - avg, changeText: Fmt.signedDuration(today.total - avg))
                CompareTile(label: "Settimana (\(span))", value: Fmt.duration(w.now),
                            against: "stessi giorni della settimana scorsa: \(Fmt.duration(w.before))",
                            change: w.change, changeText: Fmt.signedDuration(w.change), comparable: w.comparable)
                CompareTile(label: "Focus, settimana", value: Fmt.duration(wt.now),
                            against: "stessi giorni della settimana scorsa: \(Fmt.duration(wt.before)) · quota focus \(w.now > 0 ? Int((Double(wt.now) / Double(w.now) * 100).rounded()) : 0)%",
                            change: wt.change, changeText: Fmt.signedDuration(wt.change), comparable: wt.comparable)
            }
        }
    }

    private struct Bar: Identifiable {
        let id = UUID()
        let date: Date
        let day: String
        let hours: Double
        let kind: String
        var claudeOnly = false
    }

    private var chartCard: some View {
        let t = Fmt.todayKey
        let days = HoursSummary.lastDays(model.hours, today: t, n: 14)
        var bars: [Bar] = []
        for d in days {
            guard let date = Roadmap.parse(d.day) else { continue }
            bars.append(Bar(date: date, day: d.day, hours: Double(d.focus) / 60, kind: "Focus", claudeOnly: d.claudeOnly))
            bars.append(Bar(date: date, day: d.day, hours: Double(d.other) / 60, kind: "Altro", claudeOnly: d.claudeOnly))
        }
        let avg = Double(HoursSummary.average(model.hours, before: t, n: 14)) / 60
        let selected = hover.day.flatMap { k in days.first { $0.day == k } }
        return Card {
            VStack(alignment: .leading, spacing: 10) {
                Text("Ore al giorno, ultime due settimane").font(.headline)
                Group {
                    if let s = selected {
                        Text("\(Fmt.day(s.day, "EEEE d MMM")): \(Fmt.duration(s.total)) · focus \(Fmt.duration(s.focus)) · altro \(Fmt.duration(s.other))\(s.claudeOnly ? " · solo sessioni Claude" : "")")
                    } else {
                        Text("Passa sopra una barra per i numeri del giorno.").foregroundColor(.secondary)
                    }
                }
                .font(.subheadline).monospacedDigit()
                Chart {
                    ForEach(bars) { b in
                        BarMark(x: .value("Giorno", b.date, unit: .day), y: .value("Ore", b.hours))
                            .foregroundStyle(by: .value("Ambito", b.kind))
                            .opacity((hover.day == nil || hover.day == b.day ? 1 : 0.45) * (b.claudeOnly ? 0.45 : 1))
                    }
                    if avg > 0 {
                        RuleMark(y: .value("Media", avg))
                            .foregroundStyle(Color.secondary)
                            .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                            .annotation(position: .top, alignment: .leading) {
                                Text("media dei giorni attivi \(Fmt.duration(Int(avg * 60)))").font(.caption2).foregroundColor(.secondary)
                            }
                    }
                }
                .chartForegroundStyleScale(["Focus": TWLPalette.focus, "Altro": TWLPalette.other])
                .chartXAxis {
                    AxisMarks(values: .stride(by: .day)) { _ in
                        AxisValueLabel(format: .dateTime.weekday(.narrow).day(), centered: true)
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading) { v in
                        AxisGridLine().foregroundStyle(Color.secondary.opacity(0.15))
                        AxisValueLabel { if let h = v.as(Double.self) { Text("\(Int(h))h") } }
                    }
                }
                .chartLegend(position: .bottom, alignment: .leading)
                .chartOverlay { proxy in
                    GeometryReader { g in
                        Rectangle().fill(Color.clear).contentShape(Rectangle())
                            .onContinuousHover { phase in
                                switch phase {
                                case .active(let loc):
                                    let x = loc.x - g[proxy.plotAreaFrame].origin.x
                                    if let d: Date = proxy.value(atX: x) {
                                        let k = DayActivity.dayKey(for: d)
                                        hover.day = days.contains { $0.day == k } ? k : nil
                                    }
                                case .ended:
                                    hover.day = nil
                                }
                            }
                    }
                }
                .frame(height: 220)
                if days.contains(where: { $0.claudeOnly }) {
                    Text("Barre chiare: giorni prima del 5 nov, misurati solo dalle sessioni di Claude (TWL non registrava ancora le app). Contano meno del lavoro vero e restano fuori dalla media.")
                        .font(.caption).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

// MARK: - Week slide (weekly recap)

final class WeekCursor: ObservableObject {
    /// 0 = this week, -1 = last week, and so on.
    @Published var offset = 0
}

struct WeekSlide: View {
    @ObservedObject var model: TodayModel
    @ObservedObject var cursor: WeekCursor
    @ObservedObject var historyStore: SessionHistoryStore

    private var today: String { Fmt.todayKey }
    private var monday: String { HoursSummary.shift(HoursSummary.weekStart(today) ?? today, by: 7 * cursor.offset) }
    private var sunday: String { HoursSummary.shift(monday, by: 6) }
    /// The last day counted: today for the current week, Sunday for a past one.
    private var end: String { min(sunday, today) }
    private var current: Bool { cursor.offset == 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            weekHeader
            if HoursSummary.hasClaudeOnly(model.hours, from: monday, to: end) {
                Label("Prima del 5 nov TWL non registrava le app: per questi giorni le ore sono solo quelle passate nelle sessioni di Claude, quindi meno del lavoro vero. Non si confrontano con le settimane misurate al Mac.", systemImage: "info.circle")
                    .font(.caption).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            tiles
            hoursChart
            if let r = model.roadmap, end >= r.start { wordsChart(r) }
            sessions
            Text(current
                 ? "Settimana in corso: i confronti sono con gli stessi giorni (lun–\(Fmt.day(today, "EEE"))) della settimana prima."
                 : "Settimana chiusa: i confronti sono con la settimana intera prima.")
                .font(.caption).foregroundColor(.secondary)
        }
    }

    private var weekHeader: some View {
        HStack {
            Button { cursor.offset -= 1 } label: { Image(systemName: "chevron.left") }
                .disabled(monday <= (HoursSummary.weekStart(DayHours.claudeSince) ?? DayHours.claudeSince))
                .help("Settimana prima")
            VStack(alignment: .leading, spacing: 1) {
                Text("Settimana \(Fmt.day(monday, "d")) – \(Fmt.day(sunday, "d MMM"))").font(.title3.weight(.semibold))
                Text(current ? "questa settimana" : cursor.offset == -1 ? "la settimana scorsa" : "\(-cursor.offset) settimane fa")
                    .font(.caption).foregroundColor(.secondary)
            }
            Button { cursor.offset += 1 } label: { Image(systemName: "chevron.right") }
                .disabled(current)
                .help("Settimana dopo")
            Spacer()
            if !current { Button("Questa settimana") { cursor.offset = 0 } }
        }
    }

    // MARK: Figures

    private func pomodori(_ from: String, _ to: String) -> Int {
        historyStore.sessions.filter {
            $0.type == .focus && $0.completed && (from...to).contains(DayActivity.dayKey(for: $0.startedAt))
        }.count
    }

    private var tiles: some View {
        let prevFrom = HoursSummary.shift(monday, by: -7), prevTo = HoursSummary.shift(end, by: -7)
        let h = model.hours
        let same = HoursSummary.hasClaudeOnly(h, from: monday, to: end) == HoursSummary.hasClaudeOnly(h, from: prevFrom, to: prevTo)
        let hrs = HoursSummary.Pair(now: HoursSummary.sum(h, from: monday, to: end), before: HoursSummary.sum(h, from: prevFrom, to: prevTo), comparable: same)
        let th = HoursSummary.Pair(now: HoursSummary.sum(h, from: monday, to: end, focusOnly: true), before: HoursSummary.sum(h, from: prevFrom, to: prevTo, focusOnly: true), comparable: same)
        let pom = HoursSummary.Pair(now: pomodori(monday, end), before: pomodori(prevFrom, prevTo))
        let dayBefore = HoursSummary.shift(monday, by: -1)
        return Card {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top, spacing: 16) {
                    CompareTile(label: "Ore al Mac", value: Fmt.duration(hrs.now),
                                against: "settimana prima: \(Fmt.duration(hrs.before))",
                                change: hrs.change, changeText: Fmt.signedDuration(hrs.change), comparable: hrs.comparable)
                    CompareTile(label: "Ore di focus", value: Fmt.duration(th.now),
                                against: "settimana prima: \(Fmt.duration(th.before)) · quota focus \(hrs.now > 0 ? Int((Double(th.now) / Double(hrs.now) * 100).rounded()) : 0)%",
                                change: th.change, changeText: Fmt.signedDuration(th.change), comparable: th.comparable)
                }
                HStack(alignment: .top, spacing: 16) {
                    if let r = model.roadmap, end >= r.start {
                        let w = r.writtenBetween(monday, end, dayBefore: dayBefore)
                        let p = r.plannedBetween(monday, end, dayBefore: dayBefore)
                        CompareTile(label: "Parole scritte", value: Fmt.words(w),
                                    against: "il piano chiedeva \(Fmt.words(p))\(current ? " fino a oggi" : "")",
                                    change: w - p, changeText: w >= p ? "\(Fmt.words(w - p)) avanti" : "\(Fmt.words(p - w)) indietro")
                    } else {
                        CompareTile(label: "Parole scritte", value: "—", against: "il conteggio parte dal 12 nov", change: 0, changeText: "nessun piano")
                    }
                    CompareTile(label: "Pomodori", value: "\(pom.now)",
                                against: "settimana prima: \(pom.before)",
                                change: pom.change, changeText: (pom.change >= 0 ? "+" : "−") + "\(abs(pom.change))")
                }
            }
        }
    }

    // MARK: Charts

    private struct Bar: Identifiable {
        let id = UUID()
        let date: Date
        let value: Double
        let kind: String
        var claudeOnly = false
    }

    private var hoursChart: some View {
        let days = HoursSummary.week(model.hours, monday: monday)
        var bars: [Bar] = []
        for d in days where d.day <= end {
            guard let date = Roadmap.parse(d.day) else { continue }
            bars.append(Bar(date: date, value: Double(d.focus) / 60, kind: "Focus", claudeOnly: d.claudeOnly))
            bars.append(Bar(date: date, value: Double(d.other) / 60, kind: "Altro", claudeOnly: d.claudeOnly))
        }
        return Card {
            VStack(alignment: .leading, spacing: 10) {
                Text("Ore al giorno").font(.headline)
                Chart(bars) { b in
                    BarMark(x: .value("Giorno", b.date, unit: .day), y: .value("Ore", b.value))
                        .foregroundStyle(by: .value("Ambito", b.kind))
                        .opacity(b.claudeOnly ? 0.45 : 1)
                }
                .chartForegroundStyleScale(["Focus": TWLPalette.focus, "Altro": TWLPalette.other])
                .chartXScale(domain: weekDomain)
                .chartXAxis { weekAxis }
                .chartYAxis {
                    AxisMarks(position: .leading) { v in
                        AxisGridLine().foregroundStyle(Color.secondary.opacity(0.15))
                        AxisValueLabel { if let h = v.as(Double.self) { Text("\(Int(h))h") } }
                    }
                }
                .chartLegend(position: .bottom, alignment: .leading)
                .frame(height: 180)
                Text(days.filter { $0.day <= end }.map { "\(Fmt.day($0.day, "EEE")) \(Fmt.duration($0.total))\($0.claudeOnly ? "*" : "")" }.joined(separator: " · ")
                     + (days.contains { $0.claudeOnly } ? "   * solo sessioni Claude (barre chiare)" : ""))
                    .font(.caption).monospacedDigit().foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func wordsChart(_ r: Roadmap) -> some View {
        var bars: [Bar] = []
        var planDaily = 0
        var counted = 0
        for i in 0..<7 {
            let d = HoursSummary.shift(monday, by: i)
            guard d <= end, d >= r.start, let date = Roadmap.parse(d) else { continue }
            bars.append(Bar(date: date, value: Double(r.writtenOn(d)), kind: "Scritte"))
            planDaily += r.planned(by: d) - r.planned(by: HoursSummary.shift(d, by: -1))
            counted += 1
        }
        let perDay = counted > 0 ? planDaily / counted : 0
        return Card {
            VStack(alignment: .leading, spacing: 10) {
                Text("Parole al giorno").font(.headline)
                Chart {
                    ForEach(bars) { b in
                        BarMark(x: .value("Giorno", b.date, unit: .day), y: .value("Parole", b.value))
                            .foregroundStyle(TWLPalette.focus)
                            .annotation(position: .top) { if b.value > 0 { Text(Fmt.words(Int(b.value))).font(.caption2).foregroundColor(.secondary) } }
                    }
                    if perDay > 0 {
                        RuleMark(y: .value("Piano", perDay))
                            .foregroundStyle(Color.secondary)
                            .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                            .annotation(position: .top, alignment: .leading) {
                                Text("piano: \(Fmt.words(perDay)) al giorno").font(.caption2).foregroundColor(.secondary)
                            }
                    }
                }
                .chartXScale(domain: weekDomain)
                .chartXAxis { weekAxis }
                .frame(height: 160)
            }
        }
    }

    private var weekDomain: ClosedRange<Date> {
        let a = Roadmap.parse(monday) ?? Date()
        return a...(Calendar.current.date(byAdding: .day, value: 7, to: a) ?? a)
    }

    private var weekAxis: some AxisContent {
        AxisMarks(values: .stride(by: .day)) { _ in
            AxisValueLabel(format: .dateTime.weekday(.abbreviated).day(), centered: true)
        }
    }

    // MARK: Sessions

    private var sessions: some View {
        let rows = model.checkins.filter {
            let day = String(($0["opened"] as? String ?? "").prefix(10))
            return day >= monday && day <= sunday
        }
        return Card {
            VStack(alignment: .leading, spacing: 10) {
                Text("Sessioni della settimana").font(.headline)
                if rows.isEmpty {
                    Text("Nessuna sessione con un obiettivo questa settimana.").foregroundColor(.secondary)
                }
                ForEach(Array(rows.enumerated()), id: \.offset) { _, c in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(Fmt.day(String((c["opened"] as? String ?? "").prefix(10)), "EEE d"))
                                .font(.subheadline.weight(.semibold)).frame(width: 64, alignment: .leading)
                            Text(c["aim"] as? String ?? "").fixedSize(horizontal: false, vertical: true)
                        }
                        HStack(alignment: .firstTextBaseline) {
                            Spacer().frame(width: 64)
                            Text(outcome(c)).font(.caption).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Divider()
                }
            }
        }
    }

    private func outcome(_ c: Checkins.Row) -> String {
        if c["setAside"] as? Bool == true { return "Messa da parte" }
        guard let r = c["reached"] as? String else { return "Non chiusa" }
        var s = CheckinPanel.reached[r] ?? r
        if let u = c["understood"] as? String, !u.isEmpty { s += " · Ho capito: \(u)" }
        return s
    }
}
