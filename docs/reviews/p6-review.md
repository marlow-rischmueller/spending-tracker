# Opus-Review: P6 – Papierkorb, Backup und JSON-Export/-Import

Pflicht-Review nach `CLAUDE.md` §8 (Persistenz, Import/Restore, Konfliktauflösung – riskantes,
schwer reversibles Paket mit Datenverlustrisiko). Vom Hauptagenten dokumentiert; Opus selbst legt
keine Dateien an und schreibt keinen Produktivcode.

## Auftrag und geprüfter Stand

**Auftrag:** Unabhängige, rein lesende Prüfung der vollständigen P6-Implementierung gegen
`docs/reviews/p6-akzeptanzmatrix.md` (Version 1.0) – Anforderungen (Scope 2.1–2.3, Nicht-Scope 3),
Implementierung (Architektur-Passung, Korrektheit, Komplexität, Seiteneffekte), Tests (Hinlänglichkeit
je Ebene, nicht nur Existenz), Dokumentation.

**Geprüfter Stand (Runde 1):** `git diff 9e54e54..402e9ea` – `9e54e54` („P6-Akzeptanzmatrix:
Papierkorb, Backup und JSON") ist der Stand unmittelbar vor der Implementierung (enthält nur die
Matrix selbst), `402e9ea` („P6: Papierkorb, Backup und JSON-Export/-Import") die vollständige
Erstimplementierung: 63 Dateien, alle sechs Domain-Sicherung-Typen, `SchemaV4`/`SDGrabstein`,
`ImportSchreiber`, neue Oberfläche (`PapierkorbAnsicht`, `SicherungenAnsicht`, `ImportAnsicht`), 377
Domain-/Persistenztests, zwei neue UI-Testklassen.

## Runde 1 — Erstprüfung

**Ergebnis: `REVISION_REQUIRED`**

Der Reviewer hat `swift build`, `swift test` (377 Tests grün, empirisch nachvollzogen, nicht nur
geglaubt) sowie `xcodebuild … build` (BUILD SUCCEEDED) selbst ausgeführt und zusätzlich ein eigenes
Prüfprogramm gegen `AusgabenDomain` gebaut, um B-1 empirisch zu belegen.

> **Anforderungen:** Nahezu vollständig umgesetzt und am Code verifiziert, keine unbeabsichtigten
> Änderungen an P1–P5-Code, Nicht-Scope sauber eingehalten. Zwei Lücken: Die Wirkungsübersicht für
> „vollständig wiederherstellen" zeigte nur einen Bruchteil der laut Matrix geforderten Angaben
> (B-3); `beideBehalten` war nur für `Kategorie` getestet, nicht „je Typ" wie gefordert.
>
> **Implementierung:** Architektur-Passung gut (Repository-Grenze hält, `AusgabenDomain` bleibt
> SwiftData-frei, etabliertes Transaktionsmuster korrekt übernommen). Der über die Matrix
> hinausgehende Zusatz `grabsteineLoeschen` in `ZusammenfuehrungsSchreibplan` wurde explizit
> bewertet und für **notwendig, korrekt und ausreichend begründet** befunden: Ohne ihn wäre
> Invariante 8 in einer Richtung strukturell unerfüllbar und hätte zu doppelten `Dictionary`-Schlüsseln
> und damit Abstürzen geführt.
>
> **Konkrete Befunde – blockierend:**
> - **B-1:** Eine Sicherungsdatei mit doppelt vergebener ID (z. B. zwei Unterkategorien mit
>   identischer `id`) bringt `ReferentielleValidierung`/`Zusammenfuehrung`/`ImportOrchestrierung`
>   über `Dictionary(uniqueKeysWithValues:)` zum Absturz (`fatalError`, empirisch reproduziert),
>   statt sie wie jeden anderen strukturellen Fehler mit einer deutschen Meldung abzulehnen. Zweite,
>   schwerere Ausprägung: `vollstaendigWiederherstellen` kann bei einer solchen Datei den lokalen
>   Bestand dauerhaft mit doppelten IDs kontaminieren, wonach **jeder künftige** Zusammenführen-Import
>   ebenfalls abstürzt.
> - **B-2:** Der Ebene-3-Pflicht-Test „Fortfahren bei unentschiedenem Konflikt gesperrt" fehlte. Die
>   Begründung dafür in Code (`SicherungImportUITests.swift`) und beiden Dokumenten
>   (`projektstruktur.md`, `docs/testing/README.md`) – ein echter UUID-Gleichstand-Konflikt sei über
>   einen Black-Box-UI-Test nicht erreichbar – wurde vom Reviewer als **sachlich falsch** widerlegt:
>   `zusammenfuehrenSchreiben` übernimmt die Änderungskennung einer „neu"/„aktualisiert"
>   klassifizierten Fassung unverändert aus der Datei (ADR-009 §4.4), wodurch ein erster Import
>   bereits eine exakt bekannte lokale Kennung hinterlässt und ein zweiter Import mit abweichender
>   `geraeteID` deterministisch einen echten Konflikt erzeugt.
> - **B-3:** Die Wirkungsübersicht vor „vollständig wiederherstellen" zeigte nur
>   `anzahlInDateiJeTyp.ausgaben` und `erstelltAmDerDatei`, nicht die laut Matrix geforderte Anzahl
>   aktueller Datensätze je Typ (= was verloren geht) und die Formatversion – vor dem einzigen
>   irreversiblen, bestandsersetzenden Vorgang des Pakets.
> - **B-4:** „Beide behalten"-Duplikate erhielten die reine Platzhalter-Änderungskennung von
>   `EntitaetsMetadaten.neuAngelegt(heute:)` (revision 0, zufällige `geraeteID`) unverändert
>   geschrieben, statt wie jede andere lokal neu entstehende Entität eine echte, lokal vergebene
>   Kennung zu erhalten (ADR-009 §4.3) – ein Verstoß gegen die eigene Dokumentation von
>   `EntitaetsMetadaten.neuAngelegt(heute:)`. Zusätzlich war der riskanteste Zweig
>   (`ImportKonfliktAnwendung.beideBehalten(ausgabe:)`, handgespiegelte `AusgabeDuplikatRohdaten`)
>   von keinem Test berührt, und „je Typ" war nur für `Kategorie` getestet.
> - **B-5:** Der Pflicht-Fehlerfall „zweimaliger Import derselben Datei" war nur trivial (eine
>   Kategorie, leerer Gegenbestand, keine echten wiederholten `ImportOrchestrierung`/
>   `zusammenfuehrenSchreiben`-Aufrufe) abgedeckt; `lokalerZaehler`-Stabilität beim zweiten Import war
>   nirgends geprüft.
> - **B-6:** Der Testname behauptete, ein nicht angehefteter, über 30 Tage alter Stand werde
>   bereinigt, der Testrumpf prüfte aber ausschließlich, dass ein *exakt* 30 Tage alter Stand
>   überlebt – die tatsächliche Verdrängung war durch keinen einzigen Test belegt.
>
> **Nachrangig (N-1 bis N-8, kein Handlungsbedarf für dieses Paket verlangt):** dateiinterne
> Referenzprüfung läuft in beiden Modi statt nur bei „vollständig wiederherstellen" (sicherere
> Richtung); ein bereits mit 10 angehefteten Ständen erzeugter manueller Stand wird sofort wieder
> verdrängt; verwaiste `-wal`/`-shm`-Migrationssicherungsdateien bei fehlender Quelle;
> „beide behalten" gegen einen eingehenden Grabstein verhält sich undokumentiert wie „lokale
> behalten"; kein eigener Bestätigungsdialog vor „vollständig wiederherstellen"; wiederholte
> Fehlversuche erzeugen mehrere angeheftete Vorab-Sicherungen; verwaiste Sicherungsdatei bei
> Manifest-Schreibfehler; `ExportErzeugung` ohne eigenen Test, voller Rundlauf Export→Import
> ungeprüft.
>
> **Verbleibendes Risiko** (unabhängig von den Befunden, bewusst in Kauf zu nehmen): kein externer
> Zielordner-Export (Datenverlust bei Gerätedefekt trifft Bestand *und* alle Sicherungen gleichzeitig,
> bewusst zurückgestellt); Migrationssicherung ohne UI-Restore-Pfad; kein Schema-Fremdschlüsselzwang
> (ADR-004 §4, bewusste Architekturentscheidung).
>
> **Endurteil Runde 1:** `REVISION_REQUIRED`. „Die gewählte Lösung ist architektonisch richtig,
> sauber geschnitten, gut dokumentiert und in den Kernbereichen … belastbar getestet – kein Anlass
> für `REPLAN_REQUIRED`." B-1 bis B-6 als gebündelter Fix-Commit verlangt, N-1 bis N-8 als
> Folgearbeit.

Vollständiger Wortlaut im Session-Transkript des Hauptagenten; obiges ist die vom Hauptagenten
erstellte, inhaltlich vollständige Zusammenfassung aller Befunde (keine Kürzung von Blockierendem).

## Nachbesserung nach Runde 1

Alle sechs blockierenden Befunde in einem einzigen Fix-Commit gebündelt:

- **B-1:** Neue reine Domain-Funktion `EindeutigkeitsValidierung.pruefen(...)`
  (`Sources/AusgabenDomain/Sicherung/EindeutigkeitsValidierung.swift`) prüft alle sechs Listen einer
  `SicherungsDatei` auf doppelt vergebene IDs (`ausgaben`/`ausgabenGrabsteine` gemeinsam, da sie sich
  denselben `AusgabeFassung`-ID-Raum teilen) und wird als erster Schritt in
  `ImportOrchestrierung.init` aufgerufen – vor jeder anderen Verarbeitung, mit neuem
  `ImportFehler.doppelteIDs([UUID])` und deutscher Meldung. Zusätzlich, als zweite Verteidigungslinie:
  Alle vier `Dictionary(uniqueKeysWithValues:)`-Aufrufe in `ReferentielleValidierung`,
  `Zusammenfuehrung` und `ImportOrchestrierung` wurden auf `uniquingKeysWith:` umgestellt (wie im
  Projekt an anderer Stelle bereits dokumentiert: „eine doppelte ID darf hier höchstens zu einer
  beliebig gewählten Zuordnung führen, niemals zu einem Absturz") – schützt auch gegen einen bereits
  aus anderem Grund beschädigten lokalen Bestand. Acht neue Domain-Tests
  (`EindeutigkeitsValidierungTests.swift`), inklusive eines Tests, der `ImportOrchestrierung.init`
  direkt mit einer doppelten ID aufruft und die saubere Ablehnung statt eines Absturzes belegt.
- **B-2:** Neuer UI-Test `SicherungImportUITests.testFortfahrenIstBeiUnentschiedenemKonfliktGesperrt`
  konstruiert den Konflikt exakt nach dem vom Reviewer beschriebenen, deterministischen Verfahren:
  Ein erster Import einer Testdatei mit fest hartkodierter `id`/`revision: 1`/`geraeteID: 1111…`
  hinterlässt lokal exakt diese Kennung; ein zweiter Import derselben `id`/`revision` mit
  abweichender `geraeteID: 9999…` erzeugt einen echten `Vorrang.konflikt`. Der Test belegt: „Fortfahren"
  ist bei offenem Konflikt gesperrt (`isEnabled == false`), ein Abbruch währenddessen hinterlässt
  keinen neuen Sicherungsstand, nach einer Sammelentscheidung wird „Fortfahren" nutzbar und der
  abgeschlossene zweite Import legt eine weitere Sicherung an. Dabei einen zweiten, unabhängigen
  UI-Fund gemacht und behoben: `ImportAnsicht.ergebnisAnsicht` litt am selben, bereits in
  `projektstruktur.md` dokumentierten Fallstrick wie zuvor `AusgabenListeAnsicht` – ein
  `.accessibilityIdentifier(...)` auf dem äußeren `VStack` verschmolz mit dem einzigen enthaltenen
  `Button` zu einem einzigen Element, wodurch „OK" nach dem Import nicht mehr gezielt antippbar war;
  behoben mit `.accessibilityElement(children: .contain)` plus eigenem Button-Identifier. Alle
  falschen Aussagen in `SicherungImportUITests.swift`, `docs/architecture/projektstruktur.md` und
  `docs/testing/README.md` wurden korrigiert und durch die tatsächliche, verifizierte Begründung
  ersetzt.
- **B-3:** `ImportAnsicht.vollstaendigWiederherstellenZeile(...)` zeigt jetzt „aktuell → in Datei" für
  alle sechs Typen (inklusive Ausgaben-Grabsteine) sowie zusätzlich die Formatversion der Datei, nicht
  mehr nur die Ausgaben-Zeile und den Erstellungszeitpunkt.
- **B-4:** Architektonisch sauber gelöst, nicht durch nachträgliches Umschreiben der
  Platzhalter-Metadaten im Domain-Layer (der die reale `Installationszustand` gar nicht kennt):
  `ZusammenfuehrungsSchreibplan` führt fünf neue, getrennte `…Duplikate`-Listen
  (`kategorienDuplikate` usw.) für „beide behalten"-Ergebnisse – echte, neu entstehende lokale
  Entitäten, keine fremden Fassungen. `ImportSchreiber+SwiftDataSpeicher.zusammenfuehrenSchreiben`
  vergibt für jeden Eintrag dieser Listen über `metadatenFuerSchreiben(id:bestehend: nil:heute:)` eine
  echte, lokal vergebene Änderungskennung, exakt wie bei jeder anderen lokalen Neuanlage – die vom
  Domain-Layer gesetzte Platzhalter-Kennung wird dabei vollständig ersetzt. Neue Tests: acht
  `ImportKonfliktAnwendungTests` (alle fünf Typen, inklusive `Ausgabe` mit `notiz == nil`, nur aus
  Leerraum bestehender Notiz, gesetzter Notiz und Papierkorb-Zustand) sowie ein Persistenztest, der
  explizit nachweist, dass die Platzhalter-`geraeteID` durch die echte Installations-`geraeteID`
  ersetzt und eine Revision oberhalb des bisherigen Zählers vergeben wird.
- **B-5:** Neuer Integrationstest `ImportSchreiberPersistenzTests.
  testZweimaligerImportDerselbenDateiKonvergiert`: leerer Bestand → erster Import (alles „neu") →
  realer, aus den tatsächlichen Repositories gelesener Folgebestand → zweiter Import derselben Datei
  → alle sechs Schreibplan-Listen und alle fünf Duplikat-Listen leer, `lokalerZaehler` unverändert,
  Bestand vor/nach dem zweiten Import feldweise identisch (`==`) für alle sechs Entitätstypen.
- **B-6:** Neuer Test `test30TageGrenzeEntferntTatsaechlichAeltereStaende` mit einem 31 Tage alten,
  nicht angehefteten Stand belegt die tatsächliche Verdrängung; der bestehende Grenzfall-Test (exakt
  30 Tage) bleibt unverändert bestehen.

Zusätzlich: `.pickerStyle(.menu)` und eigene Accessibility-Identifier für die
Konflikt-Sammelentscheidungs-Schaltflächen ergänzt (bislang ungenutzt, jetzt Grundlage für B-2s
UI-Test). N-1 bis N-8 bewusst nicht verändert (vom Reviewer als nachrangig eingestuft, keine
Verletzung von Datenintegrität, Sicherheit, Architekturgrenze oder expliziter P6-Anforderung).

Vor dem Fix-Commit: `xcrun swift-format format --in-place` über `Sources`/`Tests`, vollständige
Prüfkette (`bash scripts/pruefen.sh`, 396 Tests in 52 Suiten grün), `xcodebuild … build` (BUILD
SUCCEEDED) sowie die betroffenen UI-Testklassen (`PapierkorbUITests`, `SicherungImportUITests`,
`VerwaltungUITests` als Regressionsstichprobe) erneut vollständig grün, inklusive der neuen
B-2-UI-Testmethode.

## Runde 2 — Nachprüfung

**Auftrag:** Gezielte Nachprüfung ausschließlich der Befunde B-1 bis B-6 sowie etwaiger durch
deren Fix verursachter Regressionen – ausdrücklich kein zweiter, unabhängig von vorn beginnender
Gesamt-Review. N-1 bis N-8 waren nicht Gegenstand dieser Prüfung. Da die ursprüngliche
Review-Sitzung nicht fortsetzbar war, wurde ein neu gestarteter `opus-reviewer` beauftragt und
erhielt als Kontext den vollständigen Runde-1-Bericht (`docs/reviews/p6-review.md`) sowie den
Fix-Commit.

**Geprüfter Stand:** `git diff 402e9ea..f390f84` (Fix-Commit „P6-Nachbesserung Runde 1: B-1 bis
B-6 gebündelt behoben").

**Ergebnis: `APPROVED`**

> Der Reviewer hat den Diff vollständig gelesen, die zentralen geänderten Dateien im Volltext
> geprüft, eine repo-weite Suche nach weiteren Aufrufstellen der geänderten Typen durchgeführt,
> `swift build`/`swift test` (396 Tests grün), die vollständige Prüfkette
> `bash scripts/pruefen.sh` sowie `xcodebuild test` für `SicherungImportUITests` selbst
> ausgeführt (TEST SUCCEEDED, inklusive der neuen B-2-Methode) und zusätzlich ein eigenes,
> nicht ins Repository aufgenommenes Prüfprogramm gegen `AusgabenDomain` gebaut, um B-1 und B-4
> empirisch zu verifizieren statt die Behauptungen im Bericht nur zu glauben.
>
> **B-1 – behoben:** `EindeutigkeitsValidierung.pruefen(...)` läuft in `ImportOrchestrierung.init`
> vor jeder weiteren Verarbeitung; empirisch mit doppelten IDs je Einzeltyp und im gemeinsamen
> `ausgaben`/`ausgabenGrabsteine`-Raum belegt. Die zweite Ausprägung (dauerhafte Kontamination
> über „vollständig wiederherstellen") ist geschlossen, da der einzige Produktivaufrufer
> zwingend hinter der Orchestrierungs-Konstruktion liegt. Alle vier
> `Dictionary(uniqueKeysWithValues:)`-Stellen sind auf `uniquingKeysWith:` umgestellt; kein
> produktiver `uniqueKeysWithValues`-Aufruf verbleibt im Baum. Als benannte, nicht blockierende
> Lücke: Die Zusicherung hängt allein an `ImportOrchestrierung.init` und ist nicht strukturell
> oder testseitig gegen einen künftigen Aufrufer abgesichert, der daran vorbeigeht.
>
> **B-2 – behoben:** Die Konfliktkonstruktion (gleiche `id`/`revision`, abweichende
> `geraeteID`) wurde gegen `vorrang(lokal:eingehend:)` als tatsächlich `.konflikt`-erzeugend
> geprüft; der Test belegt im selben Lauf gesperrtes „Fortfahren", Abbruch ohne neuen Stand und
> freigeschaltetes „Fortfahren" nach Sammelentscheidung. Selbst ausgeführt: TEST SUCCEEDED für die
> gesamte Klasse. Der mitbehobene Accessibility-Collapse in `ergebnisAnsicht` ist dadurch
> ebenfalls empirisch nachgewiesen – ohne ihn wäre der Test bereits an Schritt 1 gescheitert. Alle
> falschen Aussagen in Test und Dokumentation sind korrigiert.
>
> **B-3 – behoben:** Die Wirkungsübersicht zeigt „aktuell → in Datei" für alle sechs Typen plus
> Formatversion; deckt den Matrixwortlaut vollständig ab.
>
> **B-4 – behoben, architektonisch sauber:** Die Trennung in eigene Duplikate-Listen ist die
> richtige Schnittstelle; der Domain-Layer bleibt frei vom `Installationszustand`. Empirisch
> belegt: Duplikate aller fünf Typen landen korrekt in den neuen Listen, bleiben Teil der
> referentiellen Validierung (ein Duplikat mit hängender Referenz wird weiterhin abgelehnt – keine
> Regression an Invariante 11), und die Kennungsvergabe im Schreiber vergibt für jeden Eintrag
> eine echte, aufsteigende, lokal vergebene Revision mit der echten `geraeteID`, ohne
> Zählerrücknahme oder -kollision.
>
> **B-5 – behoben:** Der neue Integrationstest deckt Konvergenz über alle sechs Typen inklusive
> aller fünf Duplikate-Listen, unveränderten `lokalerZaehler` und Feldgleichheit vor/nach dem
> zweiten Import ab – erfüllt den Pflicht-Fehlerfall der Matrix vollständig.
>
> **B-6 – behoben:** Der neue Test belegt die tatsächliche Verdrängung eines 31 Tage alten, nicht
> angehefteten Stands; die Zählregel kann das Ergebnis nicht verursachen, die Assertion misst
> tatsächlich die 30-Tage-Regel. Beide Ränder der Grenze sind jetzt abgedeckt.
>
> **Regressionen: keine gefunden.** Gezielt geprüfte Nachbarbereiche (einziger Implementierer/
> Konsument von `ImportSchreiber`, rückwärtskompatibler `ZusammenfuehrungsSchreibplan`-Initialisierer,
> weiterhin gültige `ReferentielleValidierung`-Suite, unveränderte Ergebnisse bei
> `uniquingKeysWith:` auf konfliktfreien Eingaben, gesamte `SicherungImportUITests`-Klasse inklusive
> der drei vorbestehenden Methoden) zeigten keine Verschlechterung.
>
> **Außerhalb des Auftrags, nicht blockierend:** ein verlorener Markdown-Listenmarker in
> `projektstruktur.md` (Formfehler), ein durch B-3 unbenutzt gewordener String-Key im
> Lokalisierungskatalog, sowie `.pickerStyle(.menu)` als kleine, von keinem B-Befund verlangte,
> aber harmlose UX-Änderung. Keine Feststellung, die Datenintegrität, Sicherheit, eine
> Architekturgrenze oder eine explizite P6-Anforderung verletzt.
>
> **Benannte Testlücken für Folgearbeit** (kein aktueller Fehler, aber Regressionsrisiko): keine
> Absicherung der zweiten `uniquingKeysWith:`-Verteidigungslinie selbst; keine strukturelle Sperre,
> dass „vollständig wiederherstellen" nur nach erfolgreicher Eindeutigkeitsprüfung erreichbar ist;
> von den fünf Duplikate-Schreibschleifen ist nur `kategorienDuplikate` auf Persistenzebene
> getestet; der Inhalt der neuen B-3-Wirkungsübersicht ist von keinem Test berührt; B-6 prüft nur
> den Manifest-Eintrag, nicht das tatsächliche Löschen der Sicherungsdatei.

Vollständiger Wortlaut im Session-Transkript des Hauptagenten; obiges ist die vom Hauptagenten
erstellte Zusammenfassung der wesentlichen Befunde.

## Finales Urteil

`APPROVED`. Alle sechs blockierenden Befunde aus Runde 1 (B-1 bis B-6) sind durch den gebündelten
Fix-Commit `f390f84` nachweislich behoben; die gezielte Nachprüfung fand keine dadurch verursachte
Regression und keine Feststellung außerhalb des Auftrags, die Datenintegrität, Sicherheit, eine
Architekturgrenze oder eine explizite P6-Anforderung verletzt. Paket P6 gilt damit als
abgeschlossen.

Als Folgearbeit dokumentiert, kein Blocker für dieses Paket:
- N-1 bis N-8 aus Runde 1 (siehe „Runde 1 — Erstprüfung").
- Die in Runde 2 benannten Testlücken (zweite Verteidigungslinie gegen doppelte IDs, strukturelle
  Absicherung der Aufrufreihenfolge vor „vollständig wiederherstellen", Persistenztests für die
  vier noch ungetesteten Duplikate-Schreibschleifen, Testabdeckung des Inhalts der neuen
  B-3-Wirkungsübersicht, tatsächliches Löschen der Sicherungsdatei bei B-6).
- Verlorener Markdown-Listenmarker in `docs/architecture/projektstruktur.md` (Zeile ~264).
- Unbenutzter String-Key `import.uebersicht.ausgaben_in_datei` in `Localizable.xcstrings`.
