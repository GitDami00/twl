# Regole di Progetto — Break Reminder (`break-reminder/GEMINI.md`)

Queste regole si applicano a tutti i file nella cartella `break-reminder/`. Contesto completo in [`context.md`](./context.md).

---

## 1. Vincoli Architetturali e di Stack
1. **Stack Nativo Puro**:
   - Solo Swift nativo con **AppKit** (per `NSPanel` e `NSStatusItem`) e **SwiftUI** (per il contenuto del pannello).
   - Vietato introdurre dipendenze di terze parti, Electron, Python o WebView.
   - Compilazione compatibile con **Command Line Tools** (`swift build -c release`) senza dipendere da Xcode completo o `xcodebuild`.
   - Modalità linguaggio Swift impostata a `.v5` in `Package.swift`.
2. **Comportamento della Finestra (`NSPanel`)**:
   - Il pannello deve usare `.nonactivatingPanel` e `.borderless`, `canBecomeKey = false`, `canBecomeMain = false`, `level = .statusBar`, `collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]`.
   - Non deve mai rubare il focus della tastiera all'applicazione attiva né intercettare `Space` o `Return`.
   - I pulsanti (`Skip`, `5 more minutes`) devono rispondere al **primo clic** senza richiedere un clic preliminare di attivazione finestra.
3. **Zero Permessi Invasivi**:
   - Nessun permesso di Accessibilità, Registrazione Schermo o Microfono.
   - Vietato usare monitor globali della tastiera (`NSEvent.addGlobalMonitorForEvents`).
   - Stato microfono letto esclusivamente via CoreAudio (`kAudioDevicePropertyDeviceIsRunningSomewhere` sul dispositivo di input di default).
   - Tempo di inattività letto via `CGEventSource.secondsSinceLastEventType(.combinedSessionState, ...)`.

---

## 2. Gestione LaunchAgent e Test
1. **LaunchAgent (`com.damiano.break-overlay`)**:
   - Installato in `~/Library/LaunchAgents/com.damiano.break-overlay.plist` con `RunAtLoad = true` e `KeepAlive = { SuccessfulExit = false }` (riavvio automatico solo in caso di crash; `Quit` esce con codice `0` e non viene riavviato).
2. **Testabilità**:
   - Qualsiasi modifica alla logica di schedulazione in `Sources/BreakReminderCore/BreakScheduler.swift` deve essere coperta e verificata tramite `swift run selftest`.
   - La modalità `--test` (20s lavoro / 15s pausa) non deve mai persistere i propri valori in `UserDefaults`.
