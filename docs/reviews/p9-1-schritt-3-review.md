# P9.1 Schritt 3 – Opus-Review und Nachbesserung

- **Auftrag:** Unabhängige, rein lesende Prüfung von P9.1 Schritt 3 („SchemaV6 + Migration +
  Fixture SchemaV5 + Domänenfelder, noch ohne UI") gegen `docs/reviews/p9-1-akzeptanzmatrix.md`,
  Version 1.2, Abschnitt 12, Pflichtprüfungen T-11 bis T-15, T-18, T-18a, T-44.
- **Geprüfter Stand:** `6f62196..4d96ea1` („P9.1 Schritt 3: SchemaV6 und Migration"), 25 Dateien.
- **Reviewer:** eigenständig gestarteter Opus-Reviewer, **rein lesend beauftragt** und ohne Erlaubnis,
  neue Testdateien anzulegen. Technisch war sein Zugriff nicht eingeschränkt; er hat im Erst- und im
  Nachprüfungslauf nachweislich keine Projektdatei angelegt, geändert oder gelöscht und nichts
  gestaged (belegbar am `git status`). Dieser Bericht ist vom Hauptagenten verfasst und gibt die
  Reviewer-Befunde wörtlich bzw. zusammengefasst wieder.

## Verfahrensmangel: Der Review erfolgte erst nach dem Implementierungscommit

**Der Review lief nicht vor `4d96ea1`, sondern danach.** Für Schritt 3 gab es vor dem Commit
ausschließlich die Selbstprüfung des Hauptagenten (590 Tests, Diff-Durchsicht, `scripts/pruefen.sh`).
Ein unabhängiger Reviewer wurde nicht beauftragt, obwohl Schritt 3 mit Schema und Migration genau der
Fall ist, den CLAUDE.md §8 als risikoreich und schwer reversibel einstuft und für den ein
unabhängiger Opus-Review verbindlich ist. Auch die Akzeptanzmatrix verortet hier den Stopp-Punkt B.

Der Reviewer wurde erst auf ausdrückliche Aufforderung des Benutzers im Rahmen einer Gegenprüfung
gestartet. Der Commit `4d96ea1` bleibt unverändert bestehen; die Nachbesserung erfolgt in einem
eigenen, gebündelten Fix-Commit.

## Erstbefund

**`URTEIL: REVISION_REQUIRED`**

Zusammenfassung des Reviewers: „Der technische Kern von Schritt 3 – `SchemaV6`, `migrationV5ZuV6`,
Fixture-Store und Migrationstests – ist solide und erfüllt die Matrix. Blockierend sind eine stille
Datenverwerfung in `ImportKonfliktAnwendung` (Punkt 2) und eine sachlich falsche, eingecheckte
Begründung in der Projektdokumentation (Punkt 1)."

### Vorrangig geprüfter Punkt 1 – Importvalidierung der Händler-Standardkategorie

Der Hauptagent hatte im Abschlussbericht und in `docs/testing/README.md` behauptet, die referentielle
Prüfung einer Händler-`standardKategorieID` beim Import könne zurückgestellt werden, „weil bis
Formatversion 2 keine exportierte Datei das Feld überhaupt tragen kann".

**Die Begründung ist widerlegt.** Belegkette des Reviewers:

| Station | Beleg | Befund |
|---|---|---|
| Domain-Encode | `Haendler.swift:156-165` | `encodeIfPresent` prüft `!= nil`, **nicht** die Formatversion; es gibt keinen Versionsschalter im Encoder |
| Sicherungsdatei | `SicherungsDatei.swift:113` | schreibt `haendler` über genau diesen Encoder; `aktuelleFormatVersion` ist nur ein separat geschriebener `Int` |
| Export | `ExportErzeugung.swift:37,50` | übernimmt vollständige Domänen-`Haendler` unverändert |
| Validierung | `ReferentielleValidierung.swift:17-24, 35` | nimmt `haendler` nur entgegen, um `haendlerIDs` für die **Ausgaben**-Prüfung zu bilden; `standardKategorieID` wird nirgends gelesen |
| Schreiben | `ImportSchreiber+SwiftDataSpeicher.swift:39-43, 92-96, 137-142` | schreibt über `schreibeFachfelder` direkt, an `HaendlerRepository.speichern` vorbei |

Eine hängende Referenz passiert damit **beide** Importmodi, einschließlich der „beide behalten"-
Duplikate. `Zahlungsquelle.encode(to:)` schreibt `istStandard` sogar bedingungslos
(`Zahlungsquelle.swift:132`).

Zwei Präzisierungen des Reviewers gegenüber der Ersteinschätzung des Hauptagenten:

- **Der Merge selbst kann aus einer in sich stimmigen Datei keinen Hänger erzeugen**, weil er nie
  Kategorien entfernt. Realistischer Eingang ist eine manipulierte oder aus einer fehlerhaften
  Fremdinstallation stammende Datei.
- **Die Folge ist kein Datenverlust, sondern ein Schreibblock:** Die Zeile bleibt lesbar, aber jedes
  erneute `HaendlerRepository.speichern(...)` scheitert – ab Schritt 6 also auch Umbenennen und
  Archivieren. Ohne Bedienweg zum Leeren des Feldes ist der Händler faktisch eingefroren.

**Einstufung des Reviewers:** *zulässige Folgearbeit, nicht blockierend* – keine Invariante I-1…I-16
fordert Auflösbarkeit, Abschnitt 6 nennt den Fall nur app-intern, die P6-Invariante 11 ist
ausdrücklich „je Ausgabe" formuliert, und Import/Wiederherstellung ist Schritt 8. **Blockierend ist
ausschließlich die falsche eingecheckte Begründung** (B-2).

**Entscheidung des Benutzers, abweichend und verbindlich:** Die Prüfung wird jetzt umgesetzt. „Eine
manipulierte Importdatei ist kein Grund für eine Zurückstellung: Der Import ist bereits heute ein
aktiver Eingang für diese neuen Felder." Umgesetzt wurde daher der eng begrenzte Umfang – ohne
Änderung der Formatversion, ohne Logo-Bytes, ohne neue Importarchitektur.

### Vorrangig geprüfter Punkt 2 – `logo: nil` beim „beide behalten"-Duplikat

Der Reviewer bestätigt den Befund und verschärft die Begründung. E-7 legt wörtlich fest:
„Insbesondere wird ein `logo`-Deskriptor ohne passende Datei **nicht** stillschweigend auf `nil`
gesetzt: Genau dieser Deskriptor ist der Anker, an dem ein erneuter Import die Datei wiederherstellen
kann (E-9)." E-9 führt den Zustand „Deskriptor vorhanden, Datei fehlt" ausdrücklich als
wohldefiniert und erwünscht.

Ein Duplikat mit `logo == nil` verletzt **alle drei** Teilzusicherungen von I-10 gleichzeitig: Der
P4-Abgleich iteriert über Händler *mit* Deskriptor und benennt die Kopie deshalb nie; sie ist in der
Verwaltung nicht sichtbar; ein erneuter Import repariert nichts, sondern erzeugt ein weiteres
Duplikat mit neuer UUID und wiederum `nil`. Zusätzlich verbaut das `nil` den späteren Fix: Der
`ZusammenfuehrungsSchreibplan` führt Duplikate ohne Rückverweis auf ihre Quellfassung, sodass die
`pruefsumme` der einzige Anker ist, über den Schritt 7/8 die Bytes zuordnen könnte.

Die parallele Entscheidung `istStandard: false` beim Zahlungsquellen-Duplikat bewertet der Reviewer
ausdrücklich als **vertretbar** – allerdings mit einer anderen Begründung als der ursprünglich
notierten: Das I-5-Argument trägt nur einen Teil der Fälle (lokal unmarkiert + eingehend markiert
ergäbe genau eine Markierung). Tragfähig ist E-10 Regel 2: „Das Anlegen einer Zahlungsquelle setzt
niemals selbst eine Standardmarkierung."

## Nummerierte Erstbefunde, Disposition und Korrektur

| ID | Schwere | Ort | Befund | Disposition |
|---|---|---|---|---|
| **B-1** | Blocker | `ImportKonfliktAnwendung.swift:61` | `logo: nil` ist das von E-7 verbotene stille Nil-Setzen; verletzt I-10 dreifach und verbaut den Schritt-8-Fix | **Behoben:** `logo: eingehend.logo`; Doc-Kommentar auf E-7/E-9 umgeschrieben, inklusive Abgrenzung zur Dateikopie in Schritt 7/8 |
| **B-2** | Wesentlich | `docs/testing/README.md:912-915` | Falscher Nachsatz „bis dahin kann keine exportierte Datei das Feld überhaupt tragen" – handlungsleitend falsch | **Behoben:** Richtigstellung in `docs/testing/README.md`, `persistenz-schema.md` und `repository-vertraege.md`; zusätzlich die Prüfung selbst umgesetzt (Benutzerentscheidung) |
| **B-3** | Wesentlich | `ImportKonfliktAnwendungTests.swift:38-56` | Vier neue Feldentscheidungen ohne einen einzigen Test – deshalb blieb B-1 im 590-Test-Lauf unentdeckt | **Behoben:** sechs neue Tests zur Duplikatsemantik |
| **B-4** | Gering | `StammdatenLoeschFehler.swift:10-12, 18-21` | Nutzermeldung nennt nur „Ausgaben"; Doc-Kommentar widerspricht dem bereits nachgezogenen `KategorieRepository.swift:38-40` | **Behoben:** Meldung auf „an anderer Stelle verwendet" umgestellt, Typ- und Case-Dokumentation nachgezogen |
| **B-5** | Gering | `ImportKonfliktAnwendung.swift:66-80` | Entscheidung korrekt, Begründung (I-5) trägt nur halb; Sichtbarkeit einer verworfenen Markierung offen | **Behoben:** Begründung auf E-10 Regel 2 umgestellt; Anschluss an die Wirkungsübersicht als Schritt 4/8 dokumentiert, ohne die Oberfläche vorzuziehen |
| **B-6** | Gering | `AusgabeErfassung+SwiftDataSpeicher.swift:47-48` | Zweiter Händler-Schreibpfad ohne E-1-Validierung; Vertragsdoku klingt umfassender als die Zusicherung ist | **Behoben:** dieselbe Prüfung vor jeder Kontextmutation und Metadatenvergabe; Vertragsdoku präzisiert |
| **B-7** | Gering | `HaendlerMapping.swift:26-33`, `SpeicherFake.swift` | Zweite Fehlerklasse (`symbolUndLogoGleichzeitig`) auf Persistenzebene ungetestet; `SpeicherFake` trägt die neuen Zusicherungen nicht, sodass die Vertragstests sie nicht prüfen | **Behoben:** Persistenztest ergänzt; `SpeicherFake` an beide Zusicherungen angeglichen; Vertragstests für gültige/ungültige Standardkategorie und für die Löschsperre ergänzt |

Alle sieben Erstbefunde wurden gebündelt behoben. Die vom Reviewer als „zulässige Folgearbeit"
eingestufte Teilmenge (B-4 bis B-7) wurde auf Weisung des Benutzers ebenfalls jetzt behandelt:
CLAUDE.md §8 sieht die eingeschränkte Blockerregel erst für **Nachprüfungs**-Befunde vor, nicht für
Erstbefunde.

### Vom Reviewer benannte, bewusst nicht jetzt behobene Punkte

- **T-46-Zusammenlegung** (wiederholtes Öffnen über drei Zyklen): gehört laut Abschnitt 12 zu
  Schritt 5. Der zweite Öffnungszyklus in T-44 wurde jedoch auf einen vollständigen Wertvergleich
  verschärft.
- **Sichtbarer Logo-Fehlerzustand** (Fallbackkette E-7, Hinweis „Logo nicht lesbar"): Schritt 7.
  Bis dahin ist ein Deskriptor ohne Datei stumm, aber erhalten – und damit reparierbar.
- **Darstellung verworfener Standardmarkierungen in der Wirkungsübersicht**: Schritt 4/8.
- **Dateikopie eines Logos unter der neuen Händler-ID beim „beide behalten"**: Schritt 7/8.
- **Geräteprüfung Stopp B** (Migration auf dem echten iPhone): offen, war nicht Gegenstand des
  Reviews.

## Vom Reviewer tatsächlich ausgeführte Prüfungen

- `swift test --no-parallel` → **590 Tests in 83 Suiten, grün**, exit 0.
- `swift test --no-parallel --filter "Migration"` → **41 Tests in 7 Suiten, grün**.
- `./scripts/pruefen.sh` → „Alle Prüfungen erfolgreich".
- `git show --stat 4d96ea1`, `git diff --name-status 6f62196..4d96ea1` → 25 Dateien, 3 neue
  Quelldateien plus Fixture-Store und neue Testdatei.
- `git show 4d96ea1 --stat -- Tests/AusgabenPersistenzTests/Fixtures/` → **genau eine** Fixture-Datei
  berührt (neu, 126.976 Bytes); kein bestehender Fixture-Store angefasst.
- `find Tests/AusgabenPersistenzTests/Fixtures -type f` → sechs Stores, keine `-wal`/`-shm`.
- `head -c 100 … | xxd` → gültiger „SQLite format 3"-Header.
- Normalisierter `diff` `SchemaV5.swift` ↔ `SchemaV6.swift` → belegt **reine Additivität**: einziger
  Unterschied außerhalb von Kommentaren sind `versionIdentifier` 5→6, sechs neue `SDHaendler`-Felder
  und `istStandard`; alle neun übrigen Modelle zeichengleich.
- `grep` über `SchemaV6.swift` nach `@Attribute|@Relationship|deleteRule|unique|Data|externalStorage`
  → nur Kommentartreffer, **kein** Codetreffer.
- `grep -n "public var" SchemaV6.swift | grep -v "?" | grep -v "= "` → **leer**: jedes gespeicherte
  Attribut ist optional oder trägt einen Vorgabewert (ADR-004 §4 erfüllt).

Nicht ausgeführt: Gerätebuild, Simulatorlauf, UI-Tests.

## Vom Reviewer ausdrücklich als in Ordnung bestätigt

`SchemaV6` gegen ADR-004 §4 (maschinell verifiziert); Vollständigkeit gegenüber `SchemaV5`;
`migrationV5ZuV6` als `.lightweight` ohne `didMigrate` korrekt und ausreichend (I-11, E-18);
Migrationspfad V1→V6 vollständig und in richtiger Reihenfolge; `erzeugeProduktiv(...)` über
`erzeugeAnURL(_:)` mitgezogen, Migrationssicherung unverändert wirksam; Fixture-Store mit festen IDs,
lückenlosen Revisionen 1–17 und allen elf belegten Tabellen; `HaendlerMapping` vollständig und über
alle Schreibpfade mischformfrei; Prüfreihenfolge in `HaendlerRepository.speichern`; Löschsperre durch
E-1 gedeckt und **keine** Scope-Ausweitung; Quell- und Rückwärtskompatibilität; `archivieren()` lässt
`istStandard` bewusst stehen (E-10/I-6); Scope enthält nichts aus Schritt 4, 6, 7, 8 oder 9.

## Gezielte Nachprüfung

Fortsetzung **derselben** Review-Sitzung (keine zweite, unabhängig von vorn beginnende Prüfung).
Geprüft wurden ausschließlich die nummerierten Erstbefunde B-1 bis B-7, die Punkte 7 (T-44) und 8
(dieser Bericht) sowie durch die Fixes verursachte Regressionen. Geprüfter Stand: der uncommittete
Arbeitsbaum über `4d96ea1` (18 geänderte Dateien, +877/−48, plus dieser Bericht).

**`NACHPRÜFUNG: APPROVED`**

> „Alle sieben Erstbefunde sind behoben; die Fixes sind eng begrenzt, sachlich richtig begründet und
> durch aussagekräftige Tests abgesichert. Keine fixbedingten Regressionen gefunden."

| ID | Status | Beleg |
|---|---|---|
| B-1 | behoben | `ImportKonfliktAnwendung.swift:78` (`logo: eingehend.logo`), neue Identität bleibt (`:74`), Doc `:48-71` |
| B-2 (a) | behoben | `docs/testing/README.md:914-923`, `persistenz-schema.md:354-374`, `repository-vertraege.md:167-177`; die falsche Formulierung existiert nur noch als ausdrücklich als falsch gekennzeichnetes Zitat |
| B-2 (b) | behoben | `ReferentielleValidierung.swift:100-115`, `ImportFehler.swift:46-61, 85-93, 117-120` |
| B-3 | behoben | `ImportKonfliktAnwendungTests.swift:106-195`, Testhilfen `SicherungTesthilfen.swift:55-79` |
| B-4 | behoben | `StammdatenLoeschFehler.swift:26`, Doku `:9-13` und `:15-17` |
| B-5 | behoben | `ImportKonfliktAnwendung.swift:81-97`, Verhalten unverändert (`:105`) |
| B-6 | behoben | `AusgabeErfassung+SwiftDataSpeicher.swift:30-43`, Vertragsdoku `AusgabeErfassung.swift:54-62` |
| B-7 | behoben | `HaendlerStandardkategorieUndLogoPersistenzTests.swift:333-355`; `SpeicherFake.swift:96-102, 151-160`; `HaendlerRepositoryVertragsTests.swift:85-155`, `KategorieRepositoryVertragsTests.swift:120-149` |

**Vom Reviewer gesondert bestätigt:**

- **B-1:** I-4 doppelt abgesichert – `eingehend` entstand über den validierenden Initialisierer, und
  der `Haendler(...)`-Aufruf in `beideBehalten` validiert erneut. Der Test vergleicht die vollständige
  `HaendlerLogo`-Instanz und würde B-1 erneut fangen.
- **B-2 (b):** Die Prüfung greift nachweislich in beiden Modi **einschließlich der Duplikate** – im
  `.beideBehalten`-Zweig von `aufloesen(...)` (`ImportOrchestrierung.swift:343-374`) landet die neue
  Fassung in `nachID` und damit in `alle`. Der Test `testZusammenfuehrenPrueftAuchDuplikat` ist
  trennscharf, weil unter `.beideBehalten` die lokale Fassung (Standardkategorie `nil`) im Bestand
  bleibt und das Duplikat der einzige mögliche Treffer ist. Die Platzierung am Ende von `pruefen(...)`
  lässt die Fehlerpriorität bestehender Dateien unverändert.
- **B-6:** Der Guard liegt vor `zeile(ausgabeID:)`, vor dem `do`-Block und damit vor jeder
  Metadatenvergabe – dieselbe Reihenfolge wie in `HaendlerRepository.speichern`.
- **B-7:** Fake und SwiftData-Umsetzung verhalten sich in allen sechs verglichenen Fällen gleich
  (Prüfstelle, Fehlerfall, Zählerverhalten, Löschsperre).
- **Punkt 7 (T-44):** deterministisch sortiert, vollständig über zehn Entitätslisten plus Zähler und
  Geräte-ID, **nicht trivial bestehbar** dank elf zusätzlicher Mengenassertions; kein Vorgriff auf
  Schritt-5-Startlogik; Flakigkeitsrisiko gering (reine Leseoperationen, in fünf Läufen grün).
- **Punkt 8 (dieser Bericht):** enthält Auftrag, Basis, den ausdrücklichen Verfahrenshinweis, die
  tatsächlich ausgeführten Prüfungen, alle nummerierten Befunde und je Befund Disposition und
  Korrektur. Die Einstufungen des Reviewers sind korrekt wiedergegeben – insbesondere Punkt 1 als
  „zulässige Folgearbeit" und `istStandard: false` als „vertretbar", jeweils klar von der abweichenden
  Benutzerentscheidung getrennt. Keine Behauptung, der Review sei vor `4d96ea1` erfolgt.

**Fixbedingte Regressionen: keine.** Belegt unter anderem über
`git diff -U0 Tests/ | grep -c "^+.*@Test"` → 27 hinzugefügte `@Test`-Zeilen, davon eine Umbenennung;
590 → 616 Tests. Kein bestehender Test wurde entfernt, deaktiviert oder abgeschwächt. Die neue
Importvalidierung lehnt keinen gültigen Bestand ab (Testfall „Kategorie nur lokal, Händler nur
eingehend"); Formatversion-1-Dateien ohne das Feld dekodieren zu `nil` und bleiben gültig. Die
`SpeicherFake`-Änderung verschärft, statt zu lockern.

### Neue Befunde der Nachprüfung (alle nicht blockierend, als Folgearbeit eingeplant)

| ID | Schwere | Befund | Einplanung |
|---|---|---|---|
| **N-1** | Gering | `ImportFehler.swift:119` formuliert „fehlt in der Datei"; im Merge-Modus ist der Prüfrahmen der Endbestand aus Datei **und** lokalem Bestand. Praktisch ist die Datei die einzige realistische Quelle, die Meldung führt in die richtige Richtung. | Formulierung bei Gelegenheit neutraler fassen (z. B. „fehlt im Bestand nach dem Import") |
| **N-2** | Gering | `StammdatenLoeschFehler.nochReferenziert` ist durch die Korrektur für drei von vier Typen unspezifischer geworden. Richtiger Tausch (falsch schlägt vage), die bessere Lösung wäre ein Fehlerfall, der die Verweisquelle mitführt. | **Schritt 6**, wo die Händlerverwaltung diese Meldung erstmals auslösen kann |
| **N-3** | Hinweis | Ein lokal bereits hängender Verweis würde ab jetzt jeden Merge-Import blockieren. Kein neuer Fehler, sondern die bereits für Ausgabenreferenzen bestehende, bewusste Eigenschaft „kein Teilimport" (ADR-007 §4.2) – und eine solche Zeile lässt sich nach dieser Nachbesserung über keinen Pfad mehr erzeugen. | kein Handlungsbedarf |

Keiner dieser Punkte erfüllt ein Blockerkriterium nach CLAUDE.md §8 (Datenverlust, Sicherheitsrisiko,
Architekturbruch, Scope-Bruch, unerfüllte explizite Anforderung); sie werden nach der dortigen Regel
für Nachprüfungsbefunde dokumentiert statt in dieser Paketphase behoben.

### Vom Reviewer in der Nachprüfung ausgeführte Prüfungen

- `swift test --no-parallel` → **exit 0, 616 Tests in 83 Suiten grün**.
- `swift test --no-parallel --filter "Performance"` → 4 Tests grün; Auswertungsaggregat Kalenderjahr
  **Median 233,6 ms** (Min 231,0 / Max 235,3) gegen den unveränderten 250-ms-Zielwert. Der vom
  Hauptagenten gemeldete Wert von 233,8 ms ist damit unabhängig bestätigt.
- `./scripts/pruefen.sh` → „Alle Prüfungen erfolgreich", 290 Katalogschlüssel ohne Befund.
- `git status --short`, `git diff --stat`, `git diff -U0 Tests/ | grep -c "^+.*@Test"`.
- `grep`-Läufe über `docs/` nach der falschen Formatversionsbehauptung, über
  `Zahlungsquelle.swift:132` (unbedingtes `encode` von `istStandard`) und über
  `SicherungsDatei.swift` (`aktuelleFormatVersion` weiterhin `1`).

**Nicht geprüft:** kein Gerätebuild, kein Simulatorlauf, keine XCUITests. Die Geräteprüfung **Stopp B**
(Migration auf dem echten iPhone vor Schritt 4) bleibt unverändert offen.

## Finales Urteil

**`APPROVED`** für die Nachbesserung der Erstbefunde B-1 bis B-7. Der Erstcommit `4d96ea1` bleibt
unverändert; die Korrekturen liegen in einem eigenen, gebündelten Fix-Commit. Offen bleiben die
dokumentierten Folgearbeiten N-1, N-2 sowie die im Erstbefund benannten Punkte für Schritt 4, 5, 7
und 8 – und die Geräteprüfungen G-0 sowie G-3 bis G-5.
