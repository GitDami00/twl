import AppKit
import TWLCore
import SwiftUI

/// The settings, shown as the second tab of the "Oggi" window.
struct SettingsPane: View {
    @ObservedObject var historyStore: SessionHistoryStore
    @ObservedObject var settings: SettingsStore
    var onSettingsChanged: (() -> Void)?

    var body: some View { settingsTab }

    // MARK: - Impostazioni Tab

    private var settingsTab: some View {
        ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: 20) {
                // 1. Sezione Selezione Modalità
                VStack(alignment: .leading, spacing: 10) {
                    Text("Modalità Operativa")
                        .font(.headline)

                    Picker("", selection: Binding(
                        get: { settings.appMode },
                        set: { newMode in
                            settings.appMode = newMode
                            onSettingsChanged?()
                        }
                    )) {
                        Text(AppMode.pomodoro.displayName).tag(AppMode.pomodoro)
                        Text(AppMode.breakReminder.displayName).tag(AppMode.breakReminder)
                    }
                    .pickerStyle(.segmented)

                    Text(settings.appMode == .breakReminder
                         ? "Promemoria automatico continuo per la salute degli occhi: pausa ogni 20 min per staccare dallo schermo, senza cicli né pause lunghe."
                         : "Sessioni di focus con pause brevi e una pausa lunga ogni N cicli.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .padding(.top, 2)
                }
                .padding(16)
                .background(Color(NSColor.controlBackgroundColor))
                .cornerRadius(12)

                // 2. Sezione Durate (contestuale alla modalità)
                VStack(alignment: .leading, spacing: 14) {
                    Text(settings.appMode == .breakReminder ? "Intervalli Promemoria" : "Durate Ciclo Pomodoro")
                        .font(.headline)

                    if settings.appMode == .breakReminder {
                        reminderDurationsGrid
                    } else {
                        pomodoroDurationsGrid
                    }
                }
                .padding(16)
                .background(Color(NSColor.controlBackgroundColor))
                .cornerRadius(12)

                // 3. Sezione Comportamento & Preferenze di sistema
                VStack(alignment: .leading, spacing: 14) {
                    Text("Comportamento & Menu Bar")
                        .font(.headline)

                    if settings.appMode == .pomodoro {
                        Toggle(isOn: Binding(
                            get: { settings.autoStartNextPhase },
                            set: {
                                settings.autoStartNextPhase = $0
                                onSettingsChanged?()
                            }
                        )) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Avanzamento automatico delle sessioni")
                                    .font(.body)
                                Text("Inizia automaticamente la pausa o il focus successivo senza dover cliccare Start.")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }

                        Divider()

                        Toggle(isOn: Binding(
                            get: { settings.showTimerInMenuBar },
                            set: {
                                settings.showTimerInMenuBar = $0
                                onSettingsChanged?()
                            }
                        )) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Mostra conto alla rovescia nella barra dei menu")
                                    .font(.body)
                                Text("Mostra minuti e secondi accanto all'icona (es. 24:15). Se disattivato, vedi solo l'icona.")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }

                        Divider()
                    }

                    Toggle(isOn: Binding(
                        get: { settings.soundEnabled },
                        set: {
                            settings.soundEnabled = $0
                            onSettingsChanged?()
                        }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Effetti sonori (\"Glass\")")
                                .font(.body)
                            Text("Riproduce un suono discreto all'inizio e al completamento della pausa.")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }

                    Divider()

                    Toggle(isOn: Binding(
                        get: { settings.startAtLogin },
                        set: { enabled in
                            settings.startAtLogin = enabled
                            DispatchQueue.global(qos: .utility).async {
                                LaunchAgentManager.setStartAtLogin(enabled: enabled)
                            }
                            onSettingsChanged?()
                        }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Avvia al login")
                                .font(.body)
                            Text("Mantiene TWL attivo in background all'avvio del Mac.")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                }
                .padding(16)
                .background(Color(NSColor.controlBackgroundColor))
                .cornerRadius(12)

                // 4. Dati
                VStack(alignment: .leading, spacing: 10) {
                    Text("Dati")
                        .font(.headline)
                    Text("Tutto resta su questo Mac, in ~/Library/Application Support/TWL.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    HStack {
                        Button("Esporta sessioni (CSV)") { exportCSVFile() }
                        Button("Esporta sessioni (JSON)") { exportJSONFile() }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(NSColor.controlBackgroundColor))
                .cornerRadius(12)
            }
            .padding(20)
        }
    }

    private var reminderDurationsGrid: some View {
        VStack(spacing: 12) {
            HStack {
                Text("Intervallo di lavoro:")
                    .frame(width: 160, alignment: .leading)
                Picker("", selection: Binding(
                    get: { settings.reminderIntervalMinutes },
                    set: {
                        settings.reminderIntervalMinutes = $0
                        onSettingsChanged?()
                    }
                )) {
                    ForEach(SettingsStore.allowedReminderIntervals, id: \.self) { mins in
                        Text("\(mins) minuti").tag(mins)
                    }
                }
                .frame(width: 150)
                Spacer()
            }

            HStack {
                Text("Durata pausa:")
                    .frame(width: 160, alignment: .leading)
                Picker("", selection: Binding(
                    get: { settings.reminderBreakMinutes },
                    set: {
                        settings.reminderBreakMinutes = $0
                        onSettingsChanged?()
                    }
                )) {
                    ForEach(SettingsStore.allowedReminderBreaks, id: \.self) { mins in
                        Text("\(mins) minuti").tag(mins)
                    }
                }
                .frame(width: 150)
                Spacer()
            }
        }
    }

    private var pomodoroDurationsGrid: some View {
        VStack(spacing: 12) {
            HStack {
                Text("Focus:")
                    .frame(width: 160, alignment: .leading)
                Picker("", selection: Binding(
                    get: { settings.focusMinutes },
                    set: {
                        settings.focusMinutes = $0
                        onSettingsChanged?()
                    }
                )) {
                    ForEach(SettingsStore.allowedFocusMinutes, id: \.self) { mins in
                        Text("\(mins) minuti").tag(mins)
                    }
                }
                .frame(width: 150)
                Spacer()
            }

            HStack {
                Text("Pausa Breve:")
                    .frame(width: 160, alignment: .leading)
                Picker("", selection: Binding(
                    get: { settings.shortBreakMinutes },
                    set: {
                        settings.shortBreakMinutes = $0
                        onSettingsChanged?()
                    }
                )) {
                    ForEach(SettingsStore.allowedShortBreakMinutes, id: \.self) { mins in
                        Text("\(mins) minuti").tag(mins)
                    }
                }
                .frame(width: 150)
                Spacer()
            }

            HStack {
                Text("Pausa Lunga:")
                    .frame(width: 160, alignment: .leading)
                Picker("", selection: Binding(
                    get: { settings.longBreakMinutes },
                    set: {
                        settings.longBreakMinutes = $0
                        onSettingsChanged?()
                    }
                )) {
                    ForEach(SettingsStore.allowedLongBreakMinutes, id: \.self) { mins in
                        Text("\(mins) minuti").tag(mins)
                    }
                }
                .frame(width: 150)
                Spacer()
            }

            HStack {
                Text("Frequenza Pausa Lunga:")
                    .frame(width: 160, alignment: .leading)
                Picker("", selection: Binding(
                    get: { settings.longBreakInterval },
                    set: {
                        settings.longBreakInterval = $0
                        onSettingsChanged?()
                    }
                )) {
                    ForEach(SettingsStore.allowedLongBreakIntervals, id: \.self) { count in
                        Text("Ogni \(count) pomodori").tag(count)
                    }
                }
                .frame(width: 150)
                Spacer()
            }

            Toggle(isOn: Binding(
                get: { settings.dailyTargetEnabled },
                set: {
                    settings.dailyTargetEnabled = $0
                    onSettingsChanged?()
                }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Obiettivo giornaliero di Pomodori")
                        .font(.body)
                    Text("Facoltativo, spento di base. Se acceso, accanto al totale di oggi compare \"/ N\".")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            .padding(.top, 4)

            if settings.dailyTargetEnabled {
                HStack {
                    Text("Obiettivo:")
                        .frame(width: 160, alignment: .leading)
                    Picker("", selection: Binding(
                        get: { settings.dailyTarget },
                        set: {
                            settings.dailyTarget = $0
                            onSettingsChanged?()
                        }
                    )) {
                        ForEach(SettingsStore.allowedDailyTargets, id: \.self) { count in
                            Text("\(count) pomodori").tag(count)
                        }
                    }
                    .frame(width: 150)
                    Spacer()
                }
            }
        }
    }

    // MARK: - Export helpers

    private func exportCSVFile() {
        let panel = NSSavePanel()
        panel.title = "Esporta sessioni (CSV)"
        panel.nameFieldStringValue = "pomodoro_sessions.csv"
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            let csv = historyStore.exportCSV()
            try? csv.write(to: url, atomically: true, encoding: .utf8)
        }
    }

    private func exportJSONFile() {
        let panel = NSSavePanel()
        panel.title = "Esporta sessioni (JSON)"
        panel.nameFieldStringValue = "pomodoro_sessions.json"
        panel.allowedContentTypes = [.json]
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            let json = historyStore.exportJSON()
            try? json.write(to: url, atomically: true, encoding: .utf8)
        }
    }
}
