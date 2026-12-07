# Piano Operativo: Break Reminder Overlay per macOS (`break-reminder/`)

## 1. Obiettivo
Sostituire l'attuale notifica `launchd` (`com.damiano.break-reminder`) con un'applicazione nativa macOS (`BreakReminder.app`) basata su AppKit + SwiftUI che mostra un pannello flottante non-attivante di 340×340 pt al centro dello schermo dove si trova il cursore, con animazione di respirazione (ciclo di 8s, disattivata con Reduce Motion), anello di progresso, conto alla rovescia di 2 minuti, controlli rapidi (`Skip`, `5 more minutes`) e icona nella barra dei menu (`NSStatusItem`).

## 2. Architettura e Moduli (`Sources/`)
1. **`BreakScheduler.swift` (Core State Machine pura)**
   - Orologio e segnali iniettabili (`now: Date`, `idleSeconds: TimeInterval`, `isMicInUse: Bool`, `isLockedOrAsleep: Bool`).
   - Valutazione basata sul tempo reale trascorso (timer ogni 15s, o 1s durante la pausa / attesa microfono):
     - Scadenza intervallo lavoro (default 20 min) → avvia pausa.
     - Inattività `>= 5 min` → azzera e riavvia il timer di 20 min al ritorno.
     - Schermo bloccato / display o Mac in stop → nasconde eventuale pannello, riavvia i 20 min allo sblocco/risveglio.
     - Microfono attivo alla scadenza → rimanda la pausa, ricontrolla ogni minuto e mostra entro 1 minuto dal rilascio del microfono.
     - `Skip` → chiude pannello e riavvia i 20 min.
     - `5 more minutes` → chiude pannello e riprogramma tra 5 min.
     - Fine pausa (`0:00`) → chiude pannello, suona "Glass" (se audio attivo) e riavvia i 20 min.
     - Disattivazione o pausa manuale → chiude eventuale pannello e sospende le notifiche.
2. **`SystemSignals.swift` (Rilevamento stato sistema senza permessi invasivi)**
   - Inattività: `CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: ...)`.
   - Microfono attivo: CoreAudio `kAudioHardwarePropertyDefaultInputDevice` + `kAudioDevicePropertyDeviceIsRunningSomewhere` (sola lettura stato, nessun prompt permessi).
   - Blocco schermo / Sleep: `DistributedNotificationCenter` (`com.apple.screenIsLocked` / `com.apple.screenIsUnlocked`) e `NSWorkspace.shared.notificationCenter` (`willSleepNotification`, `didWakeNotification`, `screensDidSleepNotification`, `screensDidWakeNotification`).
3. **`SettingsStore.swift` & `LaunchAgentManager.swift`**
   - Persistenza su `UserDefaults` (`remindersEnabled`, `intervalMinutes`, `breakDurationMinutes`, `soundEnabled`, `startAtLogin`, `pausedUntil`).
   - Modalità `--test` (intervallo 20s, pausa 15s) in memoria senza sovrascrivere `UserDefaults`.
   - Gestione `com.damiano.break-overlay` tramite `launchctl bootstrap` / `bootout` su `gui/$(id -u)`.
4. **`BreakPanelController.swift` & `BreakPanelView.swift` (UI AppKit + SwiftUI)**
   - `NSPanel` con `.nonactivatingPanel` e `.borderless`, `level = .statusBar`, `collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]`.
   - Nessun furto del focus tastiera; pulsanti cliccabili al primo clic (`acceptsFirstMouse` / gestione diretta su `NSHostingView`).
   - Fade-in e fade-out di 0.3s, centrato sullo schermo che ospita `NSEvent.mouseLocation`.
   - Vista SwiftUI `340x340` con sfondo `VisualEffectView` (materiale di sistema light/dark), cerchio respirante (ciclo 8s, nascosto se `accessibilityReduceMotion` è attivo) + anello che si svuota, timer `2:00` monospaziato, testo guida e bottoni `Skip` / `5 more minutes`.
5. **`StatusBarController.swift` (Menu Bar)**
   - `NSStatusItem` con SF Symbol `eye` (attivo) / `eye.slash` (off o in pausa).
   - Voci: stato non cliccabile (`Next break in X min`, `Off`, `Paused until HH:mm`), `Reminders On`, sottomenu `Pause` (`1 hour`, `2 hours`, `Until tomorrow`), `Take a break now`, sottomenu `Settings` (Interval, Break length, Sound, Start at login), `Quit Break Reminder`.
6. **`SelfTest` (`Sources/SelfTest/main.swift`)**
   - Eseguibile di test che verifica ogni riga della tabella comportamentale della state machine con clock e segnali simulati.

## 3. Script, Documentazione e Migrazione
- `build.sh`: compila in release (`swift build -c release`), assembla `BreakReminder.app` con `Info.plist` (`LSUIElement = true`) e firma ad-hoc (`codesign --force -s -`).
- `install.sh`: build, copia in `~/Applications/BreakReminder.app`, installa e carica `com.damiano.break-overlay.plist`, verifica che il processo sia attivo e solo allora disattiva `com.damiano.break-reminder` con `launchctl bootout`.
- `uninstall.sh`: rimuove il nuovo agente e l'app, offrendo la riattivazione del vecchio job.
- Documentazione e contesto: `README.md`, `GEMINI.md`, `context.md`, `.gitignore`, aggiornamento di `context/progetti.md` e `GEMINI.md` radice.
