# Piano Operativo: Animazione Ironica "Little Mac on Break" (`break-reminder/`)

**Stato:** Implementato (2026-11-02) — build release e `selftest` (39/39) superati; verifica visiva con `--test` da completare manualmente.

## 1. Obiettivo
Sostituire l'attuale animazione minimale (cerchio che respira + frase statica) con una mini-scenetta animata e ironica in SwiftUI/AppKit nativo:
- **Protagonista**: un piccolo Mac retrò/cartoon con braccia, gambe, scarpe da ginnastica ed espressioni facciali sullo schermo.
- **Entrata in scena sullo schermo**: il piccolo Mac entra camminando dal bordo dello schermo tirando con una corda il pannello `340×340` fino al centro del monitor.
- **Fase Relax (durante la pausa)**: arrivato al centro, il piccolo Mac fa un saltello dentro l'anello del timer, indossa gli occhiali da sole, accavalla/dondola le gambe e sorseggia un drink/caffè mentre l'anello si svuota.
- **Copy ironico in inglese a rotazione**: ad ogni pausa viene mostrata una frase sarcastica/ironica diversa (in inglese) al posto del testo statico.
- **Reazione stizzita su `Skip` / `5 more minutes`**: se l'utente salta o rimanda la pausa, il piccolo Mac abbassa gli occhiali, alza gli occhi al cielo / sbuffa con una nuvoletta di vapore e un commento sarcastico rapido (~0.8s) prima di trascinare via il pannello.

---

## 2. Architettura Tecnica e Vincoli Rispettati

1. **Palcoscenico Trasparente Non-Intrusivo (`BreakPanelController.swift`)**:
   - L'`NSPanel` mantiene rigorosamente `.nonactivatingPanel`, `.borderless`, `canBecomeKey = false`, `canBecomeMain = false`, `level = .statusBar`.
   - Per permettere al piccolo Mac di camminare dal bordo dello schermo fino al centro tirando il pannello `340×340`, la finestra trasparente copre una fascia orizzontale larga quanto lo schermo (`screenFrame.width × 420 pt`), centrata verticalmente.
   - **Click-through fuori dalla card**: `FirstMouseHostingView` implementa `hitTest(_:)` in modo che qualunque clic fuori dal rettangolo effettivo della card `340×340` restituisca `nil` (passando i clic alle app sottostanti), mentre i bottoni `Skip` e `5 more minutes` dentro la card continuano a rispondere al **primo clic** senza rubare il focus tastiera.

2. **Coreografia in 4 Fasi (`BreakPanelView.swift` + `LittleMacCharacterView.swift`)**:
   - **Fase 1 — `entering` (0.0s – 1.7s)**:
     - Il piccolo Mac entra camminando a passi ritmati (ciclo gambe/braccia e leggero bobbing verticale), inclinato in avanti per lo sforzo, tirando una corda tesa collegata al pannello `340×340` che scorre fino al centro dello schermo con una curva spring morbida.
   - **Fase 2 — `chilling` (durante il conto alla rovescia)**:
     - Il piccolo Mac è seduto in modalità vacanza al centro dell'anello di progresso: occhiali da sole scuri che scendono sugli occhi, tazza fumante / drink con cannuccia in mano, piedino che dondola a tempo e sorso periodico ogni pochi secondi.
   - **Fase 3 — `annoyedSkip` / `annoyedSnooze` (~0.85s al clic su Skip o 5 more minutes)**:
     - Gli occhiali da sole scivolano giù mostrando occhi infastiditi/alzati al cielo, compaiono sbuffi di vapore laterali e il testo cambia istantaneamente in una battuta pungente (es. *"Fine. Enjoy your spine curvature."* su Skip o *"5 minutes? Your lumbar discs called, they hate you."* su Snooze), mentre il piccolo Mac dà uno strattone alla corda e fa scivolare via il pannello.
   - **Fase 4 — `completed` (a `0:00`)**:
     - Il piccolo Mac fa l'occhiolino / saluta soddisfatto e il pannello sfuma via in `0.3s`.
   - **Accessibilità (`Reduce Motion`)**:
     - Se `accessibilityReduceMotion` è attivo, salta lo scorrimento lungo lo schermo e mostra direttamente la card al centro con il piccolo Mac in posa relax.

3. **Catalogo di Frasi Ironiche in Inglese (`BreakCopyCatalog`)**:
   - Selezione casuale (evitando di ripetere due volte di seguito la stessa frase) tra ~12 frasi ironiche in inglese per la pausa, più battute dedicate per `Skip` e `5 more minutes`.

---

## 3. File Coinvolti
- **Nuovo file** `Sources/BreakReminder/LittleMacView.swift`: disegno vettoriale nativo SwiftUI (`Canvas` / `Shape`) del piccolo Mac (case classico beige/grigio adattivo, schermo espressivo, braccia, gambe con sneakers, corda, occhiali da sole, drink/caffè e nuvolette di sbuffo) + catalogo frasi ironiche.
- **Modifica** `Sources/BreakReminder/BreakPanelView.swift`: integrazione delle fasi dell'animazione (`entering`, `chilling`, `annoyedSkip`, `annoyedSnooze`), layout della scena con corda + card `340×340` e gestione `Reduce Motion`.
- **Modifica** `Sources/BreakReminder/BreakPanelController.swift`: gestione del frame orizzontale per la camminata sullo schermo, `hitTest` limitato alla card attiva e transizione con reazione stizzita prima della chiusura su Skip/Snooze.
- **Verifica**: esecuzione di `swift run selftest`, `swift build -c release` e test visivo con `--test`.
