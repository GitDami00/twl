# Contesto di Progetto — Break Reminder & Pomodoro Timer (`break-reminder/context.md`)

## 1. Obiettivo del Progetto
Fornire un **Pomodoro Timer nativo, personalizzabile e con tracking delle sessioni** su macOS, combinato con un promemoria visivo non intrusivo per le pause basato sul personaggio animato **The Lazy Snob** su pannello flottante non-attivante (`340 × 340 pt`) e controllo completo dalla barra dei menu (`NSStatusItem`).

---

## 2. Funzionalità Principali

### Ciclo Pomodoro Completo & Fasi
- **Focus Session**: durata configurabile (default: **25 minuti**; opzioni 15, 20, 25, 30, 45, 50, 60 min).
- **Short Break**: pausa breve configurabile (default: **5 minuti**; opzioni 2, 3, 5, 10 min).
- **Long Break**: pausa lunga dopo $N$ pomodori completati (default: **15 minuti ogni 4 pomodori**; opzioni 10, 15, 20, 30 min ogni 2, 3, 4, 5, 6 cicli).
- **Modalità Avanzamento Ibrida**: configurabile tra avanzamento automatico continuo (*Focus $\rightarrow$ Break $\rightarrow$ Focus*) o conferma manuale (*Start Focus* / *Start Break*).

### Integrazione Sensori Intelligenti (macOS)
- **Auto-Pausa su Inattività**: se l'utente si allontana per $\ge 5$ minuti o blocca lo schermo/va in sleep, il timer Focus va in pausa automatica preservando il tempo residuo esatto, ripartendo al ritorno o sblocco.
- **Sospensione durante Call / Meeting**: se il microfono è in uso (Zoom, Meet, Teams), la comparsa del pannello di break viene posticipata con ricontrollo ogni 60 secondi.

### Menu Bar & Finestra Statistiche
- **Menu Bar (`NSStatusItem`)**:
  - Icona dinamica `timer` / `timer.slash`.
  - Conto alla rovescia in tempo reale configurabile (es. `24:15`, `☕ 4:30`, `⏸ 15:00`).
  - Menu contestuale con stato (`Focus #1 • 24m remaining`), riepilogo odierno (`Oggi: 4/8 🍅 (1h 40m)`), azioni immediate (*Pause/Resume Focus*, *Skip to Break*, *Take break now*, *Reset Cycle*, *Statistiche & Impostazioni...*).
- **Finestra Nativa Statistiche & Impostazioni**:
  - Scheda **Statistiche**: KPI del giorno (Pomodori vs Obiettivo, tempo effettivo di focus), grafico a barre degli ultimi 7 giorni, lista dettagliata delle sessioni recenti con stato completato/interrotto, pulsanti di esportazione in **CSV** e **JSON**.
  - Scheda **Impostazioni**: durate Focus, Short Break, Long Break, frequenza ciclo, obiettivo giornaliero, toggle avanzamento automatico, toggle conto alla rovescia in barra dei menu, toggle suoni ("Glass"), toggle avvio al login.

### Pannello Flottante ("The Lazy Snob")
- Pannello non-attivante (`340 × 340 pt`) centrato sullo schermo attivo con materiale adattivo Liquid Glass, zero furto focus tastiera, bottoni reattivi al primo clic (`Skip`, `5 more minutes`), animazione line-art fluida e badge distintivo per Pausa Breve vs Pausa Lunga con celebrazione a fine ciclo.

---

## 3. Struttura della Cartella
```text
break-reminder/
├── GEMINI.md                   # Regole tecniche e architetturali del progetto
├── context.md                  # Questo file di contesto
├── Package.swift               # Manifesto SwiftPM (BreakReminderCore, BreakReminder, SelfTest)
├── README.md                   # Guida utente per build, installazione, uso e rimozione
├── build.sh                    # Compilazione release, creazione bundle BreakReminder.app e codesign
├── install.sh                  # Installazione in ~/Applications, attivazione LaunchAgent
├── uninstall.sh                # Rimozione app e LaunchAgent
├── Resources/
│   └── AppIcon.icns            # Icona nativa macOS Liquid Glass (The Lazy Snob)
├── plans/
│   ├── break-reminder.md       # Piano operativo iniziale
│   └── pomodoro-timer.md       # Piano operativo evoluzione Pomodoro & Tracking
└── Sources/
    ├── BreakReminderCore/
    │   ├── BreakScheduler.swift        # State machine Pomodoro pura (focus, short/long break, auto-pause)
    │   └── SessionRecord.swift         # Modello dati sessioni tracciate (Codable)
    ├── BreakReminder/
    │   ├── main.swift                  # Entrypoint, AppDelegate e coordinamento controller
    │   ├── BreakPanelController.swift  # NSPanel non-attivante e gestione primo clic
    │   ├── BreakPanelView.swift        # Interfaccia SwiftUI del pannello (Lazy Snob + badge break)
    │   ├── LazySnobView.swift          # Personaggio line-art "Lazy Snob" e catalogo frasi
    │   ├── StatusBarController.swift   # Menu bar dinamico con countdown e azioni
    │   ├── SessionHistoryStore.swift   # Archiviazione atomica in sessions.json ed export CSV/JSON
    │   ├── StatsView.swift             # Vista SwiftUI a due schede: Statistiche e Impostazioni
    │   ├── StatsWindowController.swift # Finestra nativa per statistiche e preferenze
    │   ├── SettingsStore.swift         # Persistenza UserDefaults estesa ai parametri Pomodoro
    │   ├── SystemSignals.swift         # Inattività CGEventSource, microfono CoreAudio, lock/sleep
    │   └── LaunchAgentManager.swift    # Gestione launchctl per avvio al login
    └── SelfTest/
        └── main.swift                  # Suite di test deterministica per la state machine Pomodoro
```
