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
- **D-8:** Der Import-Ablauf hat derzeit keine durchgängige UI-Absicherung. *(Überholt – behoben und
  unabhängig geprüft, `APPROVED`: siehe „Nachtrag" unten. Dieser Eintrag bleibt als Zeitdokument des
  Erstbefunds unverändert.)*
- **B-6:** Dass `import.standardquelle` vor „Fortfahren" erscheint, ist nur auf Datenebene belegt.
  *(Überholt – UI-Test ergänzt und unabhängig geprüft, `APPROVED`: siehe „Nachtrag" unten. Dieser
  Eintrag bleibt als Zeitdokument des Erstbefunds unverändert.)*
- **I-5/I-6 bleiben Repository-Zusicherungen ohne Datenbankschutz** (ADR-004 §4, bewusst). Ein
  künftiger Schreibpfad, der `schreibeFachfelder` direkt verwendet und nicht normalisiert, kann sie
  wieder brechen.
- **Der Zwischenzustand ohne markiertes „Bar"** bleibt bis Schritt 5 sichtbares Produktverhalten.

## Finales Urteil

**`APPROVED`** für P9.1 Schritt 4 einschließlich der gebündelten Nachbesserung der Befunde B-1 bis
B-11. Die vier redaktionellen Reste, die der Reviewer „für den Commit mitnehmen" empfahl, wurden vor
dem Commit übernommen. Offen bleiben die dokumentierten Folgearbeiten (B-6, D-8, struktureller
Schreibpfad-Test, ADR-Querverweis) sowie die Geräteprüfungen Stopp B, G-0 und G-3 bis G-5.

## Nachtrag: Import-UI-Absicherung – D-8 und B-6 behoben (gezielte Nachprüfung: `APPROVED`)

- **Auftrag:** Ausschließlich die beiden von diesem Review als Folgearbeit eingeplanten Punkte D-8 und
  B-6 abschließen – keine neue Gesamtprüfung, kein Schritt 5. Basis: `478c80a` (dieser Commit, oben
  dokumentiert). **Ergebnis der gezielten Nachprüfung (Abschnitt „Gezielte Nachprüfung" unten):
  `APPROVED`.** Die erste Runde der Nachprüfung ergab `REVISION_REQUIRED` mit zehn Befunden; alle
  wurden behoben (neun davon in dieser Runde, einer – eine dritte Kopie von `scrolleBisSichtbar` –
  bewusst als Folgearbeit zurückgestellt, vom Reviewer akzeptiert). Der anschließende Commit ist damit
  freigegeben.
- **D-8 erfolgreich getestet – keine isoliert bewiesene Ursache.**
  `starteAppFrisch(mitAutofokus:mitImportDatei:)` und
  `starteAppNachEinrichtung(mitAutofokus:mitImportDatei:)` (`AusgabenUITests/UITestUnterstuetzung.swift`)
  erhielten einen optionalen `mitImportDatei`-Parameter, der zusätzlich `UI_TESTS_IMPORT_DATEI_PFAD`
  setzt. Die drei betroffenen Tests in `SicherungImportUITests.swift` starten seither über diesen
  gemeinsamen Starthelfer statt eine eigene `XCUIApplication` mit fehlender
  `UI_TESTS_AUTOFOKUS_DEAKTIVIERT`-Umgebung aufzubauen. Importdateien und alle fachlichen
  Zusicherungen blieben unverändert; alle drei Tests sind seither reproduzierbar grün (einzeln und in
  drei vollständigen Klassenläufen, siehe unten). Das ist ein starkes Indiz für die im Erstbefund als
  Korrelation dokumentierte Ursache, **kein laborisolierter Beweis**: Die Umstellung tauschte den
  Starthelfer als Ganzes aus, nicht ausschließlich die eine fehlende Umgebungsvariable – eine strikt
  isolierte Gegenprobe (nur `UI_TESTS_AUTOFOKUS_DEAKTIVIERT` an der bisherigen, selbst gebauten
  `XCUIApplication` ergänzen, sonst nichts ändern) wurde nicht zusätzlich durchgeführt. D-8 gilt damit
  als erfolgreich behoben und getestet, die Ursachenzuschreibung bleibt eine sehr wahrscheinliche,
  nicht eine isoliert bewiesene.
- **B-6: Test ergänzt und unabhängig als beweiskräftig bestätigt.** Neuer Test
  `testStandardquellenAbschnittZeigtVerworfeneMarkierungUndKuenftigeStandardquelleVorBestaetigung` in
  `SicherungImportUITests.swift`: legt über die reguläre Verwaltungs-UI zwei Zahlungsquellen an,
  markiert die erste als Standard, importiert danach im Modus „zusammenführen" eine Datei mit einer
  neuen, ebenfalls markierten, aber nachrangigen Quelle (dieselbe Konstellation wie
  `StandardZahlungsquelleImportPersistenzTests.testMergeNormalisiert`, hier erstmals über die UI
  geprüft) und weist **vor** jeder Bestätigung nach: den Abschnitt `import.standardquelle`, die
  verworfene Quelle „Datei-Standard" und die angekündigte künftige Standardquelle „Lokal-Standard" –
  über Identifier **und** die von `LabeledContent` kombinierte Beschriftung im selben Element (nicht
  über ein appweites Namensvorkommen; ein erster Testentwurf mit bloßem
  `app.element(dasEnthaelt:)`-Namenscheck wurde deshalb verworfen). Ein Abbruch danach hinterlässt
  keinen neuen Sicherungsstand (`sicherung.leer`).

  Bei der Präzisierung zeigte sich eine konkrete Ausprägung eines bereits dokumentierten Fallstricks
  (`docs/testing/README.md`, Abschnitt „Ein Lazy-`Form`-Fallstrick und ein `Section`-Identifier-
  Fallstrick" – dort bereits als Fortsetzung der in P6 dokumentierten Familie „Container-Identifier
  überschreibt Kind-Identifier" geführt): `.accessibilityIdentifier("import.standardquelle")` auf der
  `Section` in `ImportAnsicht.standardquellenAbschnitt` wird von SwiftUI **nicht** auf einen einzelnen
  Container-Knoten abgebildet, sondern auf jede einzelne `StaticText`-Zeile der Section einzeln
  vererbt (Titel-, Verworfen- und Danach-Zeile tragen alle denselben Identifier) – belegt über die
  exportierte Accessibility-Hierarchie eines fehlgeschlagenen Testlaufs. Ein Scoping über
  `app.descendants(matching: .any)["import.standardquelle"].descendants(...)` griff deshalb ins Leere,
  weil der erste Treffer nur die Titelzeile ohne Kindelemente war. Der Test sucht die Zeilen seither
  direkt über `identifier == "import.standardquelle" AND label CONTAINS[c] …`. Neu an diesem Fund ist
  nicht das Vererbungsverhalten selbst (bekannt), sondern dass es hier **nicht** interaktive
  Kind-Identifier überschreibt (folgenlos, da `LabeledContent` keine eigenen trägt), sondern jede
  `StaticText`-Zeile gleichermaßen markiert – die README wurde um diesen Fundort ergänzt.

  **Korrektur der ursprünglichen Zurückstellung.** Der Erstbefund oben ordnete B-6 als „nicht
  blockierend" ein, und der Abschnitt „Vorgenommene Nachbesserungen" schrieb dazu wörtlich: „Die
  Anforderung selbst ist erfüllt – der Abschnitt steht unmittelbar über 'Fortfahren'; offen ist nur
  der UI-*Nachweis*." Diese Einschätzung war zu zuversichtlich: Der UI-Nachweis war kein bloßer
  Dokumentationsfleiß, sondern verlangte, das oben beschriebene Section-Identifier-Verhalten korrekt
  zu berücksichtigen – eine naive Testimplementierung hätte hier falsch scopen und dadurch
  fälschlich grün oder gar nichts prüfen können. **B-6 galt bis zur unabhängigen gezielten
  Nachprüfung weiterhin als offener Erstbefund**, nicht als „nachgeholt" oder „behoben" auf bloße
  Selbstauskunft hin. Die Nachprüfung (Abschnitt „Gezielte Nachprüfung" unten) hat den Test
  eigenständig gegen den Katalog und den Code geprüft, eine verbliebene Falsch-Grün-Lücke benannt
  (seither per `XCTAssertNotEqual` geschlossen, siehe dort) und bestätigt: B-6 ist damit
  abgeschlossen.
- **D-8-Zeile in `SicherungImportUITests`, dritter, unabhängiger Fund beim Präzisieren von B-6.**
  Beim ersten Anlauf des präzisierten B-6-Tests schlug dieser an einer zweiten, mit D-8 nicht
  verwandten Stelle fehl: Die beiden für den Test zusätzlich angelegten Zahlungsquellen schieben
  `verwaltung.sicherung.eintrag` (letzte Zeile der Verwaltungsliste) unter den sichtbaren Bereich –
  der bereits dokumentierte Fallstrick „Lists sind lazy" (`docs/testing/README.md`). Behoben, indem
  `oeffneSicherungen(_:)` denselben in der Codebasis etablierten `scrolleBisSichtbar`-Ausweich
  verwendet wie `AuswertungenUITests`/`RegelnUITests`.
- **Kommentar-Nachbesserung.** Der Kommentar über
  `ZahlungsquelleRepository.standardMarkierungenNormalisieren(heute:)`
  (`ZahlungsquelleRepository+SwiftDataSpeicher.swift`) behauptete „damit Vorschau und Schreibvorgang
  nie auseinanderlaufen können" – dieselbe Art Unmöglichkeitsgarantie, die B-3 im Erstbefund bereits
  für eine andere Stelle blockierend fand. Auf die belegte Aussage begrenzt: dieselbe
  Normalisierungsregel, mit Verweis auf die in `ImportWirkungsUebersicht.swift` dokumentierte
  Duplikat-ID-Einschränkung statt einer eigenen, unbelegten Garantie.
- **Tests:** Die drei zuvor roten Tests laufen jetzt einzeln grün; anschließend lief die vollständige
  Klasse `SicherungImportUITests` (5 Tests, seriell, `-parallel-testing-enabled NO`) zweimal grün.
  **Korrektur (gezielte Nachprüfung, Befund 1):** Der Scroll-Ausweich in `oeffneSicherungen(_:)`
  (siehe oben, Bullet „D-8-Zeile in `SicherungImportUITests`") ist ein gemeinsamer Helfer aller fünf
  Tests der Klasse. Ein dritter vollständiger Klassenlauf auf dem seither aktuellen Baum (5 Tests,
  seriell) bestätigt: alle fünf weiterhin grün, keine Regression durch den Scroll-Ausweich – vollständiges
  Log gesichert unter `docs/reviews/p9-1-schritt-4-nachtrag-logs/xcuitest-lauf-3-vollstaendige-klasse-5-tests-gruen.log`
  (aus demselben Sitzungs-Scratchpad kopiert wie die `pruefen.sh`-Logs unten; auf ausdrückliche
  Anforderung der gezielten Nachprüfung nachgereicht, die diese Aussage zunächst nur als Bericht ohne
  Beleg vorfand). Keine weiteren UI-Klassen wiederholt.
- **`scripts/pruefen.sh` – drei Läufe, vollständige Logs gesichert unter
  `docs/reviews/p9-1-schritt-4-nachtrag-logs/`** (aus dem Sitzungs-Scratchpad
  `60697d29-ed82-4ca8-9b32-d707e2126580` kopiert, da dieser nicht dauerhaft ist):
  - `pruefen-lauf-1-groen-232ms.log` – erster Lauf, unmittelbar nach mehreren aufeinanderfolgenden
    `xcodebuild build-for-testing`/`test-without-building`-Aufrufen (Simulator-Builds und drei
    XCUITest-Klassenläufe für D-8/B-6). K14 „Auswertungsaggregat (Kalenderjahr)": Median **232,8 ms**.
    Exit-Code dieses Laufs wurde **nicht zuverlässig geprüft** – er wurde über `| tee … | tail -80`
    aufgerufen, wodurch `$?` den Exit-Code von `tail`, nicht von `pruefen.sh` widerspiegelt hätte; ein
    methodischer Mangel, nicht nur eine Randnotiz.
  - `pruefen-lauf-2-rot-255ms.log` – zweiter Lauf, direkt danach, diesmal ohne Pipe (`$?` also
    verlässlich): **Exit 1.** K14 schlug fehl: Median **254,6 ms** gegen den unveränderten 250-ms-
    Zielwert (`AuswertungsPerformanceTests.swift:129`). Alle 660 übrigen Tests blieben grün; kein
    anderer Prüfschritt war betroffen.
  - `pruefen-lauf-3-groen-231ms.log` – dritter Lauf, nach Abwarten (siehe Lastdiagnose unten): **Exit
    0.** K14-Median **231,4 ms**, 661 Tests in 86 Suiten grün, alle übrigen Prüfschritte grün.

  **Anlass der Wiederholung.** Lauf 1 prüfte nichts Verlässliches (Exit-Code-Lücke oben), Lauf 2 war
  der erste tatsächlich geprüfte Exit-Code und schlug fehl – beide Läufe fielen in dieselbe
  Zeitspanne unmittelbar nach den XCUITest-Klassenläufen für D-8/B-6. Lauf 3 wurde erst nach einer
  Wartephase gestartet, um zu prüfen, ob der Fehlschlag mit der Systemlast zusammenhängt.

  **Tatsächlich vorhandene Lastdiagnose (Messwerte, keine Vermutung).** `sysctl -n hw.ncpu
  hw.physicalcpu` → 10/10 Kerne. `xcrun simctl list devices | grep Booted` → leer (kein Simulator zum
  Zeitpunkt von Lauf 3 gestartet). `uptime`-Ablesungen (1-/5-/15-Minuten-Mittel) zwischen Lauf 2 und
  Lauf 3, in dieser Reihenfolge: `5,89 46,26 58,32` → `5,11 40,31 55,50` → `4,49 38,45 54,57` →
  `3,56 36,58 53,62` → `3,29 34,90 52,73` → `3,16 33,84 52,14` → `2,75 32,24 51,25` (Lauf 3 startete
  bei diesem letzten Wert). Der stetige Rückgang über rund zwei Minuten passt zu nachlaufender Last aus
  den vorangegangenen Simulator-/Build-Vorgängen.

  **Fehlende Belege (ausdrücklich benannt, keine nachträgliche Ursachenbehauptung als Tatsache).**
  - Keine kontrollierte Reproduktion: Der Fehlschlag wurde nicht gezielt durch erneute parallele
    Simulator-Last erneut ausgelöst, um die Kausalität experimentell zu bestätigen – nur die zeitliche
    Korrelation mit hoher `uptime`-Last ist belegt.
  - Keine CPU-Takt-/Thermal-Telemetrie erhoben (z. B. `powermetrics`, `pmset -g therm`);
    `uptime`-Lastmittelwerte sind ein grober Indikator, kein gemessener Kausalnachweis.
  - Die Schwelle „1-Minuten-Mittel ≤ 2" für „ruhig genug" war eine pragmatische, nicht kalibrierte
    Wahl; Lauf 3 startete tatsächlich bei 2,75 (durch Ganzzahl-Abschneiden in der Warteschleife als
    „≤ 2" gewertet).
  - Die Akzeptanzmatrix (Risiko R-1) dokumentiert die K14-Marge bereits als „knapp" (236–243 ms) auch
    unter regulären Bedingungen; dass Lauf 2 gewöhnliches Messrauschen statt Lastartefakt war, ist
    damit nicht ausgeschlossen. Die Lastdiagnose ist eine mit dem bereits im Erstbefund dokumentierten
    Muster („zwei frühere Messungen … während parallel Simulator-UI-Tests liefen, sind Lastartefakte")
    konsistente, plausible Erklärung – kein Beweis.
  - K14-Grenzwert unverändert bei 250 ms belassen (Auftrag).
- **Nicht Teil dieses Nachtrags:** Schritt 5 und alles Spätere, Geräteprüfungen (Stopp B, G-0, G-3 bis
  G-5), CloudKit.

## Gezielte Nachprüfung (unabhängiger, neu gestarteter Opus-Reviewer)

Die ursprüngliche Review-Sitzung zu P9.1 Schritt 4 war in dieser Fortsetzung nicht mehr fortsetzbar
(kein laufender Agent auffindbar). Auftragsgemäß deshalb ein frisch gestarteter, rein lesender
Opus-Reviewer mit demselben Auftrag wie eine Fortsetzung: gezielte Nachprüfung ausschließlich der
Punkte D-8, B-6, der Kommentar-Nachbesserung, der Dokumentation und dadurch verursachter
Regressionen – kein neuer Gesamtreview von Schritt 4, keine erneute vollständige Prüfkette, kein
weiterer Agent gestartet. Kontext: dieser Nachtrag, Basis-Commit `478c80a`, vollständiger Diff.

### Runde 1: `REVISION_REQUIRED`

Zehn Befunde, davon drei blockierend:

1. Der Nachtrag behauptete „kein gemeinsamer Testhelfer geändert", obwohl `oeffneSicherungen(_:)` –
   Helfer aller fünf Tests der Klasse – nach den beiden vollständigen Klassenläufen um den
   Scroll-Ausweich ergänzt worden war; kein Regressionslauf auf dem geänderten Helfer belegt.
2. Der D-8-Kasten in `docs/testing/README.md` widersprach sich im Präsens selbst (Überschrift „schlägt
   fehl", Schlussabsatz „ist grün"), zusätzlich unbelegte Kausalbehauptung „Ursache … isoliert" gegen
   die vorsichtigere spätere Formulierung.
3. Der B-6-Absatz in derselben Datei behauptete im Präsens weiterhin „prüft heute kein UI-Test".

Nachrangig: falscher Verweis im Kommentar zu `standardMarkierungenNormalisieren(heute:)` (Befund 4);
die „bislang unbekannter Fallstrick"-Formulierung überzeichnete einen bereits dokumentierten Befund
(Befund 5); ein falscher Richtungsverweis „siehe oben" (Befund 6); eine verbliebene, kleine
Falsch-Grün-Lücke im B-6-Test (Befund 7); veraltete Zeilenangaben (Befund 8); eine dritte Kopie von
`scrolleBisSichtbar` (Befund 9, als Folgearbeit akzeptiert); eine unbelegte Mechanismus-Behauptung im
Testkommentar (Befund 10).

Ausdrücklich bestätigt in Runde 1: Der D-8-Fix ist „sachlich richtig und minimal", der B-6-Test „ist
inhaltlich beweiskräftig", die Kommentar-Nachbesserung „nimmt die Unmöglichkeitsgarantie korrekt
zurück", alle drei `pruefen.sh`-Logs „decken sich exakt mit dem, was der Nachtrag über sie behauptet".

### Nachbesserung

Alle zehn Befunde in einer Runde behoben: Befund 1 durch einen dritten vollständigen Klassenlauf (5
Tests, seriell, Log gesichert) plus Korrektur der falschen Aussage; Befunde 2 und 3 durch Umbau der
betroffenen README-Abschnitte auf „aktueller Stand zuerst, historischer Teil im Präteritum markiert";
Befund 4 durch Korrektur des Verweisziels; Befund 5 durch Verweis auf den bestehenden
Fallstrick-Abschnitt statt Novitätsbehauptung, ergänzt um eine neue, dort dokumentierte bewusste
Ausnahme; Befund 6 durch korrigierte Querverweise; Befund 7 durch eine neue `XCTAssertNotEqual`
zwischen den beiden geprüften Zeilen; Befund 8 durch Ersetzen der Zeilenangaben durch
verschiebungsrobuste Beschreibungen; Befund 9 bewusst als Folgearbeit belassen; Befund 10 durch
Umformulierung auf „beobachtet, nicht als Mechanismus verifiziert".

### Runde 2: `APPROVED`

Alle drei blockierenden und sechs der sieben nachrangigen Befunde als behoben bestätigt (Befund 9
vereinbarungsgemäß offen), keine neuen fachlichen Probleme durch die Korrekturen. Vier rein
redaktionelle Reste wurden benannt und sind in diesem Dokument bereits nachgezogen:

- ein falscher Richtungsverweis „weiter unten" statt „weiter oben" (README, B-6-Absatz) – korrigiert;
- derselbe Richtungsfehler im Nachtrag selbst (Bullet „Tests:") – korrigiert;
- der Klassenlauf-Zählstand „zwei" statt „drei" – korrigiert;
- eine entbehrliche, in sich spannungsreiche Exkulpation im Bullet „Tests:" – gestrichen.

Der Reviewer merkte an, dass der dritte Klassenlauf zunächst nur berichtet, nicht belegt war; das
`APPROVED` stand ausdrücklich auf dieser Aussage. Nachgereicht: das vollständige Log unter
`docs/reviews/p9-1-schritt-4-nachtrag-logs/xcuitest-lauf-3-vollstaendige-klasse-5-tests-gruen.log`
(siehe Bullet „Tests:" oben).

**Verbleibendes, vom Reviewer benanntes Risiko (unverändert gültig):** Die D-8-Ursache bleibt eine
Korrelation ohne isolierte Gegenprobe. Der B-6-Test hängt an SwiftUI-Detailverhalten (Identifier-
Vererbung, `LabeledContent`-Beschriftung) und deutschen UI-Texten – bricht das, wird er rot, nicht
falsch grün. Ungeprüft über die UI bleiben: die Duplikat-Zeile `import.standardquelle.verworfen_duplikat`,
der Fall „danach keine Standardquelle", der Abschnitt im Modus `vollstaendigWiederherstellen`, die
exakte visuelle Reihenfolge relativ zu „Fortfahren" (nur „vorhanden vor jeder Bestätigung" ist
zugesichert) sowie der Zustand bei offenen Konfliktentscheidungen. K14 bleibt knapp und
lastempfindlich. Alles unverändert offen aus Runde 1 des ursprünglichen Reviews (Gerätenachweis,
I-5/I-6 ohne Datenbankschutz, Zwischenzustand ohne markiertes „Bar") bleibt offen.

### Finales Urteil dieses Nachtrags

**`APPROVED`.** D-8 und B-6 sind abgeschlossen. Der anschließende Commit ist freigegeben.
