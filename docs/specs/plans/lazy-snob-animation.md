# Piano Operativo: "The Lazy Snob" — Animazione line-art minimal (`break-reminder/`)

**Stato:** Implementato (2026-11-02) — build release e `selftest` (39/39) superati; `LittleMacView.swift` rimosso. Verifica visiva a cura dell'utente.

## 1. Obiettivo
Sostituire il "Little Mac" colorato con un **omino stilizzato line-art**, monocromatico ed elegante, coerente con Liquid Glass / materiali di sistema macOS: pigro, sbruffone, ironico.

## 2. Personaggio e Stile
- **Tratto unico sottile** (`lineWidth ≈ 1.6`, `lineCap/lineJoin .round`) disegnato con `Path` / `Shape` SwiftUI.
- **Colore**: solo `Color.primary` (con opacità ridotte per dettagli secondari) → si adatta automaticamente a Light/Dark Mode e al vetro. Unico accento opzionale: `Color.accentColor` sull'anello di progresso, come oggi.
- Testa = cerchio, corpo = linee; **occhiali da sole minimal** (due piccole lenti piene + ponte), sopracciglio espressivo.
- Niente ombre, gradienti o colori saturi.

## 3. Coreografia
| Fase | Durata | Cosa succede |
|---|---|---|
| **Discesa** | ~1.6s | Scende dall'alto della card appeso a un filo sottile, già sdraiato, mani dietro la testa, gambe accavallate. Nessuna fatica: atterra con un piccolo rimbalzo sull'arco superiore dell'anello. Il filo si ritrae. |
| **Amaca (relax)** | durata pausa | Sdraiato sull'arco superiore dell'anello come su un'amaca: leggero dondolio, gamba accavallata che oscilla. Ogni ~9s micro-evento casuale: **sbadiglio** (bocca a "O", testa reclinata) oppure **si sistema gli occhiali** (mano che sale agli occhiali). |
| **Reazione Skip / 5 more minutes** | ~0.9s | Non si scompone: **abbassa gli occhiali** e **alza un sopracciglio**, fa un **gesto svogliato con la mano** ("whatever") e sotto compare la battuta sbruffona; poi fade-out. |
| **Fine pausa** | 0.3s | Fade-out come oggi. |
| **Riduci movimento** | — | Appare direttamente in posa amaca, statico. |

## 4. Battute (inglese, mix sbruffone + filosofico + salute)
- ~14 frasi pausa, es.: *"I'm on break. You should be too."* · *"I don't do overtime. Neither should your eyeballs."* · *"Productivity is a social construct. Water isn't."* · *"Your spine called. I let it go to voicemail, but you should call back."* · *"Look at something 6 metres away. Not me, I'm busy."*
- Reazioni Skip / Snooze, es.: *"Bold. Wrong, but bold."* · *"Sure. I'll be here. Lying down."* · *"5 more minutes? I've heard that one before."*
- Nessuna ripetizione consecutiva.

## 5. Architettura (semplificazione)
- Tutta l'animazione avviene **dentro la card 340×340** → il pannello torna a **340×340** e si eliminano palcoscenico largo, corda e `hitTest` personalizzato. I vincoli `NSPanel` (non-attivante, primo clic, nessun focus) restano invariati.
- File:
  - **Sostituito** `LittleMacView.swift` → `LazySnobView.swift` (personaggio line-art + `BreakCopyCatalog` riscritto).
  - **Modificato** `BreakPanelView.swift` (fasi discesa / amaca / reazione, rimozione logica di trascinamento).
  - **Modificato** `BreakPanelController.swift` (frame 340×340 centrato, mantiene il ritardo di ~0.9s per la reazione su Skip/Snooze).
- Logica di schedulazione intatta.

## 6. Verifica
- `./build.sh` + `.build/release/selftest` (39/39).
- Test visivo con `--test`, poi `./install.sh`.
- Aggiornamento `context.md`.
