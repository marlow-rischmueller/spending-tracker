# P9.1 Schritt 4 – Opus-Review und Nachbesserung

- **Auftrag:** Unabhängige, rein lesende Prüfung von P9.1 Schritt 4 („Standard-Zahlungsquelle:
  Ermittlung, Normalisierung, `standardZahlungsquelleSetzen`, Verwaltungs-UI, Vorbelegung") gegen
  `docs/reviews/p9-1-akzeptanzmatrix.md`, Version 1.2 – maßgeblich E-10 (Abschnitt 3), die
  Invarianten I-1a, I-5 und I-6 (Abschnitt 5), die Fehlerfälle (Abschnitt 6) und die Pflichtprüfungen
  T-06, T-06a, T-20, T-20a, T-20b und T-21.
- **Geprüfter Stand:** der vollständige, zum Prüfzeitpunkt **noch nicht committete** Diff gegenüber
  `1f52326` („P9.1 Schritt 3: Nachbesserung nach Opus-Review") – 21 geänderte und 5 neue Dateien.
- **Unabhängigkeit:** Ein eigens gestarteter Opus-Reviewer **ohne jede Implementierungsbeteiligung**,
  ausdrücklich rein lesend beauftragt und ohne Erlaubnis, Projektdateien anzulegen oder zu ändern.
  Technisch war sein Zugriff nicht eingeschränkt; er hat im Erst- und im Nachprüfungslauf
  nachweislich keine Projektdatei angelegt, geändert oder gelöscht und nichts gestaged (belegbar am
  `git status`). Er hat keine weiteren Subagents gestartet. Dieser Bericht ist vom Hauptagenten
  verfasst und gibt die Reviewer-Befunde wörtlich bzw. zusammengefasst wieder.
- **Verfahren:** Anders als bei Schritt 3 lief der Review **vor** dem Commit. Es gab keinen
  Implementierungscommit, den der Review hätte nachträglich bewerten müssen.

## Erstbefund

**`URTEIL: REVISION_REQUIRED`**

Zusammenfassung des Reviewers: „**Fachlich ist die Umsetzung tragfähig.** Ich habe keine Lücke
gefunden, über die I-5 oder I-6 umgangen werden kann, keine Verletzung von I-1a, keinen
Atomaritätsbruch und keinen Scope-Verstoß. […] Blockierend sind ausschließlich **falsche,
eingecheckte Begründungen im Produktivcode** – genau die Befundklasse, die im Schritt-3-Review
blockierend war."

Ausdrücklich bestätigt wurden die drei vom Auftrag als riskant markierten Zusicherungen:

- `speichern(_:heute:)` kann die Markierung weder setzen noch löschen (außer beim Archivieren, wo sie
  nach I-6 fallen *muss*); Neuanlagen entstehen unmarkiert; Entarchivieren bringt keine zweite
  Markierung zurück.
- `standardZahlungsquelleSetzen`, `archivierenMitStandardwechsel`, beide Importmodi und
  `ErsteinrichtungAbschluss.abschliessen` haben je genau **ein** `sichernMitRollback()`; alle
  Vorbedingungen laufen vor der ersten Kontextmutation, also auch vor jeder
  `lokalerZaehler`-Anhebung.
- Die Zähleranhebung **vor** der Normalisierung ist korrekt umgesetzt.

### Befunde des Erstlaufs

| ID | Schwere | Befund |
|---|---|---|
| **B-1** | blockierend | `Zahlungsquelle.swift`: Der eingecheckte Kommentar behauptete weiterhin, Auswertung des Flags und transaktionales Setzen seien „Aufgabe späterer Arbeitspakete; hier existiert ausschließlich das Feld" – beides ist mit diesem Diff falsch. Ein Leser schließt daraus, `speichern(_:heute:)` reiche das Feld frei durch; das Gegenteil trägt die Invariante. |
| **B-2** | blockierend | `ImportKonfliktAnwendung.swift`: Der Kommentar behauptete, `ImportWirkungsUebersicht` bleibe unverändert und „die Oberfläche wird hier ausdrücklich nicht vorgezogen" – beides wurde im selben Diff getan. |
| **B-3** | blockierend | „Vorschau und Schreibplan verwenden **nachweislich dieselbe Auflösung"** bzw. „Vorschau und Ergebnis können nicht auseinanderlaufen" ist überzogen: Geteilt ist die *Funktion*, nicht das *Ergebnisobjekt*. Ein „beide behalten"-Duplikat entsteht je Aufruf über `.neuAngelegt(heute:)` mit neuer UUID. Folgenlos für alle getesteten Fälle, aber es gibt einen erreichbaren Fall (lokale Konfliktquelle archiviert, eingehende aktiv und markiert, Entscheidung „beide behalten"), in dem `wirksameStandardquelleDanach` ein Objekt benennt, dessen Identität so nie gespeichert wird – und genau dieser Fall war ungetestet. |
| **B-4** | blockierend | `ZahlungsquelleRepository.swift` und `repository-vertraege.md` sagten fett „`istStandard` wird von dieser Methode **nie** verändert" und beschrieben zwei Absätze später den Archivierungsfall, in dem sie es sehr wohl tut. Der Code ist richtig, die Kurzformel darüber nicht. |
| **B-5** | nicht blockierend | Die Vorbedingungen von `archivierenMitStandardwechsel(...)` waren ausschließlich gegen `SpeicherFake` geprüft. Der Fake hat keine Transaktion und keinen Kontext und kann die Zusicherung „vor jeder Kontextmutation, also auch vor der Zählervergabe" strukturell nicht belegen. |
| **B-6** | nicht blockierend | Dass der Abschnitt `import.standardquelle` tatsächlich **vor** „Fortfahren" gerendert wird, prüft kein Test – abgesichert ist nur die Datenebene. |
| **B-7** | nicht blockierend für Schritt 4 | Drei rote XCUITests in `SicherungImportUITests`; blockierend war die **Dokumentationslage**: `docs/testing/README.md` beschrieb sie weiterhin als wirksame Prüfungen. |
| **B-8** | Hinweis | Die Akzeptanzmatrix führt Stopp B als verbindlichen Halt *vor* Schritt 4, ohne die Zurückstellung durch den Benutzer zu vermerken. |
| **B-9** | Hinweis | Der Zwischenzustand „frische Installation verliert ihre wirksame Standardquelle, sobald die zweite Quelle angelegt wird" gilt bis Schritt 5 und wird von einem UI-Test festgeschrieben, der nicht als Regressionsschutz gelesen werden darf. |
| **B-10** | Hinweis | `ImportAnsicht` schluckte mit `try?` jeden Fehler, nicht nur `entscheidungenUnvollstaendig`. |
| **B-11** | Hinweis | `ZahlungsquelleDetailAnsicht.archivierungUmschalten()`: Der Vorlauf-`Task` lief ohne `laeuftSchreibvorgang`-Sperre. |

### Bewertung der beiden im Auftrag markierten Architekturfragen

**Neue lokale Änderungskennung für die entmarkierte Zeile – kein Architekturbruch.** Der Reviewer:
„Das Löschen der Markierung *ist* eine lokale fachliche Änderung: Ohne neue Kennung trüge die Zeile
die fremde Revision der Dateifassung, hätte aber lokal einen anderen Inhalt – ein späterer Merge
würde diese Divergenz nach §4.5 als ‚gleiche Revision, gleiche `geraeteID`, gleicher Inhalt‘
behandeln und still auseinanderlaufen. […] Die Alternative (fremde Kennung behalten) wäre der
eigentliche Bruch."

**Verhältnis zur Invariante 5 von „vollständig wiederherstellen".** „Diese [Ausnahme] ist von der
freigegebenen Akzeptanzmatrix ausdrücklich gedeckt (E-10: ‚Nach **beiden** Importmodi läuft im
**selben** Schreibvorgang eine Normalisierung‘), im Code an der richtigen Stelle vermerkt und ist
keine Fassungsauswahl, sondern die Reparatur einer von der Datei verletzten Invariante. Kein
`REPLAN`-Grund."

## Vorgenommene Nachbesserungen

Alle bestätigten Befunde wurden in **einer** gebündelten Korrekturrunde behoben, vor dem Commit.

| ID | Korrektur |
|---|---|
| B-1 | `Zahlungsquelle.swift`: Absatz ersetzt durch „Das Feld ist kein frei beschreibbares Fachfeld" mit den tatsächlichen Setzpfaden. |
| B-2 | `ImportKonfliktAnwendung.swift`: Absatz ersetzt durch „Sichtbarkeit (seit Schritt 4 hergestellt)" mit Verweis auf `StandardquellenWirkung.verworfenDurchDuplikat` und der Begründung, warum die Darstellung nicht bis Schritt 8 warten durfte. |
| B-3 | Zusicherung in `ImportOrchestrierung`, `ImportWirkungsUebersicht` und `repository-vertraege.md` auf „dieselbe Auflösungs**logik**" bzw. „welche Markierungen verworfen werden und welche Quelle danach wirksam ist" zurückgenommen, mit ausdrücklich benannter Einschränkung. **Zusätzlich** neuer Test `testDuplikatAlsKuenftigeStandardquelleTraegtInDerVorschauEineAndereIdentitaet`, der Namensgleichheit **und** Identitäts-Ungleichheit festhält. |
| B-4 | „ändert `istStandard` nie" → „übernimmt `istStandard` nie **aus der übergebenen Fassung**", mit dem Archivieren als einzigem Änderungsfall und dem Zusatz, dass über diesen Pfad nie eine Markierung *entsteht*. |
| B-5 | Neuer Persistenztest `testUngueltigeArgumenteBeimArchivierenVeraendernNichts`: alle vier Ablehnungsgründe gegen echte SwiftData, Bestand **und** `lokalerZaehler`, über denselben und einen frischen `SwiftDataSpeicher`. |
| B-7 | Neuer Kasten **D-8** in `docs/testing/README.md`: Die drei Tests schlagen fehl, die dort beschriebenen Zusicherungen sind **derzeit nicht abgesichert**; belegte Ursache, Stash-Beleg auf `1f52326`, Reparaturweg. |
| B-8 | Nachtrag am Stopp-B-Eintrag der Akzeptanzmatrix: vom Benutzer zurückgestellt, Schritt 4 ohne Gerätebuild, Stopp B bleibt mit G-0 und G-3 bis G-5 offen. |
| B-9 | Absatz „Ein bewusster Zwischenzustand bis Schritt 5" in `docs/testing/README.md`, ausdrücklich mit „**kein Regressionsschutz**". |
| B-10 | `try?` durch `do/catch` ersetzt; `entscheidungenUnvollstaendig` als erwarteter Fall, jeder andere Fehler mit dokumentierter Begründung und dem Nachweis, dass `importDurchfuehren()` ihn vor jedem Schreibvorgang sichtbar meldet. |
| B-11 | `laeuftSchreibvorgang = true` vor den Vorlauf-`Task` gezogen, in beiden Nicht-Schreib-Zweigen zurückgesetzt. |

**Bewusst nicht behoben, sondern eingeplant:** **B-6**. Die Anforderung selbst ist erfüllt – der
Abschnitt steht unmittelbar über „Fortfahren"; offen ist nur der UI-*Nachweis*. Er gehört in den
Import-Ablauf, dessen UI-Abdeckung durch D-8 rot ist, und liegt außerhalb der für Schritt 4
verbindlich vereinbarten UI-Testgrenze („gezielte UI-Tests nur für Standardwahl, Archivierung und
Erfassungsvorbelegung"). Dokumentiert in `docs/testing/README.md`, Absatz „Nachgeforderte, aber
zurückgestellte Absicherung (Opus-Befund B-6)". Ebenfalls als Folgearbeit vermerkt: ein struktureller
Test, der jeden künftigen `SDZahlungsquelle`-Schreibpfad auf Normalisierung verpflichtet, sowie der
Rückverweis auf die Normalisierungsausnahme in ADR-007/ADR-009.

## Ergebnis der gezielten Nachprüfung

Fortsetzung **derselben** Reviewer-Sitzung; geprüft wurden ausschließlich die nummerierten Befunde
und durch deren Fix verursachte Regressionen – **kein zweiter, unabhängig von vorn beginnender
Review.**

Ergebnis: **B-1 bis B-5 und B-7 bis B-11 behoben**, B-6 als vertretbar zurückgestellt eingestuft
(„Kein Datenverlust-, Sicherheits-, Architektur- oder Scope-Kriterium nach CLAUDE.md §8 ist
berührt").

**Fixbedingte Regressionen: keine.** Beleg des Reviewers: „Nur zwei Produktivcode-Stellen wurden
überhaupt verhaltensrelevant angefasst (B-10, B-11); beide habe ich vollständig gelesen. Alles Übrige
ist Kommentar, Dokumentation oder Test." Der Diffstat-Vergleich beider Runden zeigt
`ZahlungsquelleRepository+SwiftDataSpeicher.swift`, `ImportSchreiber+SwiftDataSpeicher.swift`,
`SpeicherFake.swift` und `Localizable.xcstrings` unverändert. Für B-11 wurden alle vier Ausgänge
einzeln durchgezählt – keiner lässt die Sperre stehen. Für B-10 wurde die im Kommentar behauptete
Rettungslinie eigenständig nachgeprüft: `importDurchfuehren()` baut den Schreibplan **vor** der
Pflicht-Sicherung und vor jedem Schreibvorgang, sein `catch` setzt `fehlermeldung`.

### Vom Reviewer ausgeführte Prüfungen

Erstlauf:

- Vollständige Diffs aller 21 geänderten und der 5 neuen Dateien gelesen.
- `swift build` → Build complete.
- `swift test --filter "StandardZahlungsquelle"` → **33 Tests in 3 Suiten grün**.
- `./scripts/pruefen.sh` (zweimal) → **Exit 0**, 659 Tests in 86 Suiten grün.
- Manuelle Verfolgung **jedes** `SDZahlungsquelle`-Schreibpfads gegen I-1a/I-5/I-6 → keine Lücke.
- Abgleich `standardquellenWirkung` gegen beide Schreibmethoden → deckungsgleich bis auf B-3.
- Python-Diff der `Localizable.xcstrings`-Schlüssel gegen `1f52326` → 14 neue Schlüssel, **0 entfernt,
  0 geändert**, alle deutsch und `state: translated`.
- `SpeicherFake` gegen die SwiftData-Umsetzung → vertragstreu; Iteration über die
  Dictionary-Kopie ist mutationssicher.

Nachprüfung:

- Alle Korrekturfundstellen im Quelltext gelesen, beide neuen Tests vollständig gelesen.
- `swift test --filter "StandardZahlungsquelle"` → **35 Tests in 3 Suiten grün**.
- `./scripts/pruefen.sh` → **Exit 0**, **661 Tests in 86 Suiten grün** – unabhängig bestätigt.

**Nicht vom Reviewer geprüft (auftragsgemäß):** XCUITests, Simulator-Build, K14-Messung,
Geräteprüfung. Diese Nachweise stammen vom Hauptagenten (siehe unten).

### Nachweise des Hauptagenten

- `./scripts/pruefen.sh` → Exit 0, „Alle Prüfungen erfolgreich", **661 Tests in 86 Suiten grün**.
- K14 „Auswertungsaggregat (Kalenderjahr)": Median **236,1 ms** (Min 233,7 / Max 239,7 ms) gegen den
  **unveränderten** 250-ms-Zielwert, bei ruhigem System. Zwei frühere Messungen (256,3 ms und
  247,7 ms) entstanden, während parallel Simulator-UI-Tests liefen, und sind Lastartefakte; der
  Zielwert wurde nicht angepasst.
- Simulator-Build (`xcodebuild build-for-testing`, iPhone 17 Pro) erfolgreich.
- Gezielte XCUITests: `StandardZahlungsquelleUITests` (4 Tests) grün, auch nach der Korrekturrunde;
  `VerwaltungUITests` und `ErfassungDetailUITests` grün.
- **Kein Gerätebuild.** Stopp B sowie G-0 und G-3 bis G-5 bleiben ausdrücklich offen und wurden vom
  Benutzer zurückgestellt. Kein Dokument dieses Pakets behauptet einen bestandenen Gerätecheck.

### Vorbestehender Defekt D-8 (nicht durch Schritt 4 verursacht)

Drei Tests in `SicherungImportUITests` brechen an `SicherungImportUITests.swift:38` ab. Der
Hauptagent hat den Arbeitsbaum gestasht und dieselben Tests auf dem **unveränderten** Basis-Commit
`1f52326` ausgeführt: identischer Fehlschlag an derselben Zeile. Der Reviewer teilt die Einordnung
und hat sie eigenständig belegt: Genau diese drei Tests bauen ihre `XCUIApplication` selbst und
setzen `UI_TESTS_AUTOFOKUS_DEAKTIVIERT` nicht, während der grüne vierte Test derselben Datei
dieselbe Hilfsmethode bis zur identischen Zeile durchläuft. Schritt 4 fasst die Datei nicht an. Der
Defekt ist als D-8 in `docs/testing/README.md` dokumentiert und eingeplant.

## Verbleibendes Risiko

- **Kein Gerätenachweis.** Stopp B, G-0 und G-3 bis G-5 offen; Schritt 4 setzt auf einem nie auf
  Hardware geprüften `SchemaV6` auf.
- **D-8:** Der Import-Ablauf hat derzeit keine durchgängige UI-Absicherung.
- **B-6:** Dass `import.standardquelle` vor „Fortfahren" erscheint, ist nur auf Datenebene belegt.
- **I-5/I-6 bleiben Repository-Zusicherungen ohne Datenbankschutz** (ADR-004 §4, bewusst). Ein
  künftiger Schreibpfad, der `schreibeFachfelder` direkt verwendet und nicht normalisiert, kann sie
  wieder brechen.
- **Der Zwischenzustand ohne markiertes „Bar"** bleibt bis Schritt 5 sichtbares Produktverhalten.

## Finales Urteil

**`APPROVED`** für P9.1 Schritt 4 einschließlich der gebündelten Nachbesserung der Befunde B-1 bis
B-11. Die vier redaktionellen Reste, die der Reviewer „für den Commit mitnehmen" empfahl, wurden vor
dem Commit übernommen. Offen bleiben die dokumentierten Folgearbeiten (B-6, D-8, struktureller
Schreibpfad-Test, ADR-Querverweis) sowie die Geräteprüfungen Stopp B, G-0 und G-3 bis G-5.
