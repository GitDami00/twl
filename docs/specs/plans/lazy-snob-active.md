# Piano Operativo: "Lazy Snob" più attivo e ironico (`break-reminder/`)

**Stato:** Implementato (2026-11-02) — build release e `selftest` (39/39) superati.

## 1. Obiettivo
Rendere il personaggio line-art vivace ed ironico mantenendo lo stile minimal monocromatico: un "numero" ogni ~4s, movimenti fluidi e brevi, nuvolette rare, reazioni all'hover dei bottoni.

## 2. Repertorio di "numeri" (ordine casuale per ogni pausa, ~3.2s ciascuno + 1s di posa)
| # | Numero | Cosa fa | Nuvoletta (1 ogni ~3 numeri) |
|---|---|---|---|
| 1 | **Phone** | Tira fuori uno smartphone stilizzato sopra la faccia e scrolla col pollice | "lol" |
| 2 | **Fan** | Si fa aria con la mano, sbuffando | "phew" |
| 3 | **Fake nap** | Testa reclinata, bocca a "o", "z z z" che salgono | (le z) |
| 4 | **Newspaper** | Apre un giornalino a linee e gira pagina | "hm." |
| 5 | **Slide** | Scivola giù lungo l'anello e risale svogliato | "whee" |
| 6 | **Kick** | Dà calci all'anello: anello e countdown vibrano | "tick tock" |
| 7 | **Wink** | Abbassa gli occhiali, ti guarda e fa l'occhiolino | "you too." |
| 8 | **Get up!** | Ti indica e fa segno di alzarti | "up. now." |

## 3. Interazione con l'anello
- L'anello si svuota **simmetricamente verso l'alto** (dove è sdraiato lui), così resta sempre "appoggiato".
- Negli ultimi ~12% del tempo l'arco sotto di lui è minuscolo: si **aggrappa** nervoso, gambe che scalciano, nuvoletta "uh-oh".

## 4. Interazione con l'utente (hover, senza permessi)
- Posizione del mouse letta con `NSEvent.mouseLocation` (lettura semplice, nessun monitor globale, nessun permesso) confrontata con i rettangoli dei bottoni.
- **Hover su Skip** → scuote la testa e agita il dito, nuvoletta "nope.".
- **Hover su 5 more minutes** → abbassa gli occhiali e alza gli occhi al cielo, nuvoletta "again?".
- Click → reazione "whatever" attuale (invariata).

## 5. File
- `LazySnobView.swift`: renderer esteso (oggetti telefono/giornale, z, nuvolette, nuove pose braccia/testa/occhi).
- `BreakPanelView.swift`: scheduler dei numeri, anello simmetrico, shake anello, hover.
- `BreakPanelController.swift`: passa il frame del pannello al modello per l'hover.
- *Riduci movimento*: nessun numero animato, solo posa statica (hover mostra solo la nuvoletta).

## 6. Verifica
`./build.sh`, `selftest` 39/39, test visivo `--test`, poi `./install.sh`.
