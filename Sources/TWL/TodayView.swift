import AppKit
import SwiftUI
import TWLCore

/// Slides: Oggi (the day's figures, shortcuts to the other slides, the session aim, his own words),
/// Roadmap (words against the plan) and Ore (hours per day, compared). Comparisons since 12 nov, his request.
struct TodayView: View {
    @ObservedObject var model: TodayModel
    @ObservedObject var tab: TodayTab
    @ObservedObject var form: CheckinForm
    @ObservedObject var historyStore: SessionHistoryStore
    @ObservedObject var settings: SettingsStore
    var onSettingsChanged: (() -> Void)?

    @ObservedObject var range: RoadmapRange
    @ObservedObject var hover: HoursHover
    @ObservedObject var week: WeekCursor
    @ObservedObject var plan: PlanForm

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if tab.settings {
                SettingsPane(historyStore: historyStore, settings: settings, onSettingsChanged: onSettingsChanged)
            } else {
                ScrollView(.vertical) {
                    slide(tab.current)
                        .padding(20)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .frame(minWidth: 680, minHeight: 520)
        .background(Color(NSColor.windowBackgroundColor))
    }

    /// ‹ Oggi · Roadmap · Ore ›, plus the gear for the settings. ← and → work too.
    private var header: some View {
        HStack(spacing: 10) {
            Button { tab.move(-1) } label: { Image(systemName: "chevron.left") }
                .disabled(tab.settings || tab.selected == 0)
                .help("Slide precedente (←)")
            HStack(spacing: 4) {
                ForEach(Slide.allCases, id: \.rawValue) { s in
                    Button { tab.go(s) } label: {
                        Text(s.title)
                            .fontWeight(!tab.settings && tab.selected == s.rawValue ? .semibold : .regular)
                            .padding(.horizontal, 12).padding(.vertical, 5)
                            .background(!tab.settings && tab.selected == s.rawValue ? Color.accentColor.opacity(0.18) : Color.clear)
                            .cornerRadius(7)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            Button { tab.move(1) } label: { Image(systemName: "chevron.right") }
                .disabled(tab.settings || tab.selected == Slide.allCases.count - 1)
                .help("Slide successiva (→)")
            Spacer()
            Button { tab.settings.toggle() } label: {
                Image(systemName: "gearshape").foregroundColor(tab.settings ? .accentColor : .primary)
            }
            .buttonStyle(.plain)
            .help("Impostazioni")
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }

    @ViewBuilder private func slide(_ s: Slide) -> some View {
        switch s {
        case .piano:
            PlanSlide(model: model, form: plan, checkin: form)
        case .oggi:
            VStack(alignment: .leading, spacing: 22) {
                figures
                OverviewCards(model: model, tab: tab)
                timerAndApps
                CheckinPanel(model: model, form: form)
                understoodLog
                pastDaysList
                Text("Il dettaglio (Claude, Antigravity, Pomodoro, app) è nel registro del giorno, che legge il workspace.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        case .roadmap:
            RoadmapSlide(model: model, range: range)
        case .ore:
            HoursSlide(model: model, hover: hover)
        case .settimana:
            WeekSlide(model: model, cursor: week, historyStore: historyStore)
        }
    }

    // MARK: - Figures

    private var figures: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                if let m = model.today {
                    figure("Inizio", hm(m.start))
                    figure("Fine", m.end.map(hm) ?? "—", note: m.ongoing ? "ancora acceso" : nil)
                    figure("Lavoro netto", duration(m.netMinutes))
                } else {
                    Text(model.loaded ? "Ancora niente di misurato oggi." : "Lettura in corso…")
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(16)
            .background(Color(NSColor.controlBackgroundColor))
            .cornerRadius(12)
            Text("Schermo acceso meno le pause del timer. È una stima: uno schermo acceso non è sempre lavoro.")
                .font(.caption)
                .foregroundColor(.secondary)
        }
    }

    private func figure(_ label: String, _ value: String, note: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label.uppercased())
                .font(.caption)
                .foregroundColor(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value)
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .monospacedDigit()
                if let note = note {
                    Text(note).font(.caption).foregroundColor(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Timer totals and apps

    private var timerAndApps: some View {
        let (count, secs) = historyStore.todayStats()
        let target = settings.dailyTargetEnabled ? " / \(settings.dailyTarget)" : ""
        let apps = Array(model.appsToday.prefix(8))
        return VStack(alignment: .leading, spacing: 10) {
            Text("Dove è andato il tempo").font(.headline)
            HStack(spacing: 18) {
                Label("\(count)\(target) Pomodori", systemImage: "timer")
                Label("\(duration(Int(secs / 60))) di focus", systemImage: "scope")
            }
            .font(.subheadline)
            if !model.ambitiToday.isEmpty {
                Text("Per ambito").font(.subheadline.weight(.semibold))
                bars(model.ambitiToday.map { ($0.ambito, $0.minutes) })
                Text("Dalla cartella in cui lavora Claude. VS Code, Terminale e browser prendono l'ambito della sessione di Claude attiva in quel minuto; senza sessione restano non attribuiti.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            if apps.isEmpty {
                Text("Nessuna app registrata oggi.").font(.subheadline).foregroundColor(.secondary)
            } else {
                Text("Per app").font(.subheadline.weight(.semibold))
                bars(apps.map { ($0.app, $0.minutes) })
                Text("App in primo piano mentre sei attivo, un campione al minuto. Solo il nome dell'app.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(NSColor.controlBackgroundColor))
        .cornerRadius(12)
    }

    private func bars(_ rows: [(String, Int)]) -> some View {
        let widest = max(1, rows.map { $0.1 }.max() ?? 1)
        return VStack(spacing: 6) {
            ForEach(rows, id: \.0) { r in
                HStack(spacing: 10) {
                    Text(r.0).frame(width: 140, alignment: .leading).lineLimit(1)
                    GeometryReader { g in
                        RoundedRectangle(cornerRadius: 3)
                            .fill(Color.accentColor.opacity(0.55))
                            .frame(width: max(3, g.size.width * CGFloat(r.1) / CGFloat(widest)))
                    }
                    .frame(height: 10)
                    Text(duration(r.1)).monospacedDigit().foregroundColor(.secondary)
                        .frame(width: 64, alignment: .trailing)
                }
                .font(.subheadline)
            }
        }
    }

    // MARK: - What I understood

    private var understoodLog: some View {
        let closed = Checkins.closed(model.checkins)
        return VStack(alignment: .leading, spacing: 10) {
            Text("Cosa ho capito").font(.headline)
            if closed.isEmpty {
                Text("Ogni sessione chiusa aggiunge qui una riga.").foregroundColor(.secondary)
            }
            ForEach(Array(closed.prefix(12).enumerated()), id: \.offset) { _, c in
                VStack(alignment: .leading, spacing: 3) {
                    if let u = c["understood"] as? String, !u.isEmpty {
                        Text(u).font(.body).fixedSize(horizontal: false, vertical: true)
                    }
                    Text(meta(c)).font(.caption).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                Divider()
            }
        }
    }

    private func meta(_ c: Checkins.Row) -> String {
        var parts = [when(c["opened"] as? String ?? "")]
        if let aim = c["aim"] as? String { parts.append("Obiettivo: \(aim)") }
        if let left = c["leaving"] as? String, !left.isEmpty { parts.append("Lasciato indietro: \(left)") }
        if let m = c["made"] as? String, !m.isEmpty { parts.append("Fatto da me: \(m)") }
        if let r = c["reached"] as? String { parts.append(CheckinPanel.reached[r] ?? r) }
        if let l = c["load"] as? String { parts.append(CheckinPanel.load[l] ?? l) }
        if let d = c["defend"], let m = c["mine"], let k = c["calm"] { parts.append("Difendere \(d) · Mio \(m) · Calma \(k)") }
        return parts.joined(separator: " · ")
    }

    // MARK: - Past days

    @ViewBuilder private var pastDaysList: some View {
        if !model.pastDays.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("Giorni passati").font(.headline)
                Text("Da pmset, che tiene circa una settimana.").font(.caption).foregroundColor(.secondary)
                ForEach(model.pastDays, id: \.day) { d in
                    HStack {
                        Text(dayLabel(d.day)).foregroundColor(.secondary)
                        Spacer()
                        Text("\(hm(d.start))–\(d.end.map(hm) ?? "?")").monospacedDigit().foregroundColor(.secondary)
                        Text(duration(d.netMinutes)).monospacedDigit().fontWeight(.semibold).frame(width: 64, alignment: .trailing)
                    }
                    .font(.subheadline)
                    Divider()
                }
            }
        }
    }

    // MARK: - Formatting

    private func hm(_ d: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: d)
    }

    private func duration(_ minutes: Int) -> String {
        minutes >= 60 ? "\(minutes / 60)h \(String(format: "%02d", minutes % 60))" : "\(minutes) min"
    }

    private func dayLabel(_ key: String) -> String {
        let p = DateFormatter()
        p.dateFormat = "yyyy-MM-dd"
        guard let d = p.date(from: key) else { return key }
        let f = DateFormatter()
        f.locale = Locale(identifier: "it_IT")
        f.dateFormat = "EEE d MMM"
        return f.string(from: d)
    }

    private func when(_ s: String) -> String {
        let p = DateFormatter()
        p.locale = Locale(identifier: "en_US_POSIX")
        let f = DateFormatter()
        f.locale = Locale(identifier: "it_IT")
        if s.count == 10 {
            p.dateFormat = "yyyy-MM-dd"
            f.dateFormat = "d MMM"
            return p.date(from: s).map { f.string(from: $0) + ", ora non registrata" } ?? s
        }
        p.dateFormat = "yyyy-MM-dd'T'HH:mm"
        f.dateFormat = "d MMM, HH:mm"
        return p.date(from: s).map { f.string(from: $0) } ?? s
    }
}

/// Open a session with an aim, or close the open one. Optional: nothing asks him to use it.
struct CheckinPanel: View {
    @ObservedObject var model: TodayModel

    static let reached = ["yes": "Arrivato", "partly": "Arrivato in parte", "no": "Non arrivato"]
    static let load = ["less": "Meno da fare", "same": "Tanto da fare quanto prima", "more": "Più da fare"]
    static let scales: [(key: String, question: String, low: String, high: String)] = [
        ("defend", "Saprei difendere le decisioni di oggi senza appunti?", "Per niente", "Del tutto"),
        ("mine", "Il ragionamento era mio?", "Soprattutto di Claude", "Del tutto mio"),
        ("calm", "Come mi sono sentito?", "Di fretta", "Calmo"),
    ]

    @ObservedObject var form: CheckinForm

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !model.checkinsReadable {
                Text("Il file dei check-in non si legge, quindi non scrivo nulla. Controlla Application Support/TWL/checkins.json.")
                    .foregroundColor(.orange)
            } else if let open = Checkins.openOne(model.checkins) {
                closeForm(open)
            } else {
                openForm
            }
            if !form.message.isEmpty {
                Text(form.message).font(.caption).foregroundColor(.secondary)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(NSColor.controlBackgroundColor))
        .cornerRadius(12)
    }

    private var openForm: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Sessione").font(.headline)
            Text("Facoltativo: scrivi un obiettivo quando vuoi.").font(.caption).foregroundColor(.secondary)
            field("Cosa voglio capire o costruire in questa sessione?", text: $form.aim, placeholder: "Capire…")
            field("Cosa lascio indietro oggi?", text: $form.leaving, placeholder: "Scelgo di non…")
            Button("Inizia con questo obiettivo") {
                let text = form.aim.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !text.isEmpty else { form.message = "Prima scrivi l'obiettivo, anche in poche parole."; return }
                let now = Date()
                var row: Checkins.Row = ["id": Checkins.id(for: now), "opened": Checkins.stamp(now), "aim": text]
                let left = form.leaving.trimmingCharacters(in: .whitespacesAndNewlines)
                if !left.isEmpty { row["leaving"] = left }
                save(row) { form.aim = ""; form.leaving = "" }
            }
            .buttonStyle(.borderedProminent)
        }
    }

    private func closeForm(_ open: Checkins.Row) -> some View {
        let id = open["id"] as? String ?? ""
        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("OBIETTIVO").font(.caption).foregroundColor(.secondary)
                Text(open["aim"] as? String ?? "").font(.title3).fixedSize(horizontal: false, vertical: true)
                if let left = open["leaving"] as? String, !left.isEmpty {
                    Text("Lascio indietro: \(left)").font(.caption).foregroundColor(.secondary)
                }
            }
            choice("Ci sono arrivato?", selection: $form.reachedPick, options: [("yes", "Sì"), ("partly", "In parte"), ("no", "No")])
            choice("La sessione mi ha lasciato più o meno da fare?", selection: $form.loadPick, options: [("less", "Meno"), ("same", "Uguale"), ("more", "Di più")])
            ForEach(Self.scales, id: \.key) { s in
                VStack(alignment: .leading, spacing: 4) {
                    Text(s.question).fontWeight(.semibold)
                    HStack {
                        Text(s.low).font(.caption).foregroundColor(.secondary)
                        Picker("", selection: Binding(get: { form.scalePicks[s.key] }, set: { form.scalePicks[s.key] = $0 })) {
                            ForEach(1...5, id: \.self) { n in Text("\(n)").tag(Optional(n)) }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(maxWidth: 220)
                        Text(s.high).font(.caption).foregroundColor(.secondary)
                    }
                }
            }
            field("Cosa ho capito oggi?", text: $form.understood, placeholder: "Una riga, con parole mie.")
            field("Cosa ho fatto io, con le mie mani, oggi?", text: $form.made, placeholder: "Facoltativo: scritto, deciso, costruito da me.")
            HStack {
                Button("Chiudi la sessione") {
                    let text = form.understood.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard let r = form.reachedPick, let l = form.loadPick, Self.scales.allSatisfy({ form.scalePicks[$0.key] != nil }), !text.isEmpty else {
                        form.message = "Per chiudere servono tutte le risposte."
                        return
                    }
                    var row: Checkins.Row = ["id": id, "reached": r, "load": l, "understood": text, "closed": Checkins.stamp(Date())]
                    for s in Self.scales { row[s.key] = form.scalePicks[s.key] }
                    let made = form.made.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !made.isEmpty { row["made"] = made }
                    save(row) { form.reachedPick = nil; form.loadPick = nil; form.scalePicks = [:]; form.understood = ""; form.made = "" }
                }
                .buttonStyle(.borderedProminent)
                Button("Metti da parte l'obiettivo") { save(["id": id, "setAside": true]) {} }
            }
        }
    }

    private func field(_ label: String, text: Binding<String>, placeholder: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).fontWeight(.semibold)
            TextField(placeholder, text: text, axis: .vertical)
                .lineLimit(2...5)
                .textFieldStyle(.roundedBorder)
        }
    }

    private func choice(_ label: String, selection: Binding<String?>, options: [(String, String)]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).fontWeight(.semibold)
            Picker("", selection: selection) {
                ForEach(options, id: \.0) { o in Text(o.1).tag(Optional(o.0)) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: 300)
        }
    }

    private func save(_ row: Checkins.Row, then reset: @escaping () -> Void) {
        form.message = ""
        model.saveCheckin(row) { ok in
            if ok { reset() } else { form.message = "Non salvato: il file dei check-in non si legge o non si scrive." }
        }
    }
}

/// The check-in fields while he types (kept outside the view: this toolchain has no @State).
final class CheckinForm: ObservableObject {
    @Published var aim = ""
    @Published var leaving = ""
    @Published var reachedPick: String?
    @Published var loadPick: String?
    @Published var scalePicks: [String: Int] = [:]
    @Published var understood = ""
    @Published var made = ""
    @Published var message = ""
}
