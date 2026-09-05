# P9.1 Schritt 8 – unabhängiger Opus-Review: Sicherung mit Händlerlogos

- Auftraggeber und Ablage: Opus-Hauptagent. Nach CLAUDE.md §8 bleibt der Reviewer rein lesend und
  schreibt keine Projektdateien; das Ablegen dieses Berichts ist Aufgabe des Hauptagenten, der die
  Antworten des Reviewers dafür zusammenfasst bzw. wörtlich übernimmt.
- Basis-Commit vor P9.1 Schritt 7: `cd6340e`
- Schritt-7-Commit (Ausgangslage des Reviews): `378eab7`
- Geprüfter Stand: der **uncommittete** Schritt-8-Diff einschließlich aller neuen Dateien
- Prüfkontext: `docs/reviews/p9-1-akzeptanzmatrix.md` (E-4, E-8, E-9, I-9, I-10, Abschnitte 6/7,
  T-22 bis T-24b, T-29, T-32/T-33, Stopp C), `docs/reviews/p9-1-schritt-7-8-kurzplan.md`,
  ADR-004 §4, ADR-007 (inkl. §4.6a), ADR-008, ADR-009, ADR-011

## 1. Auftrag

Unabhängige Risikoprüfung nach CLAUDE.md §8 und Abschnitt 14 der Akzeptanzmatrix. Schritt 8 ist
zwingend prüfpflichtig, weil er drei der dort genannten Kriterien erfüllt: Backup-/Restore-
Formatwechsel (Version 1 → 2), Bildspeicherung außerhalb der Datenbank mit eigener Lebensdauer und
einer Konsistenzbeziehung, die die Datenbank nicht durchsetzen kann, sowie ein möglicher
Wiederherstellungsverlust.

Prüffokus: Format-1-Kompatibilität und Format-2-Validierung; Zuordnung zwischen Händlerfassung,
Deskriptor und Datei; Datenbank-/Dateisystemgrenze; Teilfehler, Abbruchpunkte und Reparatur;
Merge-Gewinner und Dateiauswahl; `.eingehend/`-/`.vorherig/`-Lebenszyklus; Verwaisten-Bereinigung;
Vollständigkeit und Aussagekraft von T-22 bis T-24b, T-29, T-32/T-33; Datenverlust-, Datenschutz-,
Architektur- und Scope-Risiken; Leitfrage „Welche realistischen Fehler würden die vorhandenen Tests
nicht erkennen?".

**Reviewer-Unabhängigkeit.** Der Reviewer wurde als einziger Subagent dieses Arbeitspakets frisch
gestartet, hat ausschließlich gelesen und keine Datei im Repository angelegt oder geändert. Er hat
an der Gestaltung des geprüften Codes nicht mitgewirkt. Eigene Läufe des Reviewers zur Absicherung:
`swift test --no-parallel --filter HaendlerLogoImportPersistenzTests` (15/15 grün, bestätigt das
übergebene Log) und ein `xcodebuild`-Build des App-Ziels (`BUILD SUCCEEDED`) – letzteres deckt genau
das ab, was der SwiftPM-Lauf nicht erreicht.

## 2. Erstbefund

**Urteil des Erstbefunds: `REVISION_REQUIRED`.**

Einordnung des Reviewers: „Der Entwurf ist tragfähig und an den entscheidenden Stellen richtig
gebaut: Die Datenbanktransaktion bleibt unangetastet, die Phasenreihenfolge gilt strukturell statt
nur durch Anordnung, der Merge-Gewinner wird gelesen statt nachgerechnet, und die
Format-1-Kompatibilität ist echt belegt. Es sind keine Architektur- oder Planungsannahmen zu
revidieren, deshalb kein `REPLAN_REQUIRED`."

### 2.1 Blockierende Befunde

| ID | Befund |
|---|---|
| **B-1** | **„Beide behalten" mit Logo erzeugt eine dauerhaft nicht reparierbare Lücke.** Die Dateizuordnung in Phase 3 lief ausschließlich über die Händler-ID der Sicherungsdatei. Ein Merge-Duplikat aus `KonfliktEntscheidung.beideBehalten` erhält nach ADR-009 §4.3 eine **neue** UUID, übernimmt dabei aber den Logo-Deskriptor der eingehenden Fassung. Für diese neue UUID existiert kein Logo-Eintrag, also wurde nie eine Datei abgelegt. Phase 4 meldete das korrekt als `.dateiFehlt` – aber ein erneuter Import derselben Sicherung reparierte es **nicht**, sondern erzeugte nur ein weiteres Duplikat mit demselben Mangel. Damit war die als verbindlich ausgewiesene Reparaturzusicherung aus E-9 und I-10 verletzt. `ImportKonfliktAnwendung` benennt die Zuständigkeit ausdrücklich für diesen Schritt und die Prüfsumme als vorgesehenen Anker – genau dieser Anker wurde nicht genutzt. |
| **B-2** | **Ein Fehler *nach* dem Datenbank-Commit wurde als gescheiterter Import angezeigt.** `ausfuehren(...)` warf den Fehler aus `endbestandHaendler`, und `ImportAnsicht` las den Händlerbestand danach ein zweites Mal – beides im selben `do`-Block wie der Vor-Commit-Teil. Ergebnis: Datenbestand vollständig und **irreversibel** geschrieben, Oberfläche zeigt aber dieselbe Fehlermeldung wie bei einem Abbruch **vor** dem Commit. Die naheliegende Reaktion – die angeheftete Vorab-Sicherung zurückspielen – hätte genau die soeben übernommenen Daten vernichtet. |

### 2.2 Nicht blockierend, aber in denselben Fix-Commit gehörend

| ID | Befund |
|---|---|
| **B-3** | `zuUebernehmen` wurde aus dem *Plan* statt aus dem *tatsächlich Bereitgestellten* gebildet. Einträge mit fehlgeschlagener Bereitstellung wurden erneut an `uebernehmen(...)` übergeben und dort ein zweites Mal gemeldet – im T-24-Fall **8 Einträge für 2 Händler**. |
| **B-4** | `LogoFehlerBericht` verwendete die Händler-ID als `ForEach`-Schlüssel. Durch B-3 waren die Schlüssel nicht eindeutig; SwiftUI-Verhalten ist dann undefiniert – ausgerechnet in der Anzeige, die I-10 „vollständig und namentlich" zusichert. |
| **B-5** | Ein fehlgeschlagenes `liveVerzeichnisZurueckstellen()` verbuchte **jeden** Gewinner sofort als `.nichtSchreibbar`, bevor die Übernahme überhaupt versucht wurde. Gelang sie danach, war der Bericht falsch und `uebernommen` wurde negativ (per `max(0,…)` auf 0 gerundet). |
| **B-6** | `rueckstellbestandErhalten` stammte aus einem Merker statt aus der tatsächlichen Abfrage. Zwei Zweige lagen dadurch falsch: leeres Live-Verzeichnis (Flag gesetzt, obwohl nichts zurückgestellt wurde) und Wurf mitten im Verschieben (Flag nicht gesetzt, obwohl bereits Dateien gesichert waren). |
| **B-7** | Der Bericht über die Vorab-Sicherung bekam den **Nachbestand** zum Auflösen der Namen. Nach einer vollständigen Wiederherstellung existieren die betroffenen IDs dort meist nicht mehr – die Anzeige fiel auf rohe UUIDs zurück, genau in dem Fall, in dem sie einen lückenhaften Rückweg benennt. |

### 2.3 Weitere Erstbefunde

**Korrektur der ursprünglichen Einordnung.** Diese Befunde wurden zunächst pauschal als Folgearbeit
zurückgestellt. Das war falsch: CLAUDE.md §8 lässt die Zurückstellung nicht blockierender Punkte
ausdrücklich nur für **neue Befunde der Nachprüfung** zu (»Neue Befunde der Nachprüfung werden
dokumentiert und nur dann in derselben Paketphase behoben, wenn …«). B-8 bis B-13 stammen aus dem
**ersten vollständigen Review** und fallen damit unter die Regel darüber: »Nach einem vollständigen
Opus-Review werden alle Befunde zuerst in einem einzigen Fix-Commit gebündelt.« Sie wurden deshalb in
einer zweiten gebündelten Runde (Abschnitt 6) einzeln bearbeitet und entschieden.

| ID | Befund | Einordnung |
|---|---|---|
| **B-8** | Ein `.vorherig/` aus einem gescheiterten Wiederherstellungsimport wird nur von einem vollständig erfolgreichen Wiederherstellungsimport geräumt; ein Merge-Import räumt es nie. Solange es liegt, ist die Verwaisten-Bereinigung dauerhaft ausgesetzt, ohne dass das sichtbar wäre. | **In Runde 2 behoben** (Abschnitt 6) |
| **B-9** | Die angeheftete Vorab-Sicherung enthält nun alle Logos als Base64 (≈ +33 %). Bei 50 Händlern à 256 KB sind das ~17 MB je Import, dauerhaft im App-Container. Der neue Größenhinweis betrifft nur die geteilte Datei. | **In Runde 2 geprüft und mit konkreter Grenze geschlossen** (Abschnitt 6) |
| **B-10** | `liveVerzeichnisZurueckstellen()` löscht im Zweig „`.vorherig/` existiert bereits" auch die Live-Dateien, die wegen eines gleichnamigen älteren Eintrags nicht verschoben wurden. Die Entscheidung „der ältere Rückweg gewinnt" ist begründet, der verworfene Zwischenstand aber undokumentiert und ungetestet. | **In Runde 2 behoben** (Abschnitt 6) |
| **B-11** | Scheitert bei Vollerfolg `zurueckgestelltesEntfernen()`, blieb `.vorherig/` unsichtbar liegen und legte die Bereinigung still. | **In dieser Runde mitbehoben** |
| **B-12** | Doku-Ungenauigkeit in `SicherungsDatei`: `haendlerLogos` sei „stets leer bei einer eingelesenen Formatversion-1-Datei" – tatsächlich liest `decodeIfPresent` das Feld versionsunabhängig. Fachlich harmlos. | **In dieser Runde mitbehoben** |
| **B-13** | Matrix-Zeile 807 („Abbruch nach dem DB-Commit → nächster App-Start führt den P4-Abgleich erneut aus") ist nicht implementiert; es gibt keinen P4-Lauf beim Start. I-10 („in der Verwaltung sichtbar") ist über die E-7-Anzeige „Logo nicht lesbar" erfüllt, der Matrix-Wortlaut nicht. | **In Runde 2 umgesetzt** (Abschnitt 6) |

### 2.4 Vom Reviewer benannte Testlücken

Kein Test mit `beideBehalten` und Logo (B-1); kein Test, in dem etwas **nach** dem Commit scheitert
(B-2); T-24 verglich nur Mengen statt Listen und prüfte `uebernommen` nicht (B-3/B-4); kein Test mit
gescheitertem Zurückstellen bei gelingender Übernahme (B-5); keine Tests für die beiden Randzweige
des Zurückstellens (B-6); kein Test für die Namensauflösung des Vorab-Berichts (B-7); kein Test mit
zwei aufeinanderfolgenden gescheiterten Wiederherstellungsimporten (B-10); kein XCUITest für die
neuen Berichtsansichten.

## 3. Nachbesserung

Alle Befunde wurden in **einer** gebündelten Runde behoben (CLAUDE.md §8: „Nach einem vollständigen
Opus-Review werden alle Befunde zuerst in einem einzigen Fix-Commit gebündelt.").

| ID | Änderung |
|---|---|
| **B-1** | Phase 3 erhält eine **Nachzuordnung über die Prüfsumme**: Nach der regulären Übernahme wird für jede Endbestandszeile mit Deskriptor, die keine Datei über ihre eigene ID bekam und deren Datei nicht bereits gültig ist, ein bereitgestellter Eintrag mit passender Prüfsumme gesucht und über `HaendlerLogoSpeicher.schreiben(...)` unter der **neuen** ID abgelegt. Die Bytes liegen bereits geprüft im Arbeitsspeicher (höchstens 256 KB je Logo, E-5); der Speicher schreibt atomar und bestätigt erneut gegen die Prüfsumme. Fehlschläge gehen in `uebernahmeFehler`. |
| **B-2** | Ab dem erfolgreichen Commit verlässt kein Fehler mehr `ausfuehren(...)`. Ein Fehler aus `endbestandHaendler` führt zu einem frühen Bericht mit dem neuen Feld `abgleichNichtMoeglich`; die bereitgestellten Dateien werden verworfen, ein erneuter Import holt beides nach. `ImportAnsicht` liest den Händlerbestand **nicht mehr** ein zweites Mal, sondern nutzt `bericht.beteiligteHaendler`. Die Ergebnisansicht zeigt den Zustand als eigenen, benannten Abschnitt. |
| **B-3** | `zuUebernehmen` entsteht aus `verfuegbar` – den bereitgestellten Einträgen **abzüglich** der IDs mit Bereitstellungsfehler. Dieselbe Ursache wird dadurch genau einmal gemeldet. |
| **B-4** | `LogoFehlerBericht` verwendet einen eigenen `Identifiable`-Zeilentyp mit dem Schlüssel `"<index>-<uuid>"`. Mehrere Befunde zu demselben Händler sind damit auch künftig sicher darstellbar. |
| **B-5** | Ein gescheitertes Zurückstellen setzt das neue Berichtsfeld `zurueckstellenFehlgeschlagen` statt einen Fehler je Händler. `uebernommen` wird aus dem tatsächlichen Ergebnis von `uebernehmen(...)` abgeleitet; das `max(0,…)` entfällt. |
| **B-6** | `rueckstellbestandErhalten` stammt aus `await logoSpeicher.zurueckgestelltesVorhanden()`. Das Löschen bleibt an „**dieser Lauf** hat zurückgestellt **und** war vollständig erfolgreich" gebunden, damit ein `.vorherig/` aus einem früheren, gescheiterten Import nicht von diesem Lauf entfernt wird. |
| **B-7** | Der Bericht zur Vorab-Sicherung erhält `sicherungVorImport.datei.haendler`, also den Vorbestand. |
| **B-11** | Der ausführliche Bericht erscheint auch dann, wenn nur `rueckstellbestandErhalten` gilt – ein fehlgeschlagenes Aufräumen bleibt dadurch sichtbar. |
| **B-12** | Die Dokumentation von `SicherungsDatei.haendlerLogos` beschreibt jetzt das tatsächliche, versionsunabhängige Leseverhalten. Ergänzend an B-2 angepasst: die `- Throws:`-Dokumentation von `ausfuehren(...)`. |

### 3.1 Neue Tests der Nachbesserung

| Test | Belegt |
|---|---|
| `testBeideBehaltenDuplikatErhaeltDatei` | Echter Konflikt (gleiche Revision, verschiedene `geraeteID`), ausdrücklich mit `.beideBehalten` entschieden: Das Original behält seine Datei, das Duplikat erhält die eingehenden Bytes unter seiner **neuen** UUID, sein Befund ist `.gueltig`, der Bericht ist vollständig und ohne Lücke (B-1) |
| `testFehlerNachCommitIstBerichtszustand` | Ein Fehler beim Lesen des Endbestands nach dem Commit wirft nicht, sondern setzt `abgleichNichtMoeglich`; der Datenbestand ist vollständig, `.eingehend/` geräumt (B-2) |
| `testKeineMehrfachmeldungJeUrsache` | Exakte Listenlängen statt Mengen: je Händler genau eine Bereitstellungsmeldung und genau eine Lücke, **keine** zusätzliche Übernahmemeldung, `uebernommen == 0`, `zurueckstellenFehlgeschlagen` als eigener Zustand (B-3, B-5) |

### 3.2 Tatsächliche Prüfläufe nach der Nachbesserung

- `swift build --build-tests`: fehlerfrei, keine Warnungen.
- `swift test --no-parallel`: **769 Tests in 96 Suiten grün, Exit 0**
  (`p9-1-schritt-8-nachtrag-logs/testlog-nach-fix-769-gruen.log`).
- `xcrun swift-format lint --strict --recursive Sources Tests`: sauber. Ein `[AddLines]`-Befund in
  `HaendlerLogoImportAblauf.swift` wurde per `swift-format format -i` auf genau dieser Datei behoben.
- Simulator-Build des App-Ziels: `BUILD SUCCEEDED`.
- `SicherungImportUITests` + `HaendlerLogoUITests`: **10/10 grün**
  (`p9-1-schritt-8-nachtrag-logs/uitests-import-logo-gruen.log`).

## 4. Nachprüfung

**Gezielte Nachprüfung derselben Befunde, kein zweiter unabhängiger Review.** Nach CLAUDE.md §8 wurde
die **bestehende** Review-Sitzung fortgesetzt und ausschließlich mit zwei Fragen beauftragt: Ist jeder
nummerierte Erstbefund behoben, und hat die Nachbesserung selbst neue Probleme erzeugt? Punkte
außerhalb von B-1 bis B-7 und außerhalb fixbedingter Regressionen waren ausdrücklich nicht Gegenstand;
die Folgearbeitspunkte B-8 bis B-13 wurden nicht erneut bewertet.

Der Reviewer erhielt die Delta-Diffs gegenüber genau dem von ihm geprüften Stand, die Endfassungen der
neuen Dateien, den vollständigen SwiftPM-Lauf und das XCUITest-Log. Er hat zusätzlich selbst
`swift test --no-parallel --filter HaendlerLogoImportPersistenzTests` ausgeführt (**18/18 grün**,
zuvor 15) und den Ablaufcode im Repository erneut gelesen. Er hat nichts geändert und keinen weiteren
Agent gestartet.

### 4.1 Befundstatus

| ID | Status | Beleg |
|---|---|---|
| **B-1** | **behoben** | Die Nachzuordnung ordnet jede Endbestandszeile ohne eigene Datei über die Prüfsumme einem bereitgestellten Eintrag zu und schreibt die Bytes unter der neuen ID. Die drei erfragten Sonderfälle tragen: mehrere Duplikate (je eigener Deskriptor, je eigene Quelle), Duplikat und regulärer Gewinner mit identischen Bytes (der Wörterbucheintrag dient nur als Byte-Quelle, die Bytes sind per Prüfsummengleichheit identisch) und der erneute Import (der Deskriptor des Duplikats bleibt erhalten und zeigt weiterhin auf denselben Eintrag). |
| **B-2** | **behoben** | Alle werfenden Stellen nach dem Commit sind eingefasst: `endbestandHaendler` mit frühem Bericht, `liveVerzeichnisZurueckstellen` und `schreiben` in `do/catch`, `zurueckgestelltesEntfernen` als `try?`. Der einzige verbleibende `throw` liegt **vor** dem Commit. In `importDurchfuehren()` entfällt der zweite Lesevorgang. Der Reviewer sieht „**keinen** verbleibenden Pfad, auf dem ein abgeschlossener Import als gescheitert erscheint". |
| **B-3** | **behoben** | `verfuegbar` zieht die IDs mit Bereitstellungsfehler ab; der neue Test prüft exakte Listenlängen (2/0/2) statt Mengen und schließt damit genau die achtfache Mehrfachmeldung aus, die der alte T-24-Test durchgelassen hatte. |
| **B-4** | **behoben** | Eigener `Identifiable`-Zeilentyp mit `id = "<index>-<uuid>"`; der Index aus `enumerated()` macht den Schlüssel unabhängig von B-3 eindeutig. |
| **B-5** | **behoben** | Der Fehlschlag setzt nur noch `zurueckstellenFehlgeschlagen`; `uebernommen` stammt aus dem tatsächlichen Ergebnis, `max(0,…)` ist entfallen und in keinem Zweig mehr nötig. |
| **B-6** | **behoben** | `rueckstellbestandErhalten` stammt aus der tatsächlichen Abfrage; beide Randfälle (erfolgreicher Frühausstieg ohne angelegtes Verzeichnis, Wurf mitten im Verschieben) melden jetzt richtig. |
| **B-7** | **behoben** | Der Vorab-Bericht erhält den Vorbestand, der Hauptbericht `beteiligteHaendler`. |

### 4.2 Regressionen

**Keine.** Einzeln geprüft: Bei lokalem Gewinner greift die Nachzuordnung nicht, weil die Zeile die
Prüfsumme der lokalen Bytes trägt; unbekannte Händler und doppelte Einträge werden schon in P1
verworfen und liegen deshalb gar nicht in der Quellmenge; eine gültige Live-Datei kann nicht
überschrieben werden (Wächter `befund(...) != .gueltig`); eine falsche Zuordnung ist ausgeschlossen,
weil die Auswahl über den Deskriptor **derselben** Zeile läuft und `schreiben(...)` die Datei
anschließend erneut bestätigt. Die Löschbedingung für `.vorherig/` ist durch `!zurueckstellenFehlgeschlagen`
in `vollstaendig` sogar konservativer geworden. `istVollstaendig` wurde um zwei Bedingungen verschärft –
das wirkt ausschließlich in Richtung „vorsichtiger".

### 4.3 Neue Befunde der Nachprüfung

Nach CLAUDE.md §8 werden neue Befunde der Nachprüfung nur dann in derselben Paketphase behoben, wenn
sie Datenverlust, Sicherheitsrisiko, Architekturbruch, Scope-Bruch oder eine unerfüllte explizite
Anforderung bedeuten. **Keiner der drei Punkte erfüllt ein Blockerkriterium.**

| ID | Befund | Behandlung |
|---|---|---|
| **N-1** | Im Zweig `abgleichNichtMoeglich` wird `beteiligteHaendler` nicht mitgegeben; verbliebene Bereitstellungsfehler werden dann zu rohen UUIDs aufgelöst. Setzt einen P1-Fehler **und** einen Lesefehler nach dem Commit zugleich voraus. | **Folgearbeit.** Naheliegend: in `ImportAnsicht` `datei.haendler` als Rückfall reichen, wenn `beteiligteHaendler` leer ist. |
| **N-2** | Der in dieser Fix-Runde neu geschriebene Kommentar zur Löschbedingung behauptete, ein `.vorherig/` aus einem früheren Import bleibe unangetastet. Tatsächlich verschmilzt `liveVerzeichnisZurueckstellen()` beide Stände, und ein vollständig erfolgreicher Lauf entfernt sie gemeinsam. Reine Dokumentationsfrage, Verhalten unverändert und bereits geprüft. | **In dieser Runde korrigiert.** Kein Blockerkriterium, aber ein selbst verfasster, sachlich falscher Kommentar; ihn stehen zu lassen widerspräche CLAUDE.md §9. Der Kommentar beschreibt jetzt das tatsächliche Verhalten samt Begründung. |
| **N-3** | Theoretisch: Ein doppelter Eintrag für Händler A und ein gültiger Eintrag für Händler B mit identischen Bytes könnten dazu führen, dass A eine (nachweislich korrekte) Datei erhält, obwohl A als `doppelterEintrag` gemeldet wurde. Der Zustand ist besser als die gemeldete Lücke, nur die Meldung passt nicht mehr. | **Folgearbeit.** Vom Reviewer als „extrem konstruiert, kein Risiko" eingeordnet. |

## 5. Urteil der ersten Nachprüfung

**`APPROVED`** für B-1 bis B-7 (Nachprüfung derselben Sitzung, ohne Regression).

> **Dieses Urteil schloss das Paket noch nicht ab.** Es bezog sich ausschließlich auf die
> nachgebesserten Befunde B-1 bis B-7. Die übrigen Erstbefunde B-8 bis B-13 waren zu diesem Zeitpunkt
> zu Unrecht als Folgearbeit zurückgestellt (siehe die Korrektur in Abschnitt 2.3) und wurden erst in
> Runde 2 bearbeitet. Das abschließende Urteil des Pakets steht in Abschnitt 7.

### 5.1 Prüfläufe nach der letzten Änderung

- `scripts/pruefen.sh` auf ruhigem System, ohne parallele Simulator-/UI-Last: **Exit 0**, alle sieben
  Schritte grün, **769 Tests in 96 Suiten**
  (`p9-1-schritt-8-nachtrag-logs/pruefen-vor-abschluss-gruen.log`). K14-Grenzen unverändert.
- Simulator-Build des App-Ziels: `BUILD SUCCEEDED`.
- `SicherungImportUITests` + `HaendlerLogoUITests`: 10/10 grün
  (`p9-1-schritt-8-nachtrag-logs/uitests-import-logo-gruen.log`).

### 5.2 Ausdrücklich offen

- **Stopp C ist NICHT bestanden.** Die Geräteprüfung **G-7** (Sicherung erzeugen, App löschen, neu
  installieren, wiederherstellen, alle Logos zurück – einschließlich eines erzwungenen Teilfehlers
  und seiner Reparatur nach T-24a) wurde nicht ausgeführt. Kein Dokument und kein Test dieses Pakets
  behauptet etwas anderes.
- **G-1** und **G-2** aus Schritt 7 bleiben ebenfalls offen, ebenso Stopp B sowie G-0 und G-3 bis G-5.
- **Weitere P9.1-Schritte sind nicht freigegeben.** Schritt 9 wurde nicht begonnen.
- Verbleibendes Risiko nach `APPROVED`: die iOS-Dateischutzklasse `.complete` ist auf macOS
  wirkungslos und deshalb von keinem der 769 Tests berührt; ein Prozessabbruch mitten in Phase 3 ist
  nur analytisch beurteilt. Beides ist ausschließlich am Gerät belegbar.
- Offene Folgearbeit: B-8, B-9 (in ADR-007 §4.6a als bekannte Grenze dokumentiert), B-10, B-13
  (in `docs/testing/README.md` benannt), N-1 und N-3.

## 6. Zweite gebündelte Runde: die übrigen Erstbefunde

Auftrag: B-8, B-9, B-10 und B-13 einzeln bearbeiten und entscheiden. Kein Schritt 9, kein Push, keine
Geräteprüfung. N-1 und N-3 bleiben als **neue Nachprüfungsbefunde** korrekt Folgearbeit.

**Vorab geprüft, ob eine Umplanung nötig wäre:** Keiner der vier Punkte verlangt eine Änderung der
Akzeptanzmatrix, des Schemas, der Merge-Regeln oder einen Architekturumbau. B-13 **setzt** die
Matrix-Zusicherung aus Abschnitt 6 erstmals um, statt sie zu ändern; B-8 und B-10 präzisieren einen
Randfall, den E-9 offen lässt; B-9 ist Dokumentation. Ein gezielter beratender Opus-Rat war deshalb
nicht erforderlich.

### 6.1 B-13 – P4-Abgleich beim App-Start

Der Abgleich aus Phase 4 liegt jetzt als eigener, reiner Baustein `HaendlerLogoAbgleich` vor und wird
von **beiden** Aufrufern verwendet: vom Import (Phase 4) und vom neuen `HaendlerLogoStartpruefung`.
Damit gibt es keine zweite, abweichende Prüflogik – ein Test vergleicht beide Wege ausdrücklich auf
Gleichheit.

`AusgabenApp` führt die Startprüfung **in Phase 2**, also nach der vollständigen Veröffentlichung, in
einem gemeinsamen Hintergrund-Task mit der Verwaisten-Bereinigung aus. Der Start kann dadurch nicht
in einen undefinierten oder teilweise veröffentlichten Zustand geraten: Ein Fehlschlag ist
Best-Effort und blockiert nichts, und ein fehlgeschlagener Initialisierungsversuch startet den Task
gar nicht erst.

Sichtbar wird das Ergebnis in `SicherungenAnsicht` – dort liegt der Import, der die Lücke tatsächlich
repariert. Die betroffenen Händler werden über den bestehenden `LogoFehlerBericht` **namentlich**
aufgeführt, nicht als Anzahl. Ein blockierender Hinweis beim Start wurde bewusst verworfen: Er
unterbräche die Schnellerfassung (Kapitel 4) für einen Zustand, der sichtbar, aber nicht dringend
ist. Unabhängig davon trägt jeder betroffene Händler weiterhin seinen eigenen Hinweis „Logo nicht
lesbar" in der Verwaltung (E-7).

### 6.2 B-8 – Lebenszyklus des zurückgestellten Bestands

Neue, eindeutige Regel, dokumentiert in `HaendlerLogoStartpruefung` und `HaendlerLogoBereinigung`:

> Ein zurückgestellter Bestand wird genau so lange aufbewahrt, wie mindestens eine Händlerzeile mit
> Logo-Deskriptor keine gültige Datei hat. Sobald der Abgleich sauber ist, wird er nicht mehr
> gebraucht und beim nächsten Start entfernt.

Das ist keine Abschwächung von E-9 („nur bei vollständigem Erfolg entfernen"), sondern dieselbe
Bedingung – nur später und wiederholt ausgewertet statt einmalig am Ende des Imports. Weil die
Startprüfung **vor** der Bereinigung läuft, endet damit der stille Dauerzustand: Entweder der Bestand
wird nicht mehr gebraucht und verschwindet, oder er wird gebraucht **und ist samt seiner Lücken
sichtbar benannt**. Reparaturdaten gehen dabei nicht verloren – entfernt wird erst, wenn jede
Händlerzeile mit Deskriptor eine prüfsummenrichtige Datei hat.

### 6.3 B-10 – Kollision zwischen `.vorherig/` und gleichnamigen Live-Dateien

`liveVerzeichnisZurueckstellen()` ist auf einen einheitlichen, dateiweisen Ablauf umgestellt. Das
bisherige `try? removeItem(at: live)` – ein **stilles Löschen** der nicht verschobenen Dateien –
entfällt vollständig. Festgelegtes Verhalten:

- Ein vorhandener `.vorherig/`-Eintrag ist der ältere und damit der letzte vollständig bekannte Stand
  vor dem ersten, gescheiterten Import. Er **gewinnt** und wird nicht überschrieben.
- Die kollidierende Live-Datei wird **nicht gelöscht**, sondern bleibt liegen. Sie stammt aus dem
  unfertigen Zwischenstand jenes ersten Imports; danach ist entweder (1) der Deskriptor derselbe und
  Phase 3 überschreibt sie unmittelbar, (2) die Händlerzeile ist fort und sie wird als verwaiste
  Datei bereinigt, oder (3) die Händlerzeile existiert weiter ohne Logo-Deskriptor – dann bleibt sie
  dauerhaft liegen (Nachprüfungsbefund **N-5**, Folgearbeit). **Verloren geht in keinem der drei
  Fälle etwas: Gelöscht wird auf diesem Pfad nichts mehr.**
- Ein leeres Live-Verzeichnis erzeugt **kein** leeres `.vorherig/` mehr. Sonst meldete
  `zurueckgestelltesVorhanden()` einen Rückweg, den es nicht gibt, und die Bereinigung setzte grundlos
  aus.

`testKollisionErhaeltBeideStaende` prüft Live-, `.vorherig/`- und Datenbankbestand **vor und nach**
diesem Pfad einzeln.

### 6.4 B-9 – Größenwirkung auf angeheftete Vorab-Sicherungen

Die vorhandene Dokumentation war unvollständig: Sie nannte keine Gesamtgrenze und übersah, dass die
Sicherungsansicht derzeit **keinen** Weg bietet, einen Stand zu lösen oder zu löschen (die Verträge
`loesen(id:)`/`loeschen(id:)` existieren seit P6, sind aber nicht verdrahtet). ADR-007 hat dafür jetzt
einen eigenen Abschnitt **4.6b** mit der aus E-5 abgeleiteten, bezifferten Grenze je Stand
(typisch ~24 MB, Worst Case ~102 MB), der ausdrücklichen Feststellung, dass der Inhalt nicht
reduzierbar ist, ohne den Rückweg aufzugeben, und einem **konkreten Auslöser für eine erneute
Bewertung**: mehr als fünf angeheftete Vor-Import-Stände oder über 500 MB im Sicherungsordner.

Eine Aufbewahrungsregel für angeheftete Stände wäre eine Produktentscheidung an ADR-007 §4.4, wo die
Ausnahme begründet festgelegt ist. Sie wurde deshalb **nicht** eigenmächtig getroffen, sondern als
benannte Folgearbeit mit Auslöser geführt. Der Befund ist damit geprüft und mit einer konkreten,
akzeptanzkonformen Grenze geschlossen.

### 6.5 Tests und Prüfläufe der zweiten Runde

Neue Suite `HaendlerLogoStartpruefungTests` (10 Fälle, echte Datenbank und echtes Dateisystem):
vollständiger Bestand ohne Hinweis; Abbruch nach dem Commit wird namentlich und je Ursache benannt;
Gleichheit von Start- und Phase-4-Logik; archivierter Händler wird mitgeprüft; obsoleter
Rückstellbestand wird entfernt; bestehende Lücke hält ihn; nach der Reparatur gibt der nächste Start
die Bereinigung wieder frei; Kollisionspfad erhält beide Stände; nicht kollidierende Dateien wandern
weiterhin; leeres Live-Verzeichnis erzeugt keinen Rückweg.

**Ein Bestandstest schlug dabei zunächst fehl und deckte eine echte Verhaltensänderung auf:**
`testKeineMehrfachmeldungJeUrsache` erwartete `zurueckstellenFehlgeschlagen == true`. Das Ziel dieses
Tests hat jedoch gar keine eigenen Logodateien – der frühere Fehlschlag entstand nur daraus, dass das
alte Verfahren das gesamte Verzeichnis verschieben wollte und dafür Schreibrechte im übergeordneten
Verzeichnis brauchte. Die Zusicherung beschrieb damit ein Implementierungsartefakt. Sie wurde
präzisiert (nichts zurückzustellen ⇒ kein Fehlschlag), und der Zustand selbst erhielt einen eigenen,
gezielten Test `testZurueckstellenFehlschlagIstEigenerZustand` mit tatsächlich vorhandenem
Live-Bestand.

| Lauf | Ergebnis |
|---|---|
| `HaendlerLogoStartpruefungTests` | 10/10 grün |
| `HaendlerLogoImportPersistenzTests` vollständig | **19/19 grün** |
| `swift test --no-parallel` | **780 Tests in 97 Suiten grün** |
| `xcrun swift-format lint --strict` | sauber |
| Simulator-Build App-Ziel | `BUILD SUCCEEDED` |
| `SicherungImportUITests` (unmittelbar betroffen) | **7/7 grün**, inkl. der beiden neuen Startmeldungs-Tests |
| `scripts/pruefen.sh`, ruhiges System | siehe Abschnitt 7 |

Der UI-Testhook `UI_TESTS_LOGO_LUECKE` legt beim Start einen Händler mit Deskriptor ohne Datei an –
aus einem UI-Test sonst nicht herstellbar, weil das Logo-Verzeichnis im Sandkasten der App unter
einem zufälligen Namen liegt. Er schreibt ausschließlich über den echten Repository-Vertrag, umgeht
keine Prüfung und ersetzt keine Logik; die Startprüfung läuft unverändert.

## 7. Nachprüfung der zweiten Runde und finales Urteil

**Gezielte Fortsetzung derselben Review-Sitzung**, beauftragt ausschließlich mit B-8, B-9, B-10 und
B-13 sowie dadurch verursachten Regressionen – kein neuer Gesamtreview. B-1 bis B-7 und die
Nachprüfungsbefunde N-1/N-3 waren ausdrücklich nicht Gegenstand.

Der Reviewer hat die Delta-Diffs und die neuen Dateien vollständig gelesen, die geänderten Originale
im Repository geprüft und selbst
`swift test --no-parallel --filter "HaendlerLogoStartpruefungTests|HaendlerLogoImportPersistenzTests|HaendlerLogoBereinigungPersistenzTests"`
ausgeführt: **39/39 grün**. Er hat nichts geändert und keinen weiteren Agent gestartet.

### 7.1 Befundstatus

| ID | Status | Beleg |
|---|---|---|
| **B-13** | **behoben** | Phase 4 ist eine wörtliche Übernahme desselben Codes, `HaendlerLogoStartpruefung` ruft dieselbe Funktion, `testGleicheLogikWiePhase4` sichert die Gleichheit. Die Matrix-Zusicherung ist **namentlich** erfüllt – der UI-Test sucht nach dem Händlernamen, nicht nach einer Zahl. Ein undefinierter oder teilweise veröffentlichter Startzustand ist ausgeschlossen: Der Task liegt in Phase 2 nach der Veröffentlichung, mit demselben Best-Effort-Muster wie die vorhandenen Start-Tasks. |
| **B-8** | **behoben** | Die Regel wirkt **importmodusunabhängig** und schließt damit genau die Lücke, dass ein Zusammenführen ein `.vorherig/` nie räumte. Bleibt der Bestand liegen, greift entweder `erfordertHinweis` wegen einer Lücke oder die zweite Klausel `\|\| rueckstellbestandErhalten` – der stille Dauerzustand endet in beiden Fällen. Zu früh entfernt wird nichts: Voraussetzung ist, dass **jede** Zeile mit Deskriptor eine prüfsummenrichtige Datei hat. |
| **B-10** | **behoben** | Das stille Löschen ist ersatzlos entfallen; Datenverlust ist auf diesem Pfad nicht mehr möglich, weil nichts mehr gelöscht wird. Dass ein leeres Live-Verzeichnis keinen leeren Rückweg mehr erzeugt, behebt nebenbei die Ursache von B-6(a) an der Quelle statt nur in der Meldung. |
| **B-9** | **geschlossen** | Die Grenze ist aus E-5 nachrechenbar hergeleitet (300 × 256 KB × 4/3 ≈ 102 MB), der verschärfende Umstand der nicht verdrahteten `loesen`/`loeschen`-Verträge ist benannt, und der Auslöser ist nachprüfbar. Der Verzicht auf eine eigenmächtige Aufbewahrungsregel ist richtig – die Ausnahme in §4.4 ist begründet festgelegt, ihre Änderung wäre eine Produktentscheidung. Wörtlich: „mir fehlt inhaltlich nichts". |

**Zum angepassten Bestandstest:** „Eine legitime Korrektur, keine Abschwächung." Die tragenden
Zusicherungen (exakt 2 Bereitstellungsfehler, 0 Übernahmefehler, 2 Lücken, `uebernommen == 0`) sind
unverändert; der eigentliche Zustand wird in `testZurueckstellenFehlschlagIstEigenerZustand`
**strenger** geprüft. „Netto ist die Abdeckung nach der Änderung höher als vorher."

### 7.2 Regressionen

**Keine** – analytisch und durch 39 selbst ausgeführte Persistenzfälle geprüft. T-23 verhält sich nach
außen identisch (früher entstand ein leeres `.vorherig/`, das am Ende wieder entfernt wurde); T-24
prüft Dateiinhalte und Verzeichnisexistenz und ist grün; T-24a/T-24b/T-32 sind vom Umbau nicht
berührt; `uebernommen` und `rueckstellbestandErhalten` bleiben korrekt; Phase 4 ist verhaltensgleich.
Die vier UI-Tests auf `sicherung.leer` laufen ohne den Testhook unverändert. Der Testhook
`UI_TESTS_LOGO_LUECKE` ist unbedenklich – er schreibt über den echten Repository-Vertrag, wirkt nur
mit dem isolierten Testspeicher und lässt die Startprüfung unverändert laufen.

### 7.3 Neue Befunde dieser Nachprüfung

Beide erfüllen **kein** Blockerkriterium nach CLAUDE.md §8 und bleiben damit Folgearbeit.

| ID | Befund | Behandlung |
|---|---|---|
| **N-4** | Der Startlauf liest und hasht bei **jedem** App-Start jede Logodatei. Am weichen E-5-Budget (300 Logos) sind das bis zu ~77 MB Lesen plus Hashen je Start, auch wenn nichts fehlt. Blockiert nichts (Hintergrund-Task nach der Veröffentlichung) und verletzt kein beziffertes Budget – K14 betrifft das Auswertungsaggregat, nicht den Start –, ist aber eine wiederkehrende Last, die es vorher nicht gab. | **Folgearbeit.** Naheliegend: vor dem Hashen die Dateigröße gegen `byteGroesse` prüfen und nur bei Übereinstimmung hashen, oder den vollen Lauf an eine Bedingung binden. |
| **N-5** | Die Begründung zum Kollisionspfad nannte nur zwei Fälle und beanspruchte dennoch Vollständigkeit. Es gibt einen dritten: Die Händlerzeile existiert weiter, trägt aber **keinen** Logo-Deskriptor – dann bleibt die Datei dauerhaft liegen, weil Phase 3 sie nicht kennt und die Bereinigung sie nicht als verwaist erkennt. Folgenlos (kein Codepfad liest eine Datei ohne Deskriptor), aber die Aussage war zu stark. | **Kommentar in dieser Runde korrigiert** (Verhalten unverändert, wie vom Reviewer empfohlen). Das **Aufräumen** dieses dritten Falls bleibt Folgearbeit. |

## 8. Finales Urteil des Pakets

**`APPROVED`.**

B-1 bis B-7 sind in Runde 1 behoben und bestätigt, B-8, B-10 und B-13 in Runde 2 behoben, B-9 geprüft
und mit einer konkreten, akzeptanzkonformen Grenze samt Auslöser geschlossen. Es sind keine Befunde
des ersten vollständigen Reviews mehr offen.

**Offene Folgearbeit** (ausschließlich Nachprüfungsbefunde und Vorbestehendes): N-1, N-3, N-4, das
Aufräumen des dritten Kollisionsfalls aus N-5, die Bildvorschau im Import-Konfliktdialog (E-8) sowie
die in ADR-007 §4.6b mit Auslöser geführte Aufbewahrungsfrage angehefteter Stände.

**Ausdrücklich offen und unverändert:**

- **Stopp C ist NICHT bestanden.** Die Geräteprüfung **G-7** wurde nicht ausgeführt.
- **G-1** und **G-2** aus Schritt 7 bleiben offen, ebenso Stopp B sowie G-0 und G-3 bis G-5.
- Die iOS-Dateischutzklasse `.complete` bleibt von allen 780 Tests unberührt, weil sie auf macOS
  wirkungslos ist; ein Prozessabbruch mitten in Phase 3 bleibt analytisch beurteilt – für ihn gibt es
  nun immerhin erstmals den Startlauf als benennenden Nachweis.
- **Schritt 9 ist nicht freigegeben und wurde nicht begonnen.**
