# Opus-Review: P3 Lokale Persistenz und Migration

Pflicht-Review nach `CLAUDE.md` §8 (Persistenz, Datenintegrität, Migration – riskant und schwer
reversibel). Vom Hauptagenten dokumentiert; Opus selbst legt keine Dateien an.

## Runde 1 — Erstprüfung

**Auftrag:** Unabhängige, rein lesende Prüfung des vollständigen P3-Pakets
(`Sources/AusgabenPersistenz/`, `Tests/AusgabenPersistenzTests/`, zugehörige Doku- und
Skriptänderungen) gegen ADR-003, ADR-004, ADR-009, `repository-vertraege.md` und
`persistenz-schema.md`.

**Geprüfter Stand:** Vollständiger, mit `git add -A` gestagter Diff des P3-Pakets (vor dem ersten
P3-Commit).

**Ergebnis: `REVISION_REQUIRED`**

> **B1 – Datenintegrität, blockierend:** `loeschen(...)` und
> `InstallationszustandSpeicher.schreiben(_:)` rufen `context.save()` ohne `do/catch` +
> `rollback()` auf. Da der Actor **einen** langlebigen `ModelContext` für alle sechs Protokolle
> hält, bleibt ein fehlgeschlagenes `delete` als pending change stehen und wird vom nächsten
> erfolgreichen `save()` eines beliebigen `speichern(...)` mitcommittet.
>
> **B2 – Testaussagekraft, blockierend:** Kein Test schreibt in einen Store, schließt ihn und
> öffnet ihn erneut; die Haltbarkeit über einen App-Neustart – der Zweck von P3 – ist unbelegt.
> `AusgabenModelContainer.erzeugeProduktiv` hat weder Aufrufer noch Test.
>
> **B3 – Testaussagekraft, blockierend:** Kein Test führt parallele Schreibvorgänge gegen
> denselben `SwiftDataSpeicher` aus; die Kerninvariante aus ADR-009 §4.3 ist unter Nebenläufigkeit
> ungeprüft.
>
> **M1–M4 (Nachbesserung):** `haendlerNamenNachID()` stürzt bei doppelter Händler-ID ab
> (`Dictionary(uniqueKeysWithValues:)`); ein Dokukommentar in `SDEntitaetMitMetadaten.swift`
> behauptet ein Wurfverhalten, das `Kalendertag(ausUTCDatum:)` nicht zeigt; der Per-Treffer-
> JSON-Rundlauf in `suchen(...)` fehlt in der K14-Einschränkung; `projektstruktur.md` behauptet
> eine Xcode-Verdrahtung von `AusgabenPersistenz`, die `project.pbxproj` nicht zeigt.
>
> **Kleinere Befunde:** fehlender Tie-Break in `alle(...)`/`fuerKategorie(...)`; `loeschen`
> vergibt keine Änderungskennung (nirgends als Abgrenzung dokumentiert); fehlende
> Vor-Migrations-Sicherung (ADR-003 §4) nicht unter „Nicht Teil dieses Pakets" genannt;
> `SchemaV2.swift`-Kommentar „verwirft" widerspricht dem tatsächlichen Wurfverhalten.
>
> **Bewertung der Kernfragen:** CloudKit-Auflagen eingehalten; Fremdschlüssel-statt-Beziehung
> sauber begründet; Atomarität im `speichern`-Pfad erfüllt, im `loeschen`-Pfad nicht (B1); `SchemaV2`
> allein für den Migrationstest ist **kein** Over-Engineering (ADR-003 §6 verlangt das wörtlich);
> Migrationstest mehr als ein Feigenblatt, aber `waehrungscode` im `didMigrate` durch den
> Attribut-Vorgabewert ununterscheidbar.

Vollständiger Wortlaut im Session-Transkript des Hauptagenten; obiges ist die vom Hauptagenten
erstellte Zusammenfassung der wesentlichen Befunde.

## Nachbesserung nach Runde 1

- `sichernMitRollback()` eingeführt und für **jeden** `context.save()`-Aufruf verwendet (auch die
  vier `loeschen(...)`-Methoden, `InstallationszustandSpeicher.schreiben(_:)`, der Bootstrap der
  Installationszustand-Zeile).
- `Tests/AusgabenPersistenzTests/DurabilitaetUndNebenlaeufigkeitTests.swift` neu: Haltbarkeitstest
  über `erzeugeAnURL(_:)` mit Container-Neuöffnen; Nebenläufigkeitstest mit 25 gleichzeitigen
  `speichern(...)`-Aufrufen auf einen Speicher (`withThrowingTaskGroup`).
- `haendlerNamenNachID()` auf `Dictionary(_:uniquingKeysWith:)` umgestellt.
- Dokukommentar in `SDEntitaetMitMetadaten.swift` korrigiert.
- `persistenz-schema.md`: K14-Einschränkung um den JSON-Rundlauf ergänzt; Xcode-Verdrahtung in
  `projektstruktur.md`/`systemuebersicht.md` korrigiert (nur `AusgabenDomain` tatsächlich
  verlinkt); Tie-Break-Sortierung in allen vier Stammdaten-`alle(...)`/`fuerKategorie(...)`
  ergänzt; `loeschen`-Änderungskennung und fehlende Vor-Migrations-Sicherung explizit als bewusste
  Abgrenzung dokumentiert; `SchemaV2.swift`-Kommentar korrigiert.
- `Tests/AusgabenPersistenzTests/AusgabeMappingFehlerTests.swift` neu: deckt
  `AusgabeMappingFehler.unbekannteHerkunft`/`.unbekannteWaehrung` ab.
- Drei weitere Tests in `AusgabeRepositoryPersistenzTests.swift`: leerer Bestand, leerer
  Volltext-String, dangling Fremdschlüssel.

## Runde 2 — Nachprüfung

**Hinweis zur Sitzung:** Die erste Nachprüfungs-Sitzung wurde durch einen technischen Fehler
(„Your computer went to sleep mid-response") unterbrochen, nachdem Opus bereits einen offenen
Punkt notiert hatte („One raw `context.save()` remains in the migration plan"). Sie wurde mit
genau dieser offenen Frage fortgesetzt, keine neue Prüfung von vorn.

**Ergebnis: `APPROVED`**

> Zur offenen Frage (`Sources/AusgabenPersistenz/Schema/AusgabenMigrationPlan.swift:36`):
> unproblematisch. Der `context` der `didMigrate`-Closure wird von SwiftData während der
> Container-Initialisierung gestellt; `SwiftDataSpeicher.context` entsteht erst in
> `init(container:)`, also nachweislich nach Rückkehr aus `ModelContainer(...)`. Die
> Rollback-Zusicherung schützt genau vor Fremd-Commit „pending changes" im *geteilten* Kontext –
> dieses Szenario existiert im Migrationskontext nicht: Wirft `save()`, propagiert der Fehler aus
> `erzeugeAnURL(_:)`, der Container wird nie herausgegeben, der Migrationskontext verworfen.
>
> Ausgeführte Prüfungen: `./scripts/pruefen.sh` vollständig – swift-format lint --strict,
> `swift build -Xswiftc -warnings-as-errors`, `swift test --no-parallel` (246 Tests / 32 Suiten
> grün), Architekturprüfung; zusätzlich `grep` über alle `context.save()`/`rollback()`-
> Aufrufstellen in `Sources/` (einziger roher `save()` ist der Migrations-Aufruf, alle sechs
> Repository-Schreibpfade nutzen `sichernMitRollback()` plus `catch { context.rollback() }`).
>
> Verbleibende Risiken (nachrangig, kein Nachbesserungsbedarf): (1) Bricht `didMigrate` ab, bleibt
> der Store schemaseitig auf V2, ohne dass die Notiz-Normalisierung erneut läuft – die fehlende
> Vorab-Sicherung ist unter „Nicht Teil dieses Pakets" (ADR-003 §4, P6) dokumentiert. (2) Der
> Fehlerzweig von `sichernMitRollback()` ist nur indirekt über fachliche Validierungsfehler
> geprüft, nicht über ein echtes `save()`-Scheitern.

Commit dieser Runde: `b54b8c6` — „P3: Lokale Persistenz und Migration (AusgabenPersistenz,
SwiftData)".

## Runde 3 — Nachbesserung „Erstschreibfall und Fehlerinjektion" (separater Auftrag)

Der Benutzer hat trotz der in Runde 2 als „nachrangig, kein Nachbesserungsbedarf" eingestuften
Restrisiken eine gezielte Nachbesserung beauftragt: eine testbare Fehlerinjektion für echte
`save()`-Fehlschläge, eine genaue Prüfung des Erstschreibfalls (Bootstrap der
Installationszustand-Zeile), sowie die Verallgemeinerung des Opus-Review-Prozesses zu einer
Projektregel (dieser Abschnitt in `CLAUDE.md`, `.claude/agents/opus-reviewer.md`, `docs/reviews/`).

**Vorgenommene Änderungen (vor dem Review):**

- `SwiftDataSpeicher.naechsterTestFehlerBeimSpeichern`/`setzeNaechstenTestFehlerBeimSpeichern(_:)`/
  `anzahlSpeichernAufrufe` (alle nicht `public`, nur über `@testable import` sichtbar) als
  Fehlerinjektion und Aufrufzähler in `sichernMitRollback()`.
- `installationszustandZeile()` speichert eine neu angelegte Zeile nicht mehr eigenständig;
  `installationszustandZeileGespeichert()` (neu, nur für `lesen()`) übernimmt diese Garantie
  gezielt dort, wo sie wegen der fehlenden Durabilitäts-Zusicherung eines alleinstehenden
  `lesen()` weiterhin nötig ist. Ergebnis: Der allererste Schreibvorgang einer frischen
  Installation sichert Entität und neu angelegte Installationszustand-Zeile in einem `save()`
  statt in zwei getrennten.
- Neue Testdatei `TransaktionsFehlerinjektionTests.swift` (fünf Tests).
- `AusgabeMappingFehlerTests.swift` sowie drei weitere Tests in
  `AusgabeRepositoryPersistenzTests.swift` (aus derselben Iteration, unabhängig von den beiden
  Kernpunkten).

### Nachprüfung, erster Durchlauf: `REVISION_REQUIRED`

Ein neu gestarteter Opus-Reviewer erhielt den vollständigen bisherigen Bericht (Runden 1–2) plus
eine Zusammenfassung des neuen Diffs, ausdrücklich als gezielte Nachprüfung gerahmt (die
ursprüngliche Session war in diesem Kontext nicht fortsetzbar).

> **B1 (blockierend, Testaussagekraft — genau die beauftragte Lücke bleibt offen):**
> `SwiftDataSpeicher.swift:96-109`. Der Injektionszweig kehrt **vor** dem `do`-Block zurück und
> ruft ein *eigenes* `context.rollback()` auf. Der produktive Fehlerpfad
> `do { try context.save() } catch { context.rollback(); throw }` ist damit in keinem Test
> erreichbar — die Injektion dupliziert den Rollback, statt ihn auszuführen. Nachweis: Entfernt
> man `context.rollback()` in der catch-Klausel, bleiben alle 251 Tests grün.
>
> **B2 (nachrangig):** Der Test „…sofort **und dauerhaft**" prüft nur `anzahlSpeichernAufrufe == 1`
> im selben In-Memory-Kontext, nie die eigentliche Begründung (stabile `geraeteID` über einen
> Prozessneustart).
>
> Nicht beanstandet: Injektion wird genau einmal verbraucht; der rohe `context.save()` im
> Migrationsplan läuft korrekt nicht über die Injektion; die Aufteilung
> `installationszustandZeile()`/`…Gespeichert()` selbst ist korrekt.

### Behebung

- `sichernMitRollback()`: Fehlerinjektion in den `do`-Block verschoben, vor `try context.save()`,
  mit nur noch einem `context.rollback()` in der `catch`-Klausel. **Verifiziert durch das von Opus
  vorgeschlagene Experiment:** `context.rollback()` temporär entfernt → der `loeschen`-Test schlägt
  reproduzierbar fehl (2 Issues) → wieder eingesetzt → alle 252 Tests grün. Damit belegt, dass der
  Test jetzt am produktiven Rollback-Zweig hängt, nicht an einem Duplikat.
- Neuer Test `testErstesLesenPersistiertGeraeteIDUeberNeustart`: dateibasierter Container, nur
  `lesen()`, Scope-Ende, unabhängiges Neuöffnen, `geraeteID`-Vergleich. Der bisherige Test wurde in
  `testErstesLesenSpeichertSofort` umbenannt und behauptet seither nur noch, was er tatsächlich
  prüft (Aufrufzählung im selben Kontext).
- `docs/architecture/persistenz-schema.md`: „jeder `context.save()`-Aufruf" auf „innerhalb von
  `SwiftDataSpeicher`" präzisiert, mit explizitem Verweis auf die Ausnahme im Migrationskontext.
  Doc-Kommentar an `naechsterTestFehlerBeimSpeichern` ergänzt, der den B1-Fehler und seine
  Behebung festhält.

### Nachprüfung, zweiter Durchlauf: `APPROVED`

Derselbe Reviewer (per `SendMessage` fortgesetzt) erhielt den Diff der Behebung samt
Verifikationsschritten.

> **B1 behoben und strukturell nachgewiesen:** Die Injektion wirft jetzt innerhalb des `do`-Blocks
> vor `try context.save()`; es existiert nur noch ein einziger `context.rollback()` in der
> `catch`-Klausel. `loeschen(...)` besitzt kein eigenes `catch`, also kann der nach
> `context.delete(...)` ausstehende Pending-Change ausschließlich durch diesen einen Rollback
> zurückgerollt werden — der Löschungstest hängt zwangsläufig daran.
>
> **B2 behoben:** `testErstesLesenPersistiertGeraeteIDUeberNeustart` ist genau der geforderte
> Nachweis der Zusicherung „stabile, beim ersten Start erzeugte Kennung"; die Aufrufzählung ist
> korrekt umbenannt und behauptet nur noch, was sie prüft.
>
> Ausgeführte Prüfungen: Lektüre von `sichernMitRollback()` im Endzustand, des vollständigen neuen
> Tests, des Doku-Diffs; `bash scripts/pruefen.sh` vollständig grün (252 Tests / 33 Suiten).
>
> Zwei nachrangige Doku-Ungenauigkeiten (kein Nachbesserungsbedarf, bei nächster Berührung
> mitnehmen): `persistenz-schema.md` und `testing/README.md` schrieben den Neustart-Nachweis
> zunächst noch dem umbenannten `testErstesLesenSpeichertSofort` statt dem neuen
> `testErstesLesenPersistiertGeraeteIDUeberNeustart` zu.
>
> Verbleibendes Risiko (bewusst in Kauf genommen): Ein `save()`-Fehlschlag bleibt simuliert statt
> real erzeugt; ungeprüft bleiben ein Fehlschlag innerhalb `installationszustandZeileGespeichert()`,
> Fehlerinjektion unter Nebenläufigkeit sowie ein Abbruch im Migrationskontext (Letzterer ist über
> die fehlende Vor-Migrations-Sicherung bereits als P6-Abgrenzung dokumentiert). Schlägt der
> allererste Schreibvorgang fehl, existiert danach keine Installationszustand-Zeile, und die
> nächste Anlage vergibt eine andere `geraeteID` als der fehlgeschlagene Versuch – nach außen
> unbeobachtbar, aber bislang undokumentiert.

Die beiden nachrangigen Doku-Ungenauigkeiten wurden im Anschluss noch behoben (`persistenz-schema.md`,
`testing/README.md` verweisen jetzt korrekt auf `testErstesLesenPersistiertGeraeteIDUeberNeustart`).

**Finales Urteil dieser Runde: `APPROVED`.**

## Runde 4 — P3b: Nachweis gegen den tatsächlich persistierten Store (separater Auftrag)

Der Benutzer hat trotz „kein Nachbesserungsbedarf" beauftragt, die drei Fehlerinjektionstests
(Neuanlage, Aktualisierung, `loeschen`) zusätzlich über einen **frischen** `SwiftDataSpeicher`
gegen denselben `ModelContainer` zu prüfen – nicht nur über den Actor/Context, der den Fehlschlag
selbst verursacht hat. Ein neuer `ModelContext` sieht ausschließlich tatsächlich persistierte
Daten; das belegt die Atomaritätszusage gegen den wirklich gespeicherten Stand, nicht nur gegen
einen möglicherweise fehlerhaft „vergesslichen" ursprünglichen Context.

**Vorgenommene Änderungen (vor dem Review):**

- Alle drei Tests in `TransaktionsFehlerinjektionTests.swift` von `neuerSpeicher()` (gibt den
  `ModelContainer` nicht heraus) auf direktes `AusgabenModelContainer.erzeugeInMemory()` +
  `SwiftDataSpeicher(container:)` umgestellt, damit ein zweiter `SwiftDataSpeicher` gegen denselben
  Container erzeugt werden kann.
- Für jeden der drei Tests: nach den bestehenden Assertions über den ursprünglichen Speicher
  dieselben Prüfungen zusätzlich über einen frischen `SwiftDataSpeicher(container: container)`.
- Vor der Umsetzung mit einem temporären, nicht committeten Sanity-Test verifiziert, dass zwei
  `SwiftDataSpeicher`-Instanzen gegen denselben In-Memory-Container tatsächlich denselben
  zugrunde liegenden Store teilen (eine über den einen erfolgreich gespeicherte Entität ist über
  den anderen sichtbar) – das Muster beweist also grundsätzlich etwas, statt zwei unabhängig leere
  Contexts zu vergleichen.
- Nach der Umsetzung mit derselben Methode wie in Runde 3 verifiziert: `context.rollback()`
  temporär entfernt → der `loeschen`-Test schlägt mit drei statt vorher zwei Issues fehl
  (zusätzlich die neue Assertion über den frischen Speicher) → wieder eingesetzt → alle 252 Tests
  grün.
- Dateikommentar sowie `persistenz-schema.md`/`docs/testing/README.md` um die Begründung ergänzt.

**Kein Produktivcode geändert** (`git diff --cached --stat`: nur die Testdatei und zwei
Doku-Dateien) – der zuvor geprüfte und freigegebene Stand von `SwiftDataSpeicher.swift` bleibt
unberührt.

### Nachprüfung: `APPROVED`

Derselbe Reviewer (per `SendMessage` fortgesetzt; ein erster Versuch brach wegen eines
Session-Limits ohne Ergebnis ab und wurde erneut angestoßen) erhielt Auftrag und Diff.

> **Zu Frage 1 (teilen die beiden Speicher wirklich denselben Store?) — ja, und das belegt die
> Testsuite selbst, ohne den weggeworfenen Sanity-Test.** `#require(await
> frischesRepo.finden(id: angelegt.metadaten.id))` bzw. `!= nil` im `loeschen`-Test verlangt vom
> frischen Context eine Entität, die ausschließlich der erste `SwiftDataSpeicher` gespeichert hat.
> Legte `ModelContainer` pro `ModelContext` einen eigenen isolierten Speicherbereich an, wären
> beide Tests rot. Sie sind grün (selbst ausgeführt) — die Store-Teilung ist damit dauerhaft im
> Repository abgesichert, was das temporäre Experiment sogar überflügelt, weil es gegen künftige
> Regressionen wirkt.
>
> Nachrangiger Befund (kein Nachbesserungsbedarf, einzeilige Stärkung möglich): Für sich allein
> genommen beweist `testInjizierterFehlerBeiNeuanlage` das nicht – `finden(...) == nil` und
> `lokalerZaehler == 0` wären auch von einem völlig leeren, unabhängigen Store erfüllt; der Test
> borgt seine Beweiskraft von den beiden Geschwistertests. Ein zusätzlicher Vergleich der
> `geraeteID` schließt das lokal.
>
> Zu Frage 2 (Verifikationsmethode): ausreichend, strukturell unabhängig bestätigt (`loeschen(...)`
> hat kein eigenes `catch`, der einzig mögliche Rollback ist der eine in `sichernMitRollback()`).
>
> Ausgeführte Prüfungen: vollständige Lektüre der drei geänderten Tests und des
> Suite-Dateikommentars; `Testhilfen/Testkontext.swift` (bestätigt, dass die Umstellung auf
> `erzeugeInMemory()` sachlich notwendig war); `git diff --cached --stat`/`-- docs/`;
> `bash scripts/pruefen.sh` vollständig grün.
>
> Verbleibendes Risiko (unverändert zu Runde 3, zusätzlich): Die Fehlerinjektion deckt weiterhin
> nur `Kategorie` ab, nicht die identisch aufgebauten Pfade für `Ausgabe`, `Unterkategorie`,
> `Haendler`, `Zahlungsquelle`; der Injektions-Rollback läuft nur gegen In-Memory-Container, nie
> gegen einen dateibasierten Store; kein Test liest aus einem frischen Context, während im anderen
> echte ungesicherte Änderungen anstehen (nur nach einem bereits abgeschlossenen Fehlschlag).

**Vorgenommen nach der Nachprüfung:** `#expect(frischerZustand.geraeteID ==
zustandVorher.geraeteID)` in `testInjizierterFehlerBeiNeuanlage` ergänzt (die vorgeschlagene
einzeilige Stärkung), damit dieser Test unabhängig von den beiden Geschwistertests aussagekräftig
ist. `bash scripts/pruefen.sh` (252 Tests/33 Suiten) und `xcodebuild` erneut grün.

**Finales Urteil dieser Runde: `APPROVED`.**
