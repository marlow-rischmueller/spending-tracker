# Repository-Verträge

Stand: P3 (abgeschlossen). Diese Seite beschreibt die Repository-Protokolle unter
`Sources/AusgabenDomain/Repositories/` – ihren Zuschnitt, die Vergabe von Änderungskennungen und die
eine bewusst zurückgestellte Entscheidung. Die konkrete SwiftData-Umsetzung dieser Protokolle
(`AusgabenPersistenz`, Schemaversionen, Migration, Transaktionsstrategie) ist ab P3 in
[`persistenz-schema.md`](persistenz-schema.md) dokumentiert. Sie ergänzt [`systemuebersicht.md`](systemuebersicht.md)
und setzt ADR-003, ADR-004, ADR-009 und ADR-010 in konkrete Schnittstellen um.

## Warum ein eigenes Vorpaket vor P3

P1b hat Repository-Protokolle absichtlich ausgelassen (siehe `projektstruktur.md`, „Nächste
Schritte"): Ihr Zuschnitt sollte anhand der tatsächlichen Schreib- und Abfragefälle aus P4–P9
entstehen, nicht vorab geraten werden. Dieses Paket schließt die Lücke, bevor P3
(`AusgabenPersistenz`, SwiftData) diese Protokolle implementiert.

## Die fünf Repository-Protokolle

`KategorieRepository`, `UnterkategorieRepository`, `HaendlerRepository`, `ZahlungsquelleRepository`,
`AusgabeRepository` – je eines pro P1b-Entität. Jedes bietet mindestens `finden(id:)` und
`speichern(_:heute:)`; die drei Stammdaten-Protokolle zusätzlich `alle(einschliesslichArchivierter:)`
und ein `loeschen(...)` mit entitätsspezifischem Argumentnamen (siehe unten).

**Bewusst kein gemeinsames generisches Basisprotokoll.** Ein erster Entwurf sah ein
`EntitaetsRepository<Entitaet>`-Basisprotokoll mit `associatedtype Entitaet` vor, von dem alle fünf
Protokolle erben. Das scheiterte am Compiler: Ein `associatedtype` aus einem gemeinsamen
Basisprotokoll lässt sich pro konformem Typ nur **einmal** festlegen. Da eine einzelne
Implementierung – die künftige SwiftData-Umsetzung in `AusgabenPersistenz` ebenso wie der
`SpeicherFake` dieses Pakets – alle fünf Repository-Protokolle typischerweise gleichzeitig auf
demselben Typ implementiert (gemeinsamer `ModelContext` bzw. Speicher), hätte das Basisprotokoll
genau diesen naheliegendsten Fall verhindert. Die fünf Protokolle sind deshalb flach und tragen die
gemeinsame Semantik von `speichern(_:heute:)` als wortgleiche Dokumentation statt als geteilten Typ.

**`loeschen` trägt einen entitätsspezifischen Argumentnamen** (`loeschen(kategorieID:)`,
`loeschen(unterkategorieID:)`, `loeschen(haendlerID:)`, `loeschen(zahlungsquelleID:)`) statt
einheitlich `loeschen(id:)`. Grund: `(UUID) async throws -> Void` ist über alle vier Protokolle
identisch – ein einzelner konformer Typ kann nicht vier Methoden mit exakt derselben Signatur
(Name, Parameter, Rückgabetyp) für vier verschiedene Protokollanforderungen bereitstellen. Bei
`finden(id:)` und `alle(einschliesslichArchivierter:)` tritt dieses Problem nicht bei der
Konformitätsprüfung selbst auf (unterschiedliche Rückgabetypen erlauben Überladung), wohl aber an
unqualifizierten Aufrufstellen ohne Typkontext – siehe „Verwendung über den Protokolltyp" unten.

## Vergabe der Änderungskennung (ADR-009 §4.3)

Kernstück ist `Aenderungskennungsvergabe` (`Sources/AusgabenDomain/Repositories/Aenderungskennungsvergabe.swift`):
eine reine, von jeder Persistenz unabhängige Funktion, die die Formel aus ADR-009 §4.3 umsetzt
(`neueRevision = max(lokalerZaehler, revision der Entität) + 1`). `metadatenFuerSchreiben(...)`
komponiert daraus den vollständigen Metadaten-Ersatz für einen Schreibvorgang: `erstelltAm` bleibt bei
einer Aktualisierung erhalten, bei Neuanlage wird es auf `heute` gesetzt; `geaendertAm` ist immer
`heute`.

**Vertrag von `speichern(_:heute:)`:** Die von der aufrufenden Seite übergebenen Werte für
`metadaten.geaendertAm` und `metadaten.aenderungskennung` werden von jeder Repository-Implementierung
verworfen und durch die selbst berechneten ersetzt – das ist wörtlich die Vorgabe aus ADR-009 §6
(„Jede schreibende Operation der Repository-Schicht vergibt die Änderungskennung … Das ist eine
Zusicherung dieser Schicht, nicht der Aufrufer"). Nur `metadaten.id` und – bei Neuanlage –
`metadaten.erstelltAm` gehen vom Aufrufer aus. Diese Ersetzung ist nur möglich, weil jede Entität über
`EntitaetMitMetadaten.mitMetadaten(_:)` eine Kopie mit ausgetauschten Metadaten liefern kann, ohne dass
die Repository-Implementierung jedes Fachfeld kennen muss.

`Installationszustand` (`geraeteID`, `lokalerZaehler`) und `InstallationszustandSpeicher` bilden den
Installationszustand aus ADR-009 §4.2 ab. Bewusst **nicht** `Codable`: Er gehört laut ADR-009 §4.2 und
ADR-007 §4.7 nicht zum Nutzerinhalt, liegt außerhalb des exportierten Bestands und wird von keinem
Import überschrieben – eine `Codable`-Konformität würde das Gegenteil nahelegen.

### Verbindliche Anforderung an P3: Atomarität von Entität und Installationszustand (umgesetzt)

**Das Schreiben der Entität (`speichern(_:heute:)`) und das Fortschreiben von
`Installationszustand.lokalerZaehler` (`InstallationszustandSpeicher.schreiben(_:)`) müssen in
derselben SwiftData-Transaktion stattfinden.** Umgesetzt in `SwiftDataSpeicher`
(`AusgabenPersistenz`, P3): Details zu Transaktionsgrenzen und der Selbstprüfung dieser Zusicherung
in [`persistenz-schema.md`](persistenz-schema.md).

**Warum das keine übliche Zwei-Schreibvorgänge-Toleranz verträgt:** `Aenderungskennungsvergabe`
berechnet Entitäts-Revision und neuen `lokalerZaehler`-Wert gemeinsam aus demselben
Installationszustand (`vergeben(installationszustand:vorherigeRevision:)` mutiert `lokalerZaehler`
als Nebeneffekt der Revisionsvergabe). Liefen beide Schreibvorgänge getrennt und schlüge einer fehl,
entstünden zwei Fehlerarten, die beide ADR-003 verletzen („Speichervorgänge sind atomar: … nie ein
Teilzustand"):

- Die Entität wird mit der neuen Revision gespeichert, aber `lokalerZaehler` wird nicht fortgeschrieben:
  Die nächste lokale Änderung berechnet ihre Revision aus einem zu niedrigen Zähler und kann eine
  bereits vergebene Revision erneut vergeben – ein Bruch der Eindeutigkeit, auf die sich eine spätere
  Synchronisation (ADR-009 §4.5) verlässt.
- `lokalerZaehler` wird fortgeschrieben, aber die Entität wird nicht gespeichert: Die vergebene Revision
  „verpufft" (kein Datensatz trägt sie), was harmlos wäre, wenn nicht die zurückgegebene Entität dem
  Aufrufer bereits als gespeichert gälte, obwohl sie es nicht ist – ein stiller Teilzustand.

## Abfragen für `Ausgabe` (F-17, F-20, UC-09)

`AusgabeRepository.suchen(_:sortierung:limit:)` mit `AusgabenFilter` (Zeitraum, Kategorie,
Unterkategorie, Händler, Zahlungsquelle, Herkunft, Volltext, `nurPapierkorb`) und `AusgabenSortierung`.
Ein einziger Filtertyp für Liste, Kennzahlen und Diagramme ist Voraussetzung für K11/UC-09: „Kennzahlen,
Listen, Diagramme und Vergleichswerte einer Ansicht verwenden immer denselben Filterkontext."

`limit` ist die einzige Zugeständnis an Performance auf Protokollebene (K14: gefilterte Listenabfrage
unter 100 ms bei 25.000 Ausgaben) – es deckt F-17 „jüngste Ausgaben" ab, ohne eine vollständige
Seitenblätterung (Offset/Cursor) zu entwerfen, die keiner der bekannten Anwendungsfälle braucht.

**`limit`-Vertrag.** Ein negatives `limit` ist ein eindeutiger fachlicher Abfragefehler und wird als
solcher abgelehnt, statt implementierungsabhängig durchgereicht zu werden (Absturz, stillschweigend
ignoriert oder leeres Ergebnis wären drei unterschiedliche, aber alle plausible Interpretationen einer
SwiftData-Umsetzung – der Vertrag legt sich stattdessen auf `AusgabenSuchfehler.ungueltigesLimit`
fest). `AusgabenSuche.validiertesLimit(_:)` ist die reine, gemeinsam zu verwendende Prüfung dafür
(`Sources/AusgabenDomain/Repositories/AusgabenSuchfehler.swift`) – dieselbe Begründung wie bei
`Aenderungskennungsvergabe`: eine Prüfung, keine Kopien davon in jeder Implementierung. `limit == 0`
ist dagegen **kein** Fehler, sondern liefert bewusst ein leeres Ergebnis: „liefere die letzten 0
Ausgaben" ist eine sinnvolle, wenn auch triviale Anfrage (z. B. ein deaktiviertes, aber nicht
entferntes Übersichts-Widget), keine, die auf einen Programmierfehler hindeutet wie ein negativer Wert.

**Stabile Sekundärsortierung.** Alle vier `AusgabenSortierung`-Varianten sortieren bei Gleichstand im
primären Schlüssel (gleiches `datum` bzw. gleicher `betrag`) zusätzlich stabil sekundär aufsteigend
nach `metadaten.id.uuidString` – dokumentiert direkt an `AusgabenSortierung`, weil der Vertrag
unabhängig vom jeweiligen Repository für jede Implementierung gilt. Ohne dieses Kriterium wäre die
Reihenfolge gleichrangiger Treffer von der internen Speicherordnung abhängig (z. B. der
Iterationsreihenfolge eines Dictionarys im Test-Doppelgänger oder eines SwiftData-`ModelContext` ohne
explizites zweites Sortierkriterium) und könnte zwischen zwei Aufrufen wechseln, obwohl sich der
Datenbestand nicht geändert hat. In Kombination mit `limit` wäre das besonders sichtbar: Bei mehreren
Ausgaben desselben Tages könnte eine auf wenige Einträge begrenzte Anzeige (F-17 „jüngste Ausgaben")
bei jedem Aufruf andere Ausgaben zeigen.

`AusgabeRepository` enthält **keine** Aggregation (Summen, Kategorie-Verteilung für das
Kreisdiagramm). Das ist Fachlogik der jeweiligen Auswertung (P9) auf den von `suchen(...)`
zurückgelieferten Ausgaben, nicht Aufgabe des Repositorys – eine vorzeitige Festlegung der
P9-Aggregationsform wäre spekulativ gewesen.

**Reine Existenzfrage, getrennt von `suchen(...)` (Opus-Review-Befund N-1/I-1, P9-Nachbesserung
Runde 2).** `AusgabeRepository.gibtEsAktiveAusgabe() async throws -> Bool` liefert `true`, sobald
irgendeine nicht im Papierkorb befindliche Ausgabe existiert – unabhängig von jedem `AusgabenFilter`.
Eng gefasste Ausnahme von Invariante 1 (P9-Akzeptanzmatrix Abschnitt 5): Diese eine Frage ist
absichtlich vom Filterkontext einer Ansicht losgelöst, weil sie den gefilterten- vom echten
Leerzustand unterscheiden muss (F-20) – „gibt es überhaupt eine aktive Ausgabe, unabhängig davon, ob
sie in den aktuellen Filter fällt".

Bewusst **kein** `suchen(AusgabenFilter(), limit: 1)`: Der `limit`-Vertrag von `suchen(...)` begrenzt
erst *nach* vollständigem Fetch und vollständiger Sortierung (Entscheidung 16 sortiert bewusst
vorab extrahierte Schlüssel aller Treffer). Eine über `suchen(...)` gestellte Existenzfrage
materialisierte deshalb vor dieser Nachbesserung den **gesamten** nicht gelöschten Bestand, bevor sie
auf eine Zeile gekürzt wurde – auf dem 25.000-Ausgaben-Referenzbestand gemessen mit einem Median von
~790 ms (`docs/reviews/p9-review.md`, Abschnitt „Runde 2 – gezielte Opus-Nachprüfung", Befund N-1).
`gibtEsAktiveAusgabe()` ist deshalb ein eigener, engerer Vertrag: Jede Implementierung muss höchstens
eine Zeile materialisieren, nicht sortieren und nicht auf `Ausgabe` mappen (`SwiftDataSpeicher` setzt
das über `FetchDescriptor.fetchLimit = 1` ohne `SortDescriptor` um – SwiftData übersetzt das in ein
echtes SQL `LIMIT 1`, nicht ein nachträgliches Swift-`prefix(1)`). Aufrufer stellen diese Frage nur,
wenn ein bereits gefiltertes Ergebnis leer ist (`AusgabenListeAnsicht.laden()`) – bei einem
nichtleeren gefilterten Ergebnis ist bereits bewiesen, dass mindestens eine aktive Ausgabe existiert,
eine zusätzliche Abfrage wäre reiner Mehraufwand.

**Sortierungsfreier Lesepfad für reihenfolgeunabhängige Aggregate (P9.1 Schritt 11, K14-Gegenmaßnahme,
`docs/reviews/p9-1-schritt-11-replan.md` Abschnitt 7.4, unabhängig Opus-geprüft).**
`AusgabeRepository.ausgabenOhneReihenfolge(_ filter: AusgabenFilter) async throws -> [Ausgabe]` liefert
dieselbe vollständige Filtersemantik wie `suchen(...)` – alle acht `AusgabenFilter`-Felder,
einschließlich `nurPapierkorb` – aber **ohne** zugesicherte Ergebnisreihenfolge und **ohne**
Sortierungs- oder Limitparameter. Präzedenzfall: `gibtEsAktiveAusgabe()` oben löste dieselbe
Problemklasse (ein leistungskritischer Sonderfall von `suchen(...)`) bereits durch eine eigene, engere
Methode statt eines optionalen Parameters.

Grund für eine eigene Methode statt eines nullbaren `sortierung`-Parameters an `suchen(...)`: Ein
nullbarer Parameter machte die fachlich sinnlose Kombination „unsortiert + `limit`" darstellbar – eine
auf wenige Zeilen begrenzte, aber nicht sortierte Abfrage liefert beliebige, nicht die tatsächlich
jüngsten/größten Treffer – und nur zur Laufzeit abfangbar. Die eigene Methode ohne `limit`-Parameter
macht diese Kombination stattdessen strukturell nicht formulierbar.

`SwiftDataSpeicher` implementiert `suchen(...)` und `ausgabenOhneReihenfolge(...)` über eine
gemeinsame private Funktion (`gefilterteZeilen(_:)` in
`AusgabeRepository+SwiftDataSpeicher.swift`), die ausschließlich das SQL-Prädikat und alle
nachgelagerten Swift-`.filter`-Anwendungen kapselt. Zwei getrennte Filterimplementierungen wären die
wahrscheinlichste Fehlerquelle einer solchen Änderung gewesen (stilles Auseinanderlaufen, Bruch von
Invariante I-13/UC-09). Sortierschlüssel-Extraktion, Sortierung, Permutation und `limit`-Kürzung
bleiben ausschließlich in `suchen(...)`.

**Ausschließlich für Aufrufer, deren Ergebnis fachlich reihenfolgeunabhängig ist** – in P9.1 einzig
`AuswertungenLadezustand.laden(...)` für `hauptErgebnis`/`vorperiodeErgebnis` (Summation, Zählung,
Dictionary-Akkumulation in `Auswertung.swift`). `groessteErgebnis` (`.betragAbsteigend` + `limit`),
„Jüngste Ausgaben" (`UebersichtAnsicht`), die Ausgabenliste, der Papierkorb, Import/Export und die
Papierkorbbereinigung bleiben unverändert auf `suchen(...)`. Der Rückgabetyp `[Ausgabe]` bleibt
indizierbar – `.first`, `.prefix` oder jede andere positionsabhängige Auswertung des Ergebnisses
interpretiert eine zufällige Reihenfolge fachlich und ist ein Fehler, den diese Methode nicht
verhindert; als Ausgleich liefern die Test-Doppelgänger (`SpeicherFake`, `ZaehlenderAusgabenFake`) für
diese Methode bewusst eine von `.datumAbsteigend` abweichende, aber deterministische Reihenfolge
(aufsteigend nach `id.uuidString`), damit eine versehentliche Reihenfolgeannahme eines künftigen
Verbrauchers sofort einen Test rot macht.

**Volltext-Normalisierung (P9-Akzeptanzmatrix Entscheidung 14, ergänzt als Opus-Review-Befund I-10).**
`AusgabenFilter.volltext` wird von **beiden** `AusgabeRepository`-Implementierungen (`SpeicherFake`,
`SwiftDataSpeicher`) ausschließlich über `AusgabenSuche.normalisierterVolltext(_ volltext: String?) ->
String?` (`Sources/AusgabenDomain/Repositories/AusgabenSuchfehler.swift`) ausgewertet, nicht über eine
lokale `!volltext.isEmpty`-Prüfung je Implementierung: trimmt `.whitespacesAndNewlines`, liefert `nil`
bei `nil`-Eingabe oder rein leerem/whitespace-Ergebnis, sonst den getrimmten String. Ein Suchtext aus
ausschließlich Leerzeichen/Tabs ist dadurch für beide Implementierungen identisch zu „kein Textfilter"
– ohne diese gemeinsame Prüfung könnte eine Implementierung einen solchen Text fälschlich aktiv
anwenden (praktisch nie ein Treffer, aus Nutzersicht ein unerklärter Leerzustand), während die andere
ihn korrekt ignoriert.

## Referentielle Eindeutigkeit und Löschregeln (K-Präzisierungen, ADR-004)

- `StammdatenLoeschFehler.nochReferenziert`: gemeinsamer Fehler für alle vier
  Stammdaten-`loeschen`-Methoden, wenn noch mindestens eine Ausgabe (oder bei `Kategorie` zusätzlich
  eine Unterkategorie bzw. seit P9.1 ein Händler über seine `standardKategorieID`) verweist.
- `UnterkategorieSpeichernFehler.nameBereitsVergeben`: Eindeutigkeit des Namens innerhalb der
  Elternkategorie (Kapitel 5) wird beim Speichern geprüft.
- `HaendlerSpeichernFehler.standardKategorieUnbekannt` (P9.1, E-1): abgelehnt wird eine
  `standardKategorieID`, die auf keine vorhandene Kategorie zeigt. Die Zusicherung gilt für **beide**
  Schreibpfade, auf denen eine Händlerzeile entstehen kann – `HaendlerRepository.speichern(_:heute:)`
  und `AusgabeErfassung.speichern(_:neuerHaendler:heute:)`; nur so ist sie nicht über den zweiten Pfad
  umgehbar. Geprüft jeweils **vor** jeder Kontextmutation und vor jeder Metadatenvergabe, damit ein
  rein fachlicher Fehler den Installationszustand nicht berührt und keine Lücke in der Revisionsfolge
  hinterlässt. Der Import geht an beiden Pfaden vorbei und wird deshalb gesondert über
  `ReferentielleValidierung` abgesichert (siehe `persistenz-schema.md`). Die Standardkategorie bleibt
  eine reine Vorbelegung für künftige Erfassungen: Kein Schreibpfad des Händler-Speicherns fasst eine
  bestehende `SDAusgabe` an (Invariante I-1 der P9.1-Akzeptanzmatrix). Archivieren einer Kategorie
  bleibt erlaubt und macht den Händler lediglich schnellzugriffs-untauglich.

Alle sind Beispiele für „Fachliche Eindeutigkeit wird in der Repository-Schicht durchgesetzt" aus
ADR-004/ADR-003 §6 – das SwiftData-Schema selbst darf ab Schemaversion 1 keine
`@Attribute(.unique)`-Zusicherung tragen (CloudKit-Tauglichkeit).

## Verwendung über den Protokolltyp

Repository-Implementierungen (die künftige `AusgabenPersistenz` ebenso wie der Test-Doppelgänger
dieses Pakets) implementieren typischerweise **alle fünf** Protokolle gleichzeitig auf demselben Typ.
Aufrufer sollten deshalb – wie bei jeder Dependency Injection üblich – eine Abhängigkeit über den
jeweiligen **Protokolltyp** entgegennehmen (`let repository: any KategorieRepository`), nicht über den
konkreten Speichertyp. Über den Protokolltyp sind `finden(id:)` und
`alle(einschliesslichArchivierter:)` immer eindeutig; nur ein direkter Aufruf auf dem konkreten,
mehrfach konformen Typ kann mangels Typkontext mehrdeutig sein (siehe Vertragstests in
`Tests/AusgabenDomainTests/Repositories/`, die genau deshalb typisierte Protokoll-Referenzen einsetzen).

## Bewusst zurückgestellt: geräteübergreifende Transaktionsschnittstelle

ADR-003 verlangt, dass fachlich zusammengehörige Schreibvorgänge (z. B. die Nacherzeugung
wiederkehrender Termine, P7, oder ein Merge-Import, P6) „in genau einem Speichervorgang" laufen. Für
**einzelne** Entitäten ist das bereits erfüllt: Jede `speichern(_:heute:)`/`loeschen(...)`-Methode ist
laut Dokumentation atomar. Eine geräteübergreifende Transaktionsschnittstelle für **mehrere**
Schreibvorgänge über mehrere Repositories hinweg (etwa `inTransaktion { schreibkontext in … }`) wird
in diesem Paket **nicht** entworfen.

**Warum das keine Spekulation ist, die man einfach nachholt:** Die konkrete Form einer solchen
Schnittstelle hängt an Entscheidungen, die P6 und P7 erst treffen – z. B. ob der Import alle Entitäten
in einem einzigen Aufruf mit vorab aufgelösten Konflikten übergibt, oder ob die
Wiederholungs-Erzeugung eine Liste vorbereiteter `Ausgabe`/`RecurringOccurrence`-Paare in einem
Aufruf schreibt. Ein jetzt entworfenes generisches Transaktionsprotokoll müsste eine dieser Formen
vorwegnehmen, ohne die tatsächlichen Anforderungen zu kennen – genau die Art Architekturentscheidung,
die laut Auftrag für dieses Paket nicht spekulativ getroffen werden soll. P6/P7 ergänzen die passende
Schnittstelle, wenn ihr Schreibfall feststeht; die fünf hier entworfenen Protokolle stehen dem nicht im
Weg, weil eine solche Schnittstelle ergänzend hinzukäme, nicht anstelle der bestehenden Methoden.

**Erste konkrete Ergänzung: `ErsteinrichtungAbschluss` (P4-Nachbesserung).** Genau dieser Fall trat mit
P4 tatsächlich ein: Die Ersteinrichtung (F-01) speicherte die neun Standardkategorien ursprünglich über
neun einzelne `KategorieRepository.speichern(...)`-Aufrufe. Jeder für sich war atomar, die Gesamtmenge
aber nicht – ein Fehler zwischen zwei Aufrufen konnte dauerhaft unvollständige Standardkategorien
hinterlassen, während `AusgabenApp` bereits einen einzigen nichtleeren Kategorienbestand als
abgeschlossene Einrichtung wertete. Bei den im Ablauf optional eingetragenen Zahlungsquellen bestand
derselbe Fehler.

Die Nachbesserung ergänzt `ErsteinrichtungAbschluss` (`Sources/AusgabenDomain/Einrichtung/`) – **kein**
generisches Mehr-Repository-Transaktionsprotokoll, sondern eine einzige Methode für genau diesen
Anwendungsfall: `abschliessen(kategorien:zahlungsquellen:heute:) -> Bool` legt eine feste Menge neuer
`Kategorie`- und `Zahlungsquelle`-Werte gemeinsam an, sofern noch keine einzige Kategorie existiert.
`SwiftDataSpeicher` setzt sie um, indem die Idempotenzprüfung **und** alle Zeilen im selben
`ModelContext` vorbereitet werden, bevor genau ein `sichernMitRollback()` sie gemeinsam speichert oder
bei einem Fehlschlag gemeinsam zurückrollt – dieselbe Zusicherung wie bei jeder einzelnen
`speichern(_:heute:)`-Methode, hier nur über mehrere Entitäten hinweg. Das oben zurückgestellte
generische `inTransaktion { … }` bleibt weiterhin zurückgestellt: `P6` (Import/Restore) und `P7`
(wiederkehrende Erzeugung) haben andere, noch offene Anforderungen (variable Entitätsmengen und -typen,
ggf. sehr große Mengen) und bekommen bei Bedarf ihre eigene, dann tatsächlich benötigte Schnittstelle.

**Prüfung und Schreiben in einer Operation, nicht in zwei getrennten (Nachprüfung im Opus-Review,
Befund B-2).** Eine erste Fassung ließ `StammdatenEinrichtung` den Kategorienbestand über ein separates
`KategorieRepository.alle(...)` prüfen und rief `ErsteinrichtungAbschluss.abschliessen(...)` nur bei
leerem Ergebnis auf – zwei für sich genommen aktor-isolierte, aber nicht gemeinsam atomare Schritte.
Zwei zeitgleiche Aufrufe hätten beide einen leeren Bestand sehen und beide schreiben können: doppelte
Standardkategorien, dieselbe Fehlerklasse wie der ursprünglich behobene Bug, nur eine Ebene höher. Die
Idempotenzprüfung liegt deshalb jetzt **innerhalb** von `ErsteinrichtungAbschluss.abschliessen(...)`
selbst; `StammdatenEinrichtung` braucht dafür kein eigenes `KategorieRepository` mehr. Da die
SwiftData-Umsetzung innerhalb ihres Methodenrumpfs nie tatsächlich suspendiert (keine `await`-Aufrufe
vor dem abschließenden `sichernMitRollback()`), kann kein zweiter Aufruf desselben `SwiftDataSpeicher`
zwischen Prüfung und Schreiben dazwischentreten – belegt durch
`testGleichzeitigeAufrufeVerhindernDoppeltenBestand` in `ErsteinrichtungAbschlussPersistenzTests.swift`.

**Zweite konkrete Ergänzung: `AusgabeErfassung` (P5-Nachbesserung, Opus-Review-Befund B-4).** Dieselbe
Fehlerklasse trat mit P5 erneut auf, diesmal bei der Ausgabenerfassung statt bei der Ersteinrichtung:
`ErfassungDetailAnsicht` speicherte einen freitextlich eingetragenen neuen Händler über
`HaendlerRepository.speichern(...)` und danach die Ausgabe über `AusgabeRepository.speichern(...)` –
zwei für sich atomare, aber nicht gemeinsam atomare Schreibvorgänge. Schlug der zweite fehl, blieb der
bereits gespeicherte Händler dauerhaft unreferenziert zurück. Eine erste Nachbesserung machte den
Ablauf lediglich *wiederholungssicher* (die einmal vergebene Händler-ID wurde sofort im UI-Zustand
übernommen, sodass ein erneuter Versuch keinen zweiten Händler anlegte) – der Teilzustand selbst blieb
bei einem endgültigen Abbruch nach dem Fehlschlag jedoch bestehen.

`AusgabeErfassung` (`Sources/AusgabenDomain/Erfassung/`) schließt die Lücke strukturell, nach demselben
Muster wie `ErsteinrichtungAbschluss`: `speichern(_:neuerHaendler:heute:) -> Ausgabe` schreibt eine
Ausgabe und optional einen dabei neu angelegten Händler gemeinsam in einer Transaktion. Möglich, weil
`EntitaetsMetadaten.neuAngelegt(heute:)` die ID einer Entität bereits clientseitig vergibt, bevor
irgendetwas persistiert wird – der Aufrufer kann `Ausgabe.haendlerID` deshalb schon auf die ID des noch
nicht gespeicherten `Haendler`-Werts setzen, ohne einen Zwischenschritt zu benötigen. Zwei
Vertragsfehler verhindern einen inkonsistenten Aufruf: `haendlerIDStimmtNichtUeberein`, wenn beide IDs
auseinanderlaufen, und `haendlerExistiertBereits` (Opus-Review-Befund B-16, gezielte Nachprüfung), wenn
`neuerHaendler` entgegen seinem Vertrag keine Neuanlage ist, sondern die ID eines bereits gespeicherten
Händlers trägt – `SDHaendler.id` trägt aus CloudKit-Gründen bewusst kein `.unique`-Attribut
(`SchemaV3.swift`), ohne diese Prüfung entstünden sonst stillschweigend zwei Zeilen mit identischer ID.
`SwiftDataSpeicher` bereitet Händler- und Ausgabe-Zeile im selben `ModelContext` vor, bevor genau ein
`sichernMitRollback()` sie gemeinsam speichert oder zurückrollt – wie bei `ErsteinrichtungAbschluss`,
hier über zwei statt einer variablen Anzahl Entitäten. K12 bleibt unberührt: Die Operation selbst
entscheidet nicht, ob ein neuer Händler entsteht, das legt weiterhin ausschließlich der Aufrufer über
`neuerHaendler` fest (`nil`, sobald die Person einen bestehenden Vorschlag ausgewählt hat).

Auch hier bleibt das oben zurückgestellte generische `inTransaktion { … }` zurückgestellt: `AusgabeErfassung`
ist wie `ErsteinrichtungAbschluss` eine eng zugeschnittene Ergänzung für genau zwei feste Entitätstypen,
keine Vorwegnahme einer variablen Mehr-Entitäten-Transaktionsschnittstelle für P6/P7.

**Dritte konkrete Ergänzung: `ImportSchreiber` (P6).** Der mit P6 tatsächlich anstehende Fall –
Import/Restore aus einer JSON-Sicherung – bestätigt die oben getroffene Zurückstellung: `ImportSchreiber`
(`Sources/AusgabenDomain/Sicherung/ZusammenfuehrungsSchreibplan.swift`) ist die für diesen konkreten
Anwendungsfall tatsächlich benötigte Schnittstelle – zwei Methoden,
`vollstaendigWiederherstellen(_:heute:)` und `zusammenfuehrenSchreiben(_:heute:)` –, kein generisches
`inTransaktion { … }`. Beide Modi vergleichen laut ADR-007 §4.6 unterschiedliche Dinge (kein Vergleich
vs. vollständiger ADR-009-Merge) und haben deshalb bewusst getrennte Methoden statt einer gemeinsamen,
parametrisierten. Die eigentliche Merge-/Konfliktauflösung (`Zusammenfuehrung`, `ImportOrchestrierung`,
`ReferentielleValidierung`, `ImportKonfliktAnwendung`) läuft vollständig vorher, rein in `AusgabenDomain`,
ohne jeden SwiftData-Bezug – `ImportSchreiber` erhält nur das bereits fertig aufgelöste Ergebnis
(`SicherungsDatei` bzw. `ZusammenfuehrungsSchreibplan`) zum Schreiben. `AusgabeRepository` erhält
zusätzlich `endgueltigLoeschen(ausgabeID:heute:) -> Grabstein` (ADR-009 §4.3: „endgültiges Löschen" ist
eine lokale fachliche Änderung, keine bloße Löschung) sowie das neue `GrabsteinRepository` – beide
ausschließlich für `Ausgabe`, keine Grabsteine für Stammdaten (P6-Akzeptanzmatrix, Entscheidung 1).
Details in [`persistenz-schema.md`](persistenz-schema.md), Abschnitt „P6: Grabsteine, Import-Schreiber,
Migrationssicherung".

**Vierte konkrete Ergänzung: `WiederholungsRegelAnlage`/`WiederholungsRegelAenderung`/
`WiederholungsAusnahmeBearbeitung` (P7).** Der mit P7 anstehende Fall – wiederkehrende Ausgaben,
ADR-005 – bestätigt die Zurückstellung erneut: Alle drei bleiben eng auf ihren jeweiligen
Anwendungsfall zugeschnitten (Serie+Version, Version schließen+anlegen, Ausgabe-Update+Ausnahme-
Markierung), kein generisches `inTransaktion { … }`. Die eigentliche Planungsentscheidung
(`erzeugungAb`-Wahl bei `WiederholungsRegelAnlage`, Zeitplan-Übernahme bei einer reinen
Inhaltsänderung bei `WiederholungsRegelAenderung`) liegt in reinen, persistenzfreien
`AusgabenDomain`-Funktionen (`WiederholungsRegelAnlagePlanung`/`WiederholungsRegelAenderungPlanung`),
die sowohl `SwiftDataSpeicher` als auch der Domain-Test-Doppelgänger aufrufen – dasselbe Prinzip wie
`Aenderungskennungsvergabe`.

**`WiederholungsErzeugung.vollstaendigenLaufDurchfuehren(heute:)` ist die einzige tatsächlich
variable Mehr-Entitäten-Transaktion des Projekts** – sie schreibt nicht eine feste Anzahl Entitäten,
sondern beliebig viele `Ausgabe`-/`WiederholungsVorkommnis`-Paare über beliebig viele Serien hinweg,
alle in einem `sichernMitRollback()` (P7-Akzeptanzmatrix, Entscheidung 7 – ADR-005 §4.5 „in genau
einem Speichervorgang" wörtlich gelesen, nicht als „ein Speichervorgang je Serie"). Bleibt trotzdem
kein Vorgriff auf ein generisches `inTransaktion { … }`: Sie ist weiterhin eine einzige, konkrete
Methode für genau diesen einen Anwendungsfall, keine wiederverwendbare Transaktionsschnittstelle für
andere Aufrufer. Die zugehörige Laufsperre (`WiederholungsErzeugungsLauf`) und ihre Begründung, warum
bloße Aktor-Isolation dafür nicht ausreicht, sind ausführlich in
`Sources/AusgabenDomain/Wiederholung/WiederholungsErzeugungsLauf.swift` dokumentiert. Details in
[`persistenz-schema.md`](persistenz-schema.md), Abschnitt „P7: Wiederkehrende Ausgaben".

## Standard-Zahlungsquelle (P9.1 Schritt 4, E-10)

`ZahlungsquelleRepository` erhält zwei zusätzliche Verträge und eine geschärfte Zusicherung für
`speichern(_:heute:)`. Alle drei setzen die Invarianten **I-5** („höchstens eine *aktive* Quelle trägt
`istStandard`") und **I-6** („eine archivierte Quelle ist nie Standardquelle") in der
Repository-Schicht durch, nicht in der Datenbank – ADR-004 §4 verbietet `@Attribute(.unique)` und
vergleichbare Datenbankzusicherungen aus CloudKit-Gründen.

**Persistierte Markierung und wirksame Standardquelle sind zwei verschiedene Dinge.** Die reine
Domänenfunktion `StandardZahlungsquelle.ermitteln(_:)`
(`Sources/AusgabenDomain/Einrichtung/StandardZahlungsquelle.swift`) leitet die *wirksame* Quelle ab:
genau eine markierte aktive Quelle, sonst die einzige aktive Quelle, sonst keine; mehrere markierte
aktive Quellen werden deterministisch über `sortierung`, dann `metadaten.id.uuidString` aufgelöst.
Eine archivierte Quelle ist nie wirksam. Deshalb bedeutet „keine Markierung" **nicht** „keine
Standardquelle": Ein Bestand mit genau einer aktiven, unmarkierten Quelle hat sehr wohl eine.

- **`standardZahlungsquelleSetzen(id:heute:)`** setzt in einer Transaktion das Flag der Zielzeile und
  löscht es bei allen anderen; `id: nil` löscht alle Markierungen. Unbekannte und archivierte Ziel-IDs
  werden **vor** jeder Kontextmutation abgelehnt. Zeilen, deren Flag sich nicht ändert, bleiben
  unberührt und erhalten keine neue Änderungskennung – ein erneutes Festlegen derselben Quelle ist ein
  echtes No-op. Kein Schreibpfad berührt `SDAusgabe` (I-1a): Die Standardquelle ist ausschließlich
  Vorbelegung für **neue** Erfassungen.
- **`archivierenMitStandardwechsel(id:neuerStandard:heute:)`** archiviert eine Quelle und setzt die
  Nachfolge in **derselben** Transaktion und derselben Schleife. Zwei getrennte Aufrufe könnten
  dazwischen scheitern und den nach I-6 verbotenen Zustand „archivierte Standardquelle" hinterlassen.
  Eine Zeile, die zugleich archiviert wird und ihre Markierung verliert, erhält genau **eine** neue
  Änderungskennung.
- **`speichern(_:heute:)` übernimmt `istStandard` nie aus der übergebenen Fassung.** Eine Neuanlage
  entsteht unmarkiert; bei einer Aktualisierung gewinnt der gespeicherte Wert gegenüber dem
  übergebenen. Der einzige Fall, in dem sich der Wert über diesen Pfad überhaupt ändert, ist das
  Archivieren: Dann fällt die Markierung, weil eine archivierte Standardquelle nach I-6 nicht
  existieren darf. Eine Markierung **entsteht** hier nie. Ohne diese Regel könnte das Speichern einer veralteten Fassung (ein länger
  offenes Formular, die Sortierschleife der Verwaltung) eine inzwischen gesetzte Markierung still
  löschen, und ein Entarchivieren könnte eine zweite aktive Markierung zurückbringen. Die
  Rückgabefassung wird deshalb aus der geschriebenen Zeile gelesen, nicht aus dem Argument gebildet.

**Import und Normalisierung.** Beide Importmodi rufen vor ihrem einen `sichernMitRollback()`
`standardMarkierungenNormalisieren(heute:)` auf. Diese Hilfsfunktion wendet exakt dieselbe reine Regel
(`StandardZahlungsquelle.normalisieren(_:)`) auf die tatsächlich geschriebenen Zeilen an, die die
Wirkungsübersicht zuvor auf den vorhergesagten Endbestand angewendet hat – welche Markierungen
verworfen werden und welche Quelle danach wirksam ist, kann deshalb nicht auseinanderlaufen. Ein
Fehlschlag rollt Import **und** Normalisierung gemeinsam zurück (T-20b). Auch
`ErsteinrichtungAbschluss` normalisiert, weil er der dritte Schreibpfad für Zahlungsquellen-Zeilen ist.

Geteilt ist dabei die Auflösungs**logik**, nicht das Ergebnisobjekt: Vorschau und Schreibplan lösen
den Merge je einmal eigenständig auf, und ein „beide behalten"-Duplikat erhält seine endgültige UUID
erst beim Schreiben. Für die Standardquellen-Regeln ist das folgenlos (Duplikate sind stets
unmarkiert, der Vorrang nach E-10 Regel 4 entscheidet nur unter markierten Quellen). Sichtbar bleibt
ein Fall: Ist ein Duplikat nach dem Merge die einzige aktive Quelle, benennt die Vorschau es über
Ableitungsregel 2 mit korrektem Namen, aber mit anderer Identität als die später geschriebene Zeile.

Eine von der Normalisierung gelöschte Markierung ist eine **lokale** fachliche Änderung an einer
Zeile, die sonst die fremde Kennung ihrer Dateifassung trüge. Sie erhält deshalb nach ADR-009 §4.3
eine neu vergebene lokale Änderungskennung; andernfalls hätte dieselbe Revision hier einen anderen
Inhalt als auf dem Ursprungsgerät und ein späterer Merge würde die Abweichung als „unverändert"
einstufen. Damit die neue Kennung über allen Revisionen der Datei liegt, heben beide Importmodi
`lokalerZaehler` **vor** der Normalisierung an.

`ImportOrchestrierung.standardquellenWirkung(modus:entscheidungen:heute:)` liefert der Oberfläche die
verworfenen Markierungen und die danach wirksame Standardquelle. Sie weist zwei Ursachen getrennt aus:
die von der Normalisierung gelöschten Markierungen und die eingehende Markierung, die ein „beide
behalten"-Duplikat bewusst nicht erbt (Neuanlage-Semantik, E-10 Regel 2) – letztere sieht die
Normalisierung nicht, sie bliebe ohne eigenen Ausweis still.

## Händlerlogos (P9.1 Schritt 7, E-3, E-9, ADR-011)

`HaendlerLogoSpeicher` steht bewusst **neben** den fünf Repository-Protokollen, nicht in ihnen: Er
verwaltet Dateien im Dateisystem, nicht Zeilen in der Datenbank, kennt keine `EntitaetsMetadaten` und
vergibt keine Änderungskennungen – dieselbe Trennung wie bei `SicherungsVerwaltung` (ADR-007 §4.3).
Er ist die **einzige** Stelle im Projekt, die eine Logodatei öffnet, schreibt oder löscht.

Zusicherungen des Vertrags:

- **Kein ungeprüfter Lesepfad.** `lesen(haendlerID:deskriptor:)` wirft, sobald die Datei fehlt, nicht
  lesbar ist oder die SHA-256-Prüfsumme abweicht. Jede angezeigte oder exportierte Byte-Folge ist
  damit gegen ihren Deskriptor belegt.
- **Der Deskriptor entsteht nur hier.** `schreiben(haendlerID:daten:kantenlaenge:)` berechnet
  Prüfsumme und Bytegröße selbst, schreibt atomar, liest die Datei erneut, bestätigt sie und liefert
  erst dann den `HaendlerLogo`-Deskriptor. Kein Aufrufer konstruiert einen Deskriptor eigenhändig,
  deshalb können Datei und Deskriptor über diesen Weg nicht auseinanderlaufen.
- **Grenzen werden vor jedem Schreibvorgang geprüft** (Format `jpeg`, Kantenlänge 512, höchstens
  256 KB, E-5) – eine abgelehnte Datei hinterlässt keine Spur.
- **`befund(haendlerID:deskriptor:)` wirft nie.** Anzeige (E-7) und der abschließende Import-Abgleich
  (E-9 Phase 4) prüfen viele Händler nacheinander und müssen jeden Fall benennen können, statt beim
  ersten Fehler abzubrechen.
- **Die Phasen-Operationen sammeln Fehler.** `bereitstellen(_:)` und `uebernehmen(haendlerIDs:)`
  liefern `[LogoDateiFehler]` – Händler-ID plus Fehlerart als `Equatable`-Wert, damit ein Bericht
  geprüft und nicht nur angezeigt werden kann.
- **`entfernen(haendlerID:)` ist idempotent**; eine bereits fehlende Datei ist kein Fehler.

Der Speicher ist ein `actor`: Die drei Verzeichnisse tragen keine Transaktionsgarantie, und ein
laufender Import darf sich nicht mit Anzeige oder Bereinigung verschränken.

**Was der Speicher ausdrücklich nicht tut:** Er kennt die Datenbank nicht und kann deshalb keinen
Datensatz verändern. Ein Deskriptor ohne passende Datei bleibt bestehen (I-7) – die Entscheidung, ihn
zu löschen, trifft ausschließlich die Person über „Logo entfernen" in der Händlerverwaltung.

Die Verwaisten-Bereinigung (`HaendlerLogoBereinigung`, Domäne, analog `PapierkorbBereinigung`) läuft
ausschließlich beim App-Start und entfernt nur Live-Dateien ohne zugehörige Händlerzeile. Sie setzt
aus, solange ein zurückgestellter Bestand aus einem unvollständig gebliebenen Import existiert.

**Beim Import (P9.1 Schritt 8, ADR-007 §4.6a) bleibt `ImportSchreiber` unverändert.** Er kennt keine
Logodateien und führt weiterhin genau ein `sichernMitRollback()` aus; `HaendlerLogoImportAblauf`
legt sich als Vier-Phasen-Ablauf **um** ihn herum und erhält ihn als Closure. Dadurch gilt die
Reihenfolge „bereitstellen → Datenbank → übernehmen → abgleichen" strukturell und nicht nur durch die
Anordnung in der Oberfläche. Welche Datei übernommen wird, entscheidet der **tatsächliche**
Händlerbestand nach dem Commit: Phase 3 vergleicht die Prüfsummen der bereitgestellten Bytes mit den
Deskriptoren der real geschriebenen Zeilen. Die Merge-Regeln aus ADR-009 werden dabei bewusst nicht
ein zweites Mal nachgebaut – eine zweite Kopie könnte von der ersten abweichen, und dann läge die
Datei einer verlierenden Fassung live (E-8).

## Nicht Teil dieses Pakets

- UI, Fachdaten-Attrappen, konkrete P4–P9-Features.

SwiftData, das `AusgabenPersistenz`-Target und die Datenbankmodelle waren zum Zeitpunkt dieses
Vorpakets zurückgestellt (P3) und sind seit P3 umgesetzt – siehe
[`persistenz-schema.md`](persistenz-schema.md).

## Test-Doppelgänger

`Tests/AusgabenDomainTests/Repositories/Testhilfen/SpeicherFake.swift` implementiert alle fünf
Repository-Protokolle plus `InstallationszustandSpeicher` sowie (seit P6) `GrabsteinRepository` und
`AusgabeRepository.endgueltigLoeschen(...)` als In-Memory-Actor. Er ist **keine
Produktivimplementierung** – seine einzige Aufgabe ist, die Vertragstests dieses Pakets gegen ein
tatsächlich lauffähiges Objekt auszuführen und so zu belegen, dass die Protokolle wie in ADR-009
beschrieben implementierbar sind. Die reale SwiftData-Umsetzung ist seit P3 unabhängig davon in
`AusgabenPersistenz` (`SwiftDataSpeicher`) fertiggestellt – siehe
[`persistenz-schema.md`](persistenz-schema.md).
