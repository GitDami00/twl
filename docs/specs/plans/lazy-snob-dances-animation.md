# Piano: Animazioni Dinamiche e Balletti del "Lazy Snob"

Questo piano descrive l'implementazione delle nuove animazioni del personaggio line-art, che si sposterà attorno all'intero cerchio della pausa esibendosi in balletti ritmici e gesti ironici di scherno.

---

## 1. Nuove Coreografie e Balletti (`SnobRoutine`)

Aggiungeremo al catalogo delle routine:
1. **`discoDance` ("Disco Fever")**:
   - In piedi sull'anello: mano sinistra sul fianco, braccio destro che punta alternativamente verso il cielo e verso il basso a ritmo di musica, con ancheggiamento sinusoidale.
   - Fumetto: *"unf unf"* / *"groove"*.
2. **`moonwalk` ("Moonwalk Snob")**:
   - Scivolata lenta orizzontale sull'arco superiore: piedi che scorrono alternati a passo di danza all'indietro, corpo inclinato all'indietro con occhiali da sole abbassati.
   - Fumetto: *"hee-hee"* / *"smooth"*.
3. **`lazyFloss` ("The Unbothered Floss")**:
   - Braccia dritte che oscillano ritmicamente davanti e dietro il busto a tempo veloce, ancheggiamento esagerato del bacino con espressione impassibile.
   - Fumetto: *"look at this"*.
4. **`hangUpsideDown` ("Bradipo / Bat Dance")**:
   - Si sposta a **ore 6 (in basso sotto il timer)**: appeso per i piedi a testa in giù, braccia conserte che dondolano a mo' di pendolo, guardando l'utente a testa in giù.
   - Fumetto: *"still there?"*.
5. **`sidePerchTap` ("Tip-tap a ore 3 / ore 9")**:
   - Seduto sul bordo laterale destro o sinistro: una mano appoggiata al cerchio, l'altra che picchietta l'orologio al polso, mentre le gambe a penzoloni ballano il tip-tap nel vuoto.
   - Fumetto: *"tick tock"*.
6. **`mockLaugh` ("Point & Laugh")**:
   - Punta il dito verso l'utente con l'altra mano sulla pancia, scuotendo il busto per le risate (*"you work, I dance"*).

---

## 2. Modifiche Architetturali

### A. Estensione di `LazySnobPose` & Geometria
- `ringAngleDegrees`: permette al personaggio di posizionarsi non solo a ore 12 (0°), ma di viaggiare fluidamente attorno all'anello (es. 90° = ore 3, 180° = ore 6, 270° = ore 9).
- `poseType`: definisce se la posa base è sdraiata (`.lounging`), in piedi ballerina (`.standingDance`), seduta di lato (`.perchedSide`) o appesa a testa in giù (`.hangingUpsideDown`).
- Parametri di battito ritmico: `danceBeat`, `hipOffset`, `armAngle`.

### B. Render Grafico in `LazySnobRenderer`
- Riorganizzazione del disegno dello scheletro line-art per supportare le nuove posture animate (in piedi, a penzoloni, a testa in giù).
- Integrazione delle movenze ritmiche mantenendo la grafica minimalista monocromatica (stile `Color.primary` coerente con Liquid Glass).

### C. Coordinamento in `BreakPanelView`
- Transizione morbida (interpolazione sinusoidale) quando il personaggio cambia posizione attorno all'anello tra un ciclo e l'altro (~ogni 4-5 secondi).
- Rotazione casuale continua delle routine di danza e scherno durante i 2 minuti di pausa.

---

## 3. Validazione e Test
1. Verifica della compilazione nativa Swift (`swift build -c release`).
2. Esecuzione della suite di test deterministica (`swift run selftest`).
3. Build e installazione di `BreakReminder.app` con codesign.
4. Test visivo rapido tramite la modalità `--test` integrata.
