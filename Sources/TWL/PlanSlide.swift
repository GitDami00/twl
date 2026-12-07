import AppKit
import SwiftUI
import TWLCore

/// The "Piano" slide (phase 6, 18 nov): his Master Plan, a calendar in time slots filled with
/// coloured, named blocks. The week's outcomes, the week at a glance, the chosen day in detail,
/// and, for today, the aim that opens the session check-in. One screen, a few minutes.
struct PlanSlide: View {
    @ObservedObject var model: TodayModel
    @ObservedObject var form: PlanForm
    @ObservedObject var checkin: CheckinForm

    static let firstHour = 6
    static let lastHour = 24
    static let hourHeight: CGFloat = 34

    private var day: String { form.day }
    private var isToday: Bool { day == Fmt.todayKey }
    private var blocks: [PlanBlock] { model.plan.blocks(for: day) }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            if !model.planReadable {
                Text("Il file del piano non si legge, quindi non scrivo nulla. Controlla Application Support/TWL/piano.json.")
                    .foregroundColor(.orange)
            }
            weekOutcomes
            weekStrip
            dayHeader
            HStack(alignment: .top, spacing: 20) {
                timeline
                    .frame(maxWidth: .infinity)
                VStack(alignment: .leading, spacing: 16) {
                    selectedBlock
                    if form.editingTags { tagEditor } else { newBlock }
                    totals
                }
                .frame(width: 250)
            }
            if isToday {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Prima di aprire Claude").font(.headline)
                    CheckinPanel(model: model, form: checkin)
                }
            }
            if !form.message.isEmpty {
                Text(form.message).font(.caption).foregroundColor(.secondary)
            }
        }
    }

    // MARK: - Week

    private var weekStart: String { HoursSummary.weekStart(day) ?? day }

    private var weekOutcomes: some View {
        let list = model.plan.settimane[weekStart] ?? []
        return Card {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Questa settimana").font(.headline)
                    Spacer()
                    Text("\(Fmt.day(weekStart)) – \(Fmt.day(HoursSummary.shift(weekStart, by: 6)))")
                        .font(.caption).foregroundColor(.secondary)
                }
                if list.isEmpty {
                    Text("Tre-cinque risultati, scritti il lunedì.").font(.caption).foregroundColor(.secondary)
                }
                ForEach(Array(list.enumerated()), id: \.offset) { i, text in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("\(i + 1).").foregroundColor(.secondary).monospacedDigit()
                        Text(text).fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        Button { removeOutcome(i) } label: { Image(systemName: "xmark.circle.fill").foregroundColor(.secondary) }
                            .buttonStyle(.plain)
                            .help("Togli")
                    }
                }
                if list.count < 5 {
                    HStack {
                        TextField("Un risultato della settimana…", text: $form.outcome)
                            .textFieldStyle(.roundedBorder)
                            .onSubmit(addOutcome)
                        Button("Aggiungi", action: addOutcome)
                            .disabled(form.outcome.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
            }
        }
    }

    private func addOutcome() {
        let t = form.outcome.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        var p = model.plan
        p.settimane[weekStart, default: []].append(t)
        save(p) { form.outcome = "" }
    }

    private func removeOutcome(_ i: Int) {
        var p = model.plan
        guard var list = p.settimane[weekStart], list.indices.contains(i) else { return }
        list.remove(at: i)
        p.settimane[weekStart] = list.isEmpty ? nil : list
        save(p) {}
    }

    /// Seven small columns, Monday to Sunday: the Master Plan at a glance. A click picks the day.
    private var weekStrip: some View {
        HStack(alignment: .top, spacing: 6) {
            ForEach(0..<7, id: \.self) { i in
                let d = HoursSummary.shift(weekStart, by: i)
                Button { form.pick(d) } label: {
                    VStack(spacing: 4) {
                        Text(Fmt.day(d, "EEE d").capitalized)
                            .font(.caption.weight(d == day ? .bold : .regular))
                            .foregroundColor(d == Fmt.todayKey ? .accentColor : .primary)
                        miniColumn(model.plan.blocks(for: d))
                            .overlay(RoundedRectangle(cornerRadius: 5).stroke(d == day ? Color.accentColor : Color.clear, lineWidth: 2))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func miniColumn(_ list: [PlanBlock]) -> some View {
        let total = CGFloat((Self.lastHour - Self.firstHour) * 60)
        let h: CGFloat = 90
        return ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: 5).fill(Color(NSColor.controlBackgroundColor))
            ForEach(list, id: \.self) { b in
                let top = CGFloat(max(0, b.start - Self.firstHour * 60)) / total * h
                let len = CGFloat(min(b.end, Self.lastHour * 60) - max(b.start, Self.firstHour * 60)) / total * h
                if len > 0 {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(PlanColor.of(b.color).opacity(0.75))
                        .frame(height: max(2, len))
                        .padding(.horizontal, 3)
                        .offset(y: top)
                }
            }
        }
        .frame(height: h)
        .clipped()
    }

    // MARK: - The day

    private var dayHeader: some View {
        HStack(spacing: 10) {
            Button { form.pick(HoursSummary.shift(day, by: -1)) } label: { Image(systemName: "chevron.left") }
                .help("Giorno prima")
            Text(Fmt.day(day, "EEEE d MMMM").capitalized).font(.title3.weight(.semibold))
            Button { form.pick(HoursSummary.shift(day, by: 1)) } label: { Image(systemName: "chevron.right") }
                .help("Giorno dopo")
            if !isToday { Button("Oggi") { form.pick(Fmt.todayKey) } }
            Spacer()
            Text(model.plan.isOwn(day) ? "Piano del giorno" : "Dal modello del \(weekdayName)")
                .font(.caption).foregroundColor(.secondary)
            Menu {
                Button("Usa questo giorno come modello del \(weekdayName)") { save(model.plan.savingAsModel(day)) { form.message = "Ora ogni \(weekdayName) parte da questo piano." } }
                    .disabled(blocks.isEmpty)
                Button("Torna al modello del \(weekdayName)") { save(model.plan.resetting(day)) { form.selected = nil } }
                    .disabled(!model.plan.isOwn(day))
            } label: { Image(systemName: "ellipsis.circle") }
            .menuStyle(.borderlessButton)
            .frame(width: 30)
            .help("Modello della settimana")
        }
    }

    private var weekdayName: String { Fmt.day(day, "EEEE") }

    /// The day as a calendar column, 06–24, one block per slot. A click on a block selects it.
    private var timeline: some View {
        let hours = Self.lastHour - Self.firstHour
        let height = CGFloat(hours) * Self.hourHeight
        return ZStack(alignment: .topLeading) {
            ForEach(0...hours, id: \.self) { i in
                HStack(spacing: 6) {
                    Text(String(format: "%02d", Self.firstHour + i))
                        .font(.caption2).monospacedDigit().foregroundColor(.secondary)
                        .frame(width: 22, alignment: .trailing)
                    Rectangle().fill(Color(NSColor.separatorColor)).frame(height: 1)
                }
                .offset(y: CGFloat(i) * Self.hourHeight - 6)
            }
            ForEach(blocks, id: \.self) { b in
                blockView(b)
                    .frame(height: max(14, y(b.end) - y(b.start) - 2))
                    .padding(.leading, 34)
                    .offset(y: y(b.start) + 1)
            }
            if isToday, let now = nowMinutes, now >= Self.firstHour * 60, now <= Self.lastHour * 60 {
                HStack(spacing: 0) {
                    Circle().fill(Color.red).frame(width: 7, height: 7)
                    Rectangle().fill(Color.red).frame(height: 1.5)
                }
                .padding(.leading, 28)
                .offset(y: y(now) - 3.5)
            }
        }
        .frame(height: height, alignment: .top)
        .padding(.top, 6)
    }

    private func y(_ minutes: Int) -> CGFloat {
        CGFloat(minutes - Self.firstHour * 60) / 60 * Self.hourHeight
    }

    private var nowMinutes: Int? {
        let c = Calendar.current.dateComponents([.hour, .minute], from: Date())
        return c.hour.map { $0 * 60 + (c.minute ?? 0) }
    }

    private func blockView(_ b: PlanBlock) -> some View {
        let color = PlanColor.of(b.color)
        let chosen = form.selected == b
        return Button { form.selected = chosen ? nil : b } label: {
            HStack(spacing: 0) {
                Rectangle().fill(color).frame(width: 4)
                VStack(alignment: .leading, spacing: 1) {
                    Text(b.name.isEmpty ? "Senza nome" : b.name).font(.callout.weight(.semibold)).lineLimit(1)
                    if b.minutes >= 45 {
                        Text("\(PlanBlock.clock(b.start))–\(PlanBlock.clock(b.end))").font(.caption2).monospacedDigit().foregroundColor(.secondary)
                    }
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(color.opacity(chosen ? 0.38 : 0.2))
            .background(Color(NSColor.windowBackgroundColor))   // hour lines stay behind the block
            .cornerRadius(5)
            .overlay(RoundedRectangle(cornerRadius: 5).stroke(chosen ? color : Color.clear, lineWidth: 1.5))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("\(b.name) \(PlanBlock.clock(b.start))–\(PlanBlock.clock(b.end))")
    }

    // MARK: - Editing

    @ViewBuilder private var selectedBlock: some View {
        if let b = form.selected, blocks.contains(b) {
            Card {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Circle().fill(PlanColor.of(b.color)).frame(width: 10, height: 10)
                        Text(b.name.isEmpty ? "Senza nome" : b.name).font(.headline)
                    }
                    Text("\(PlanBlock.clock(b.start))–\(PlanBlock.clock(b.end)) · \(Fmt.duration(b.minutes))")
                        .font(.subheadline).monospacedDigit().foregroundColor(.secondary)
                    HStack {
                        Button("Modifica") { form.edit(b) }
                        Button("Togli") { save(model.plan.removing(b, from: day)) { form.selected = nil } }
                    }
                }
            }
        }
    }

    private var newBlock: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(form.editing == nil ? "Nuovo blocco" : "Modifica blocco").font(.headline)
                    Spacer()
                    Button { form.startTags(model.plan.etichette) } label: { Image(systemName: "tag") }
                        .buttonStyle(.plain)
                        .foregroundColor(.secondary)
                        .help("Modifica le etichette")
                }
                TextField("Nome (studio, pranzo…)", text: $form.name)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(addBlock)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 6, alignment: .leading)], alignment: .leading, spacing: 6) {
                    ForEach(model.plan.etichette, id: \.self) { p in
                        Button { form.name = p.name; form.color = p.color } label: {
                            HStack(spacing: 5) {
                                Circle().fill(PlanColor.of(p.color)).frame(width: 7, height: 7)
                                Text(p.name).font(.caption).lineLimit(1)
                            }
                            .padding(.horizontal, 7).padding(.vertical, 3)
                            .background(Color.primary.opacity(form.name == p.name ? 0.12 : 0.05))
                            .cornerRadius(6)
                        }
                        .buttonStyle(.plain)
                    }
                }
                HStack(spacing: 7) {
                    ForEach(PlanBlock.colors, id: \.self) { c in
                        Button { form.color = c } label: {
                            Circle().fill(PlanColor.of(c)).frame(width: 16, height: 16)
                                .overlay(Circle().stroke(Color.primary, lineWidth: form.color == c ? 2 : 0).padding(-3))
                        }
                        .buttonStyle(.plain)
                        .help(PlanColor.name(c))
                    }
                }
                .padding(.vertical, 3)
                HStack {
                    DatePicker("Dalle", selection: $form.from, displayedComponents: .hourAndMinute)
                    DatePicker("alle", selection: $form.to, displayedComponents: .hourAndMinute)
                }
                .labelsHidden()
                .datePickerStyle(.field)
                HStack {
                    Button(form.editing == nil ? "Aggiungi" : "Salva", action: addBlock)
                        .buttonStyle(.borderedProminent)
                    if form.editing != nil { Button("Annulla") { form.clear() } }
                }
            }
        }
    }

    /// The tags, editable: name, colour, order of creation. A tag renamed or recoloured
    /// changes its blocks too, on every day and in the model; a tag removed leaves its blocks.
    private var tagEditor: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                Text("Etichette").font(.headline)
                ForEach(Array(form.tagDrafts.indices), id: \.self) { i in
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            Circle().fill(PlanColor.of(form.tagDrafts[i].color)).frame(width: 9, height: 9)
                            TextField("Nome", text: Binding(
                                get: { form.tagDrafts.indices.contains(i) ? form.tagDrafts[i].name : "" },
                                set: { if form.tagDrafts.indices.contains(i) { form.tagDrafts[i].name = $0 } }))
                                .textFieldStyle(.roundedBorder)
                            Button { form.tagDrafts.remove(at: i) } label: { Image(systemName: "minus.circle.fill").foregroundColor(.secondary) }
                                .buttonStyle(.plain)
                                .help("Togli l'etichetta (i blocchi restano)")
                        }
                        HStack(spacing: 5) {
                            ForEach(PlanBlock.colors, id: \.self) { c in
                                Button { form.tagDrafts[i].color = c } label: {
                                    Circle().fill(PlanColor.of(c)).frame(width: 12, height: 12)
                                        .overlay(Circle().stroke(Color.primary, lineWidth: form.tagDrafts[i].color == c ? 1.5 : 0).padding(-2))
                                }
                                .buttonStyle(.plain)
                                .help(PlanColor.name(c))
                            }
                        }
                        .padding(.leading, 15)
                    }
                }
                Button { form.tagDrafts.append(TagDraft(original: nil, name: "", color: "gray")) } label: {
                    Label("Nuova etichetta", systemImage: "plus")
                }
                .buttonStyle(.plain)
                .foregroundColor(.accentColor)
                Text("Un nome o un colore cambiato vale anche per i blocchi già in piano.")
                    .font(.caption).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button("Salva", action: saveTags).buttonStyle(.borderedProminent)
                    Button("Annulla") { form.editingTags = false; form.message = "" }
                }
            }
        }
    }

    private func saveTags() {
        let drafts = form.tagDrafts.filter { !($0.original == nil && $0.name.trimmingCharacters(in: .whitespaces).isEmpty) }
        let tags = drafts.map { PlanTag(name: $0.name, color: $0.color) }
        let renames = drafts.compactMap { d in d.original.map { (from: $0, to: PlanTag(name: d.name, color: d.color)) } }
        guard let next = model.plan.retagging(tags, renames: renames) else {
            form.message = "Ogni etichetta vuole un nome, e due etichette non possono chiamarsi uguale."
            return
        }
        save(next) {
            form.editingTags = false
            form.selected = nil
        }
    }

    private func addBlock() {
        let start = PlanForm.minutes(form.from)
        var end = PlanForm.minutes(form.to)
        if end == 0 && start > 0 { end = 24 * 60 }   // "alle 00:00" is midnight
        guard end > start else { form.message = "La fine del blocco viene dopo l'inizio."; return }
        var p = model.plan
        if let old = form.editing { p = p.removing(old, from: day) }
        let name = form.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let next = p.adding(PlanBlock(start: start, end: end, name: name, color: form.color), to: day) else { return }
        save(next) {
            form.selected = nil
            form.clear()
            form.from = form.to
            form.to = PlanForm.date(min(24 * 60 - 1, end + 60))
        }
    }

    @ViewBuilder private var totals: some View {
        let sums = DayPlan.minutesByName(blocks)
        if !sums.isEmpty {
            VStack(alignment: .leading, spacing: 5) {
                Text("Nel piano").font(.subheadline.weight(.semibold))
                ForEach(sums, id: \.name) { s in
                    HStack(spacing: 6) {
                        Circle().fill(PlanColor.of(s.color)).frame(width: 8, height: 8)
                        Text(s.name.isEmpty ? "Senza nome" : s.name).lineLimit(1)
                        Spacer()
                        Text(Fmt.duration(s.minutes)).monospacedDigit().foregroundColor(.secondary)
                    }
                    .font(.subheadline)
                }
            }
        }
    }

    private func save(_ p: DayPlan, then done: @escaping () -> Void) {
        form.message = ""
        model.savePlan(p) { ok in
            if ok { done() } else { form.message = "Non salvato: il file del piano non si legge o non si scrive." }
        }
    }
}

/// System colours, so they follow light and dark mode like Calendar.
enum PlanColor {
    static func of(_ key: String) -> Color {
        switch key {
        case "blue": return Color(NSColor.systemBlue)
        case "purple": return Color(NSColor.systemPurple)
        case "green": return Color(NSColor.systemGreen)
        case "orange": return Color(NSColor.systemOrange)
        case "teal": return Color(NSColor.systemTeal)
        case "pink": return Color(NSColor.systemPink)
        case "yellow": return Color(NSColor.systemYellow)
        default: return Color(NSColor.systemGray)
        }
    }

    static func name(_ key: String) -> String {
        ["blue": "Blu", "purple": "Viola", "green": "Verde", "orange": "Arancio", "teal": "Azzurro",
         "pink": "Rosa", "yellow": "Giallo", "gray": "Grigio"][key] ?? key
    }
}

/// A tag being edited: `original` is its name before the edit (nil for a new one).
struct TagDraft: Equatable {
    var original: String?
    var name: String
    var color: String
}

/// The slide's state while he works on it (kept outside the view: this toolchain has no @State).
final class PlanForm: ObservableObject {
    @Published var day = Fmt.todayKey
    @Published var selected: PlanBlock?
    @Published var editing: PlanBlock?
    @Published var name = ""
    @Published var color = "blue"
    @Published var from = PlanForm.date(9 * 60)
    @Published var to = PlanForm.date(11 * 60)
    @Published var outcome = ""
    @Published var message = ""
    @Published var editingTags = false
    @Published var tagDrafts: [TagDraft] = []

    func pick(_ d: String) { day = d; selected = nil; clear() }

    func startTags(_ tags: [PlanTag]) {
        tagDrafts = tags.map { TagDraft(original: $0.name, name: $0.name, color: $0.color) }
        message = ""
        editingTags = true
    }

    func edit(_ b: PlanBlock) {
        editing = b
        name = b.name
        color = b.color
        from = Self.date(b.start)
        to = Self.date(min(b.end, 24 * 60 - 1))
    }

    func clear() { editing = nil; name = ""; message = "" }

    static func minutes(_ d: Date) -> Int {
        let c = Calendar.current.dateComponents([.hour, .minute], from: d)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    static func date(_ minutes: Int) -> Date {
        Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: Date()) ?? Date()
    }
}
