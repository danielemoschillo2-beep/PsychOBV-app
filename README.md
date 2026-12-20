# PsychOBV

**One small goal a day.** An iOS app, in Italian, inspired by behavioural psychology: a question in the
morning, one small goal for the day, a short reflection in the evening. No scores, no rankings, no judgement.

*[Versione italiana più sotto.](#italiano)*

![Light mode](docs/schermate-chiaro.png)
![Dark mode](docs/schermate-scuro.png)

> Personal project, in development. It is **not a medical device** and does not replace therapy; the app says so.

---

## How a day works

1. **Morning.** The app asks what you are bringing with you from yesterday. You write or dictate a few words.
2. **The answer.** A local engine reads the text and answers with one of a few responses: a small goal written
   by the app, a request to write your own, «your day is already full, nothing to add», a day off, or support.
3. **During the day.** The Home shows the goal and a «Fatto» (*done*) button. Holding it starts a small celebration
   and the tree grows.
4. **Evening.** One question, *how did today go?*, answered with a colour and, if you want, a few words.
5. **Any time.** «Parliamone» (*let's talk*): breathing, a ready-made message to a person you trust, and 112.

The background colour is information, not decoration: it tells you where the day is and how it is going.

## What is interesting in the code

**A deterministic morning engine** (`Engine/`)
- `StoryReader` reads the morning text with a dictionary of about 2,500 Italian words and expressions
  (`Resources/StoryLexicon.json`) plus Apple's on-device lemmatiser. It finds tiredness, tension, a full day,
  commitments, serious events and risk words.
- `MorningMemory` re-reads the last two weeks; `MorningEngine` decides with an ordered ladder of rules.
- Same text, same answer, always. Every decision can be inspected. No language model, no network.
- Rules are frozen (version 1.1); only the words in the JSON files change.

**A safety net** (`Engine/SafetyCheck.swift`)
- The same check runs on everything the person writes or dictates. Risk or violence words open a support page.
- Negations do not switch it off; only a short, explicit list of idioms does.

**Privacy by construction**
- No account, no server, no analytics. The app makes no network requests.
- Free text and personal fields are encrypted field by field with AES-GCM; the key lives in the Keychain.
- Dictation is on-device only, with no silent fallback to a remote service.
- App lock with a code and Face ID. The code is never stored: only a salted hash. Lock timers do not trust
  the device clock.

**Data that survives updates** (`Persistence/`)
- Versioned SwiftData schemas (`SchemaV1` frozen, `SchemaV2` current) with a migration plan.
- If the database cannot be opened, the app shows a recovery screen instead of crashing. Old files are moved
  aside, never deleted.

**Test benches** (`Debug/`, compiled only in DEBUG)
- Benches for the reader, the memory, the engine (44 scripted mornings), the safety net and the check-in.
- A population bench: 1,000 simulated people over 90 days, run through the real engine.
- A screen gallery that opens any screen on in-memory sample data, plus launch arguments to move the app's date,
  force a branch or generate history.

## Tech

Swift · SwiftUI · SwiftData · MVVM · CryptoKit · LocalAuthentication · Speech (on-device) · iOS 17+

About 140 Swift files and 25,000 lines; around 6,000 of them are debug tools that do not ship.

```
PsychOBV/PsychOBV/
  App/           clock (the app's day starts at 4 a.m.), lock, colours and fonts, haptics
  Models/        SwiftData models
  Engine/        logic without UI: reader, memory, engine, safety check, rollover, export
  ViewModels/    one per flow: onboarding, morning, evening, home, moment
  Views/         onboarding, check-ins, home, calendar, settings, lock, support…
  Persistence/   schemas and migration, encryption, Keychain
  Resources/     phrases and dictionary (JSON)
  Speech/        on-device dictation
  Debug/         test tools, DEBUG only
```

Open `PsychOBV/PsychOBV.xcodeproj` in Xcode and run on an iOS 17+ simulator. To build for a device, set your own
signing team.

## How it was built

I built PsychOBV with [Claude Code](https://claude.com/claude-code), Anthropic's AI coding tool.
I designed the product and made the decisions: what the app does and does not do, the engine's rules, the words,
the screens, the colours. Claude Code wrote most of the code, one step at a time, after I approved each plan.
I reviewed every step on the simulator, often with side-by-side boards of screens in light and dark mode.
The test benches in `Debug/` are part of the same method: the AI writes, the benches check, I decide.

## Status

The app works end to end on the simulator. Next: tests on a real iPhone, a pilot with a psychologist and a few of
her patients through TestFlight, then the App Store.

## Licence

© 2026 Daniele Moschillo. All rights reserved. The code is public to be read; it may not be copied, modified or
redistributed without written permission.

---

<a name="italiano"></a>

# PsychOBV (italiano)

**Un piccolo obiettivo al giorno.** App iOS in italiano ispirata alla psicologia comportamentale: una domanda la
mattina, un obiettivo piccolo per la giornata, una riflessione breve la sera. Niente punteggi, niente classifiche,
niente giudizi.

> Progetto personale, in sviluppo. **Non è un dispositivo medico** e non sostituisce una terapia, e l'app lo dice.

## Come va una giornata

1. **Mattina.** L'app chiede cosa porti con te da ieri. Scrivi o detti due parole.
2. **La risposta.** Un motore locale legge il testo e risponde: un obiettivo piccolo scritto dall'app, la
   richiesta di scriverlo tu, «la giornata è già piena», un giorno libero, oppure il supporto.
3. **Durante il giorno.** La Home mostra l'obiettivo e il tasto «Fatto». Tenendolo premuto parte una piccola
   festa e l'albero cresce.
4. **Sera.** Una domanda sola, *com'è andata oggi?*: un colore e, se vuoi, qualche parola.
5. **Quando serve.** «Parliamone»: il respiro, un messaggio pronto per una persona di fiducia, il 112.

Il colore dello sfondo è un'informazione, non una decorazione: dice a che punto è la giornata e come sta andando.

## Cosa c'è di interessante nel codice

- **Un motore del mattino deterministico.** Un dizionario di circa 2.500 parole ed espressioni, la memoria delle
  ultime due settimane, una scala di regole in ordine. Stesso testo, stessa risposta. Niente modelli linguistici,
  niente rete.
- **Una rete di sicurezza** su tutto quello che la persona scrive o detta: con parole di rischio o di violenza si
  apre la pagina di supporto.
- **Privacy per costruzione.** Niente account, niente server, nessuna richiesta di rete. I testi sono cifrati
  campo per campo (AES-GCM, chiave nel Keychain). La dettatura è solo sul telefono. Blocco con codice e Face ID.
- **Dati che reggono gli aggiornamenti.** Schemi SwiftData con versione e passaggio dall'una all'altra; se il
  database non si apre, una schermata di recupero invece di un crash.
- **Banchi di prova** (solo in DEBUG): lettore, memoria, motore, rete di sicurezza, e mille persone simulate per
  novanta giorni col motore vero.

Swift · SwiftUI · SwiftData · MVVM · iOS 17+. Si apre `PsychOBV/PsychOBV.xcodeproj` e si lancia su un simulatore.

## Come è stata fatta

Ho costruito PsychOBV con [Claude Code](https://claude.com/claude-code), lo strumento di Anthropic che scrive
codice con l'IA. Il prodotto e le decisioni sono miei: cosa fa l'app e cosa no, le regole del motore, le parole,
le schermate, i colori. Claude Code ha scritto gran parte del codice, un passo alla volta, dopo che avevo
approvato il piano. Ogni passo l'ho guardato sul simulatore, spesso su tavole di schermate in chiaro e in scuro.
I banchi di prova in `Debug/` fanno parte dello stesso metodo: l'IA scrive, i banchi controllano, io decido.

## Licenza

© 2026 Daniele Moschillo. Tutti i diritti riservati. Il codice è pubblico per essere letto; non può essere
copiato, modificato o ridistribuito senza un permesso scritto.
