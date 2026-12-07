# Piano Operativo: Evoluzione in Pomodoro Timer Nativo con Tracking (`break-reminder/`)

## 1. Obiettivo
Evolvere l'attuale applicazione macOS **Break Reminder** da semplice promemoria per micro-pause (20m/2m) a un **Pomodoro Timer completo, personalizzabile e con tracking delle sessioni**, preservando l'esperienza fluida e non intrusiva basata su **The Lazy Snob** e il rispetto rigoroso dei vincoli di sistema nativo macOS (zero dipendenze esterne, zero permessi invasivi, SwiftUI + AppKit).

---

## 2. Requisiti e Decisioni Concordate

1. **Ciclo Pomodoro Strutturato**:
   - Fasi: **Focus** (default: 25 min) $\rightarrow$ **Short Break** (default: 5 min) $\rightarrow$ **Long Break** (default: 15 min) ogni $N$ pomodori (default: 4).
   - Transizione tra sessioni **Ibrida e Configurabile**: opzione nelle preferenze per scegliere tra avanzamento automatico continuo oppure conferma manuale tramite pulsante (*Start Focus* / *Start Break*).
2. **Integrazione Sensori Intelligenti (macOS)**:
   - **Inattività ($\ge$ 5 min) o Blocco Schermo / Sleep**: **Auto-Pausa** della sessione Focus in corso. Al ritorno / sblocco, il timer riprende dal tempo rimanente esatto senza perdere i progressi.
   - **Microfono in uso (Call Zoom / Meet / Teams)**: alla scadenza del Focus, il break overlay viene posticipato automaticamente fino al rilascio del microfono (ricontrollo ogni 60s).
3. **Menu Bar (`NSStatusItem`)**:
   - Icona di stato e visualizzazione **configurabile**: opzione per mostrare il conto alla rovescia in tempo reale (es. `🍅 24:15` o `☕ 4:30`) oppure solo l'icona minimalista per evitare distrazioni.
   - Riepilogo rapido nel menu contestuale: stato ciclo (`Pomodoro 3 di 4`), timer rimanente, progressi odierni (`Oggi: 5/8 🍅 (2h 05m)`) e azioni immediate (*Start / Pause / Skip / Take Break*).
4. **Tracking & Statistiche**:
   - Persistenza automatica delle sessioni completate e interrotte in `~/Library/Application Support/BreakReminder/sessions.json`.
   - **Finestra Nativa di Statistiche & Preferenze** (apribile dalla barra dei menu):
     - Cruscotto del giorno: Pomodori completati vs Target giornaliero (default: 8), tempo di focus effettivo.
     - Grafico a barre degli ultimi 7–30 giorni (ore/pomodori al giorno).
     - Elenco cronologico recente delle sessioni con indicazione di completamento o interruzione.
     - Pulsante di esportazione dati in formato **CSV** e **JSON**.
5. **Personalizzazione Completa (`SettingsStore`)**:
   - Durata Focus (15, 20, 25, 30, 45, 50, 60 min).
   - Durata Short Break (2, 3, 5, 10 min).
   - Durata Long Break (10, 15, 20, 30 min).
   - Frequenza Long Break (ogni 2, 3, 4, 5 pomodori).
   - Obiettivo giornaliero (es. 4, 6, 8, 10, 12 pomodori).
   - Interruttore avvio automatico sessioni (On/Off).
   - Interruttore visualizzazione timer nella Menu Bar (On/Off).
   - Suoni abilitati (Glass all'inizio e fine sessione).
   - Avvio al login (LaunchAgent).

---

## 3. Architettura dei Componenti

```text
Sources/
├── BreakReminderCore/
│   ├── BreakScheduler.swift      # State Machine evoluta con supporto a Focus, Short/Long Break, cicli, auto-pausa
│   └── SessionRecord.swift       # Modello dati per il tracking delle sessioni (Codable)
├── BreakReminder/
│   ├── main.swift                # App Delegate e coordinamento controller
│   ├── SettingsStore.swift       # Gestione UserDefaults estesa ai parametri Pomodoro
│   ├── SessionHistoryStore.swift # Salvataggio su disco in sessions.json, query statistiche ed export CSV
│   ├── StatusBarController.swift # Menu bar dinamico, supporto a conto alla rovescia e scorciatoie Pomodoro
│   ├── BreakPanelController.swift# NSPanel non-attivante per i break (short e long)
│   ├── BreakPanelView.swift      # Pannello con The Lazy Snob, indicazione Short/Long Break e "Start Next Focus"
│   ├── LazySnobView.swift        # Personaggio e copy ironico arricchito per Pomodoro e Pausa Lunga
│   ├── StatsWindowController.swift # Finestra nativa macOS per Statistiche e Impostazioni
│   ├── StatsView.swift           # Vista SwiftUI: grafici di produttività, target giornaliero, storico ed export
│   ├── SystemSignals.swift       # Inattività CoreGraphics, microfono CoreAudio, blocco schermo
│   └── LaunchAgentManager.swift  # Avvio automatico al login
└── SelfTest/
    └── main.swift                # Suite di test estesa per la state machine Pomodoro
```

---

## 4. Fasi Operative di Implementazione

### Fase 1: Core State Machine & Modello Sessioni
- Creare `SessionRecord.swift` in `BreakReminderCore` con tracciamento di ID, tipo fase (`focus`, `shortBreak`, `longBreak`), data inizio, durata pianificata, durata effettiva e flag `completed`.
- Riscrivere la logica interna di `BreakScheduler.swift`:
  - Fasi: `.focus(startedAt, dueAt, duration, index)`, `.focusPaused(remaining, index, reason)`, `.shortBreak(startedAt, endsAt, index)`, `.longBreak(startedAt, endsAt, index)`, `.waitingForMic(...)`, `.idleBreakWait`, `.disabled`, `.manualWaitNextFocus`.
  - Gestione del contatore cicli Pomodoro ($1 \dots N$).
  - Gestione auto-pausa su inattività $\ge$ 5 min o blocco schermo, con ripresa automatica del tempo residuo.
  - Emissione eventi di completamento sessione per il tracking.
- Estendere `SelfTest` per verificare determinismo del ciclo completo (4 focus $\rightarrow$ pausa lunga), auto-pausa, snooze e skip.

### Fase 2: Persistenza e Motore Statistiche
- Implementare `SessionHistoryStore.swift` per gestire atomicamente `~/Library/Application Support/BreakReminder/sessions.json`.
- Aggiungere metodi analitici:
  - `todayStats() -> (completedCount: Int, totalFocusMinutes: Int)`
  - `dailyStats(lastDays: Int) -> [DaySummary]`
  - `exportCSV(to url: URL)`
- Estendere `SettingsStore.swift` per supportare tutti i nuovi parametri Pomodoro e la migrazione fluida delle vecchie preferenze.

### Fase 3: Finestra Nativa Statistiche & Preferenze
- Creare `StatsView.swift` in SwiftUI con design raffinato coerente con macOS Sonoma/Sequoia:
  - Tab "Statistiche": KPI del giorno (Pomodori fatti / Target, tempo totale), istogramma compatto degli ultimi 7/14 giorni, storico dettagliato e pulsante "Esporta dati CSV / JSON".
  - Tab "Preferenze": durate personalizzabili (Focus, Short Break, Long Break, frequenza ciclo, obiettivo giornaliero), toggle per conto alla rovescia nella barra, toggle auto-start, suoni e avvio al login.
- Creare `StatsWindowController.swift` basato su `NSWindowController` per gestire l'apertura singola, il focus e la chiusura della finestra.

### Fase 4: Adattamento Break Panel ("The Lazy Snob") & Menu Bar
- Aggiornare `BreakPanelView.swift`:
  - Differenziare visivamente la "Pausa Breve" dalla "Pausa Lunga" (con celebrazione per il completamento del ciclo!).
  - Se l'avvio automatico è disattivato, a fine pausa mostrare il pulsante "Inizia prossimo Pomodoro" con battuta contestuale di The Lazy Snob.
- Aggiornare `StatusBarController.swift`:
  - Supporto per il conto alla rovescia in tempo reale sul titolo del pulsante `NSStatusItem` (quando attivo).
  - Voci di menu contestuali: Start/Pause/Reset, contatore rapido odierno, voce "Statistiche e Storico...".

### Fase 5: Validazione, Build e Test
- Eseguire i test deterministici con `swift run selftest`.
- Compilare il pacchetto release con `build.sh`.
- Verificare la corretta installazione con `install.sh`.
- Aggiornare la documentazione: `context.md`, `README.md`, `GEMINI.md`.
