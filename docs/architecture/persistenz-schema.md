# Persistenzschema und Migration

Stand: P3 (abgeschlossen). Diese Seite beschreibt die SwiftData-Umsetzung unter
`Sources/AusgabenPersistenz/` – Schemaversionen, Modellabbildung, Transaktionsstrategie und
Migration. Sie ergänzt [`repository-vertraege.md`](repository-vertraege.md) (Protokolle,
Änderungskennungsvergabe) und setzt ADR-003 und ADR-004 in eine konkrete Implementierung um.

## Warum ein eigenes Target

`AusgabenPersistenz` ist das einzige Target, das SwiftData importiert (ADR-003, ADR-010 §4.2).
Aufrufer – künftig das App-Target, heute nur Tests – sehen ausschließlich die
Repository-Protokolle und Domänen-Wertetypen aus `AusgabenDomain`; kein SwiftData-Typ verlässt
diese Schicht.

## Modellabbildung

Sechs `@Model`-Klassen unter `Sources/AusgabenPersistenz/Schema/`, je eine pro
`AusgabenDomain`-Entität sowie eine für `Installationszustand`:

| SwiftData-Modell | Domänen-Typ |
|---|---|
| `SDKategorie` | `Kategorie` |
| `SDUnterkategorie` | `Unterkategorie` |
| `SDHaendler` | `Haendler` |
| `SDZahlungsquelle` | `Zahlungsquelle` |
| `SDAusgabe` | `Ausgabe` |
| `SDInstallationszustand` | `Installationszustand` |
| `SDGrabstein` (seit `SchemaV4`, P6) | `Grabstein` |

**Bewusst keine SwiftData-`@Relationship`, sondern flache `UUID`-Fremdschlüssel** (z. B.
`SDAusgabe.kategorieID: UUID`, nicht `SDAusgabe.kategorie: SDKategorie?`). Referenzielle
Integrität (`StammdatenLoeschFehler.nochReferenziert`, Namenseindeutigkeit einer Unterkategorie
innerhalb ihrer Elternkategorie) ist laut ADR-003/ADR-004 „Aufgabe der Repository-Schicht, nicht
der Datenbank". Eine SwiftData-Beziehung würde diese Prüfung nicht ersetzen, aber zusätzliche
CloudKit-Auflagen (verpflichtende Inverse, keine `.deny`-Löschregel) einführen, ohne einen Vorteil
zu bieten. Die Fremdschlüssel bleiben deshalb einfache Werte, genau wie in den
Domänen-Entitäten selbst.

Weitere Abbildungsentscheidungen:

- `Aenderungskennung` (`revision: Int64`, `geraeteID: UUID`) wird auf zwei flache Attribute
  abgebildet statt als eingebetteter Wertetyp.
- `Kalendertag` wird über `alsUTCDatum()`/`init(ausUTCDatum:)` (ADR-006) als `Date` auf
  UTC-Mitternacht gespeichert; die Umwandlung findet ausschließlich in
  `Sources/AusgabenPersistenz/Mapping/` statt.
- `Herkunft` wird als fester Rohwert-`String` (`"manuell"`/`"wiederkehrend"`) gespeichert, manuell
  zugeordnet statt über die (nur für einen internen Zweck synthetisierte) `Codable`-Konformität
  von `Herkunft` – siehe `AusgabeMapping.swift`.
- `Ausgabe` hat keinen öffentlichen, nicht validierenden Initialisierer (der validierende
  Initialisierer lehnt ein Datum in der Zukunft ab, F-02). Da diese Prüfung laut K10 **nicht**
  rückwirkend für Bestandsdaten gelten darf, nutzt `AusgabeMapping.domaene(_:)` die direkte, nicht
  validierende Rekonstruktion `Ausgabe.ausBestandsdaten(...)` (dieselbe K10-Ausnahme wie
  `init(from: Decoder)`, siehe Abschnitt „P9: K14-Leistungsnachweis" unten). Bis P9 lief diese
  Rekonstruktion stattdessen über einen In-Prozess-JSON-Rundlauf über `Ausgabe`s `Codable`-Konformität
  – seit `44be275` (P9, K14) durch `ausBestandsdaten(...)` ersetzt, weil der JSON-Rundlauf je Treffer
  spürbar zur Kostenstelle des Auswertungsaggregats beitrug (Opus-Review-Befund I-9, P9: dieser
  Abschnitt beschrieb bis zur Nachbesserung noch den entfernten JSON-Rundlauf, im Widerspruch zum
  eigenen P9-Abschnitt).

**CloudKit-Tauglichkeit ab Schemaversion 1** (ADR-004 §4): kein `@Attribute(.unique)`, jedes
Attribut trägt einen Vorgabewert, keine `@Relationship` und damit keine `.deny`-Löschregeln. Dies
wird durch Konstruktion sichergestellt (Selbstprüfung); eine automatische CloudKit-Schemavalidierung
ist erst mit einer echten CloudKit-Verbindung (P13, Apple-Developer-Mitgliedschaft) möglich und
deshalb nicht Teil dieses Pakets.

## Transaktionsstrategie

`SwiftDataSpeicher` (`Sources/AusgabenPersistenz/SwiftDataSpeicher.swift`) ist ein `actor`, der
genau einen `ModelContext` hält und alle acht Protokolle implementiert (fünf Repository-Protokolle,
`InstallationszustandSpeicher`, seit der P4-Nachbesserung `ErsteinrichtungAbschluss` und seit der
P5-Nachbesserung `AusgabeErfassung` – analog zum `SpeicherFake` aus dem Vorpaket zu P3, aber gegen
einen echten `ModelContainer`).

**Verbindliche Anforderung aus `repository-vertraege.md`:** Das Schreiben einer Entität und das
Fortschreiben von `Installationszustand.lokalerZaehler` müssen in derselben Transaktion erfolgen.
Umsetzung: Jede schreibende Methode

1. prüft fachliche Vorbedingungen (z. B. `UnterkategorieSpeichernFehler.nameBereitsVergeben`,
   `StammdatenLoeschFehler.nochReferenziert`) **vor** jeder Kontextmutation,
2. berechnet die neue Änderungskennung über `Aenderungskennungsvergabe` und schreibt dabei
   `lokalerZaehler` in die (noch nicht gespeicherte) `SDInstallationszustand`-Zeile,
3. schreibt die Fachfelder und Metadaten der Zielzeile,
4. ruft genau einmal `context.save()` auf.

Schlägt Schritt 4 fehl, macht `context.rollback()` beide Änderungen (Entität und Zähler) gemeinsam
rückgängig – ein Fehlschlag hinterlässt nie einen Teilzustand. `AtomaritaetTests.swift` prüft dies
über den einzigen Weg, den die Repository-Schicht selbst kennt: Ein abgelehnter Schreibversuch
(doppelter Name, referenzierte Löschung) lässt `lokalerZaehler` nachweislich unverändert.

**`sichernMitRollback()` statt eines rohen `context.save()` an jeder Schreibstelle.** Der Actor teilt
genau einen `ModelContext` über alle sechs Protokolle. Ein `loeschen(...)`, dessen `save()`
fehlschlägt, hinterließe ohne Rollback die bereits vorgenommene `context.delete(...)`-Mutation als
„pending change" im geteilten Kontext – der Aufrufer hat einen Fehler erhalten und hält die Löschung
für nicht erfolgt, trotzdem würde sie beim nächsten erfolgreichen `save()` eines völlig anderen,
unabhängigen Aufrufs unbeabsichtigt mitcommittet. Dieser Fund einer unabhängigen Opus-Prüfung führte
dazu, dass jeder `context.save()`-Aufruf **innerhalb von `SwiftDataSpeicher`** – auch in den vier
`loeschen(...)`-Methoden und in `InstallationszustandSpeicher.schreiben(_:)` – über
`sichernMitRollback()` läuft, nicht nur im `speichern`-Pfad der Entitäten. (Der einzige
`context.save()`-Aufruf außerhalb dieses Actors liegt im `didMigrate`-Block von
`AusgabenMigrationPlan` und arbeitet auf einem von SwiftData während der Migration selbst
bereitgestellten, separaten Kontext – siehe unten.) `TransaktionsFehlerinjektionTests.swift` prüft
den Rollback-Pfad zusätzlich direkt: `SwiftDataSpeicher.naechsterTestFehlerBeimSpeichern` (nur über
`@testable import` sichtbar) erzwingt einen `save()`-Fehlschlag, ohne einen echten Fehler auf
Betriebssystemebene provozieren zu müssen, und belegt für Neuanlage, Aktualisierung und Löschung,
dass weder die Entität noch `lokalerZaehler` einen Teilzustand zurücklassen.

Jeder dieser drei Fehlerinjektionstests prüft das **zweifach**: zuerst über denselben
`SwiftDataSpeicher`/`ModelContext`, der den Fehlschlag verursacht hat (schnelles, unmittelbares
Feedback), und zusätzlich über einen völlig frischen `SwiftDataSpeicher` gegen denselben
`ModelContainer`. Der zweite Schritt ist der eigentlich entscheidende: Ein neuer `ModelContext`
sieht ausschließlich tatsächlich persistierte Daten, nie ungesicherte Änderungen eines anderen
Contexts – das gilt auch für einen In-Memory-Container, weil mehrere `ModelContext`-Instanzen
desselben `ModelContainer` einen gemeinsamen zugrunde liegenden Store teilen. Ohne diesen zweiten
Schritt bliebe denkbar, dass ein fehlerhafter `ModelContext` seine eigenen Änderungen nur lokal
„vergisst", ohne dass der Store selbst tatsächlich unverändert ist – ein Test gegen denselben
Context könnte das nicht unterscheiden.

**Der einmalige Bootstrap der `SDInstallationszustand`-Zeile speichert nicht separat.**
`installationszustandZeile()` legt eine fehlende Zeile nur an (`context.insert(...)`), speichert sie
aber **nicht** selbst. Aufgerufen wird sie aus `metadatenFuerSchreiben(...)`, das wiederum aus jeder
`speichern(...)`-Methode kommt – deren abschließendes `sichernMitRollback()` sichert dadurch Entität,
Metadaten und eine gegebenenfalls neu angelegte Installationszustand-Zeile gemeinsam in **einem**
`save()`, auch beim allerersten Schreibvorgang einer frischen Installation.
`SwiftDataSpeicher.anzahlSpeichernAufrufe` (ebenfalls nur über `@testable import`) macht das direkt
zählbar; `testErsterSchreibvorgangSpeichertGenauEinmal` in `TransaktionsFehlerinjektionTests.swift`
belegt `anzahlSpeichernAufrufe == 1` nach dem ersten `speichern(...)`-Aufruf einer frischen
Installation. Eine frühere Fassung rief hier zusätzlich ein eigenes, vorgezogenes `save()` auf –
zwei getrennte Transaktionen statt einer.

Diese Vereinfachung wäre für `lesen()`/`schreiben(_:)` **nicht** korrekt: Beide sind selbst keine
größeren Schreibvorgänge, die eine neu angelegte Zeile nachträglich sichern würden. Ein
alleinstehendes erstes `lesen()` – ohne jeden folgenden Schreibvorgang – muss die dabei neu erzeugte
`geraeteID` trotzdem dauerhaft persistieren, sonst verstieße es gegen die Zusicherung „stabile, beim
ersten Start erzeugte Kennung" aus `Installationszustand`: Ein zweiter Prozessstart ohne
zwischenzeitlichen Schreibvorgang müsste sonst eine neue `geraeteID` erzeugen. Beide Methoden rufen
deshalb `installationszustandZeileGespeichert()` auf, die diese Garantie zusätzlich selbst übernimmt
(ein eigenes `save()`, falls die Zeile neu angelegt wurde). `testErstesLesenSpeichertSofort` belegt
die Aufrufzählung innerhalb desselben Kontexts; `testErstesLesenPersistiertGeraeteIDUeberNeustart`
belegt die eigentliche Zusicherung – Stabilität über einen echten Neustart hinweg – anhand eines
dateibasierten Containers, der geschlossen und unabhängig neu geöffnet wird.

`loeschen(...)` vergibt bewusst **keine** neue Änderungskennung: Die physische Löschung von
Stammdaten ist – anders als das in ADR-009 §4.3 genannte „endgültige Löschen" einer `Ausgabe` mit
Grabstein – kein synchronisierbarer Vorgang, solange es keinen Grabstein-Typ gibt (P6). Der
`lokalerZaehler` bleibt bei einer erfolgreichen Löschung deshalb unverändert.

**`ErsteinrichtungAbschluss` (P4-Nachbesserung) wendet dasselbe Muster über mehrere Entitäten hinweg
an.** `ErsteinrichtungAbschluss+SwiftDataSpeicher.swift` prüft zunächst die Idempotenzbedingung (kein
bereits vorhandener Kategorienbestand, `zeileExistiert(FetchDescriptor<SDKategorie>())`) und bereitet
dann – bei leerem Bestand – alle Kategorien- und Zahlungsquellen-Zeilen im selben `ModelContext` vor.
Jede Zeile erhält ihre Metadaten über `metadatenFuerSchreiben(...)`, das dieselbe, fortlaufend im Kontext
mitgeführte `SDInstallationszustand`-Zeile liest und beschreibt und ihr dabei über alle zehn (bzw. mehr)
Entitäten hinweg lückenlos aufsteigende Revisionen zuweist. Erst danach ruft **ein einziges**
`sichernMitRollback()` `context.save()` auf und speichert alles gemeinsam. Schlägt es fehl, rollt
`context.rollback()` sämtliche noch nicht gespeicherten Einfügungen – Kategorien **und**
Zahlungsquellen – gemeinsam zurück; es kann nie eine Teilmenge übrig bleiben.

Prüfung und Schreiben liegen bewusst in **derselben** aktor-isolierten Methode, nicht in einer separaten,
vorgelagerten Prüfung des Aufrufers: Ein aus zwei getrennten Aufrufen zusammengesetzter Ablauf (erst
`KategorieRepository.alle(...)` lesen, dann bei leerem Ergebnis schreiben) wäre zwischen beiden Schritten
unterbrechbar und könnte bei zwei zeitgleichen Aufrufen doppelte Standardkategorien erzeugen – dieselbe
Fehlerklasse wie der ursprünglich behobene Bug, nur auf einer Ebene höher. Da die gesamte Methode
innerhalb ihres eigenen Rumpfs nie tatsächlich suspendiert (keine `await`-Aufrufe, die dem Actor die
Kontrolle entziehen, bevor `sichernMitRollback()` zurückkehrt), kann kein zweiter, zeitgleicher Aufruf
desselben `SwiftDataSpeicher` zwischen Prüfung und Schreiben dazwischentreten;
`testGleichzeitigeAufrufeVerhindernDoppeltenBestand` in
`ErsteinrichtungAbschlussPersistenzTests.swift` belegt das mit zwei parallelen `async let`-Aufrufen.

Ausführliche Begründung, warum dies eine eng zugeschnittene Ergänzung und keine Vorwegnahme der oben
zurückgestellten geräteübergreifenden Transaktionsschnittstelle ist, in
[`repository-vertraege.md`](repository-vertraege.md). Weitere Fehlerinjektionstests in
`ErsteinrichtungAbschlussPersistenzTests.swift`.

**`AusgabeErfassung` (P5-Nachbesserung, Opus-Review-Befund B-4) wendet dasselbe Muster auf genau zwei
feste Entitäten an.** `AusgabeErfassung+SwiftDataSpeicher.swift` prüft zunächst zwei Vorbedingungen
(beide **vor** jeder Kontextmutation): `ausgabe.haendlerID == neuerHaendler?.metadaten.id` (wirft sonst
`AusgabeErfassungFehler.haendlerIDStimmtNichtUeberein`) und – falls ein neuer Händler übergeben wurde –
dass unter dessen ID noch keine Zeile existiert (wirft sonst `haendlerExistiertBereits`,
Opus-Review-Befund B-16 aus der gezielten Nachprüfung: `SDHaendler.id` trägt aus CloudKit-Gründen
bewusst kein `.unique`-Attribut, ohne diese Prüfung entstünden bei einem Aufruf mit bereits vergebener
ID stillschweigend zwei Zeilen mit identischer ID). Danach bereitet die Methode – falls ein neuer
Händler übergeben wurde – dessen Zeile sowie die Ausgabe-Zeile im selben `ModelContext` vor, jede mit
eigener, über `metadatenFuerSchreiben(...)` fortlaufend vergebener Änderungskennung. Erst danach ruft
**ein einziges** `sichernMitRollback()` `context.save()` auf. Schlägt es fehl, rollt `context.rollback()`
beide Zeilen gemeinsam zurück – der Fehlerfall, der die Nachbesserung ausgelöst hat (ein bereits
gespeicherter, dann unreferenziert bleibender Händler), ist damit strukturell ausgeschlossen, nicht nur
durch eine wiederholungssichere Zuordnung im UI-Zustand gemildert. `zeile(ausgabeID:)`,
`neueLeereAusgabeZeile(id:)`, `neueLeereHaendlerZeile(id:)` und `zeile(haendlerID:)` sind aus
`AusgabeRepository+SwiftDataSpeicher.swift` bzw. `HaendlerRepository+SwiftDataSpeicher.swift` dafür
bewusst nicht `private`, demselben Muster wie `KategorieRepository`s `neueLeereZeile(id:)` für
`ErsteinrichtungAbschluss`.

`AusgabeErfassungPersistenzTests.swift` prüft, analog zu `ErsteinrichtungAbschlussPersistenzTests.swift`:
den erfolgreichen Ablauf (Händler-ID und alle Ausgabendetails korrekt persistiert), genau einen
`save()`-Aufruf für beide Entitäten, einen injizierten Fehlschlag (weder Händler noch Ausgabe noch ein
fortgeschriebener `lokalerZaehler` bleiben zurück – geprüft über denselben **und** einen frischen
`SwiftDataSpeicher`), eine Wiederholung nach Fehler ohne Doppelhändler, den Vertragsfehler bei
inkonsistenter Händler-ID, den Vertragsfehler bei bereits vergebener Händler-ID (B-16) sowie das
gleichzeitige Aktualisieren einer bestehenden Ausgabe mit Verknüpfung eines neuen Händlers (B-17, der
F-09-Fall „bestehende Ausgabe nachträglich mit einem Händler versehen").

## Schemaversionen und Migration

| Version | Änderung |
|---|---|
| `SchemaV1` (1.0.0) | Erste Version: die sechs Modelle wie oben beschrieben. |
| `SchemaV2` (2.0.0) | `SDAusgabe` erhält `waehrungscode: String = "EUR"`. |
| `SchemaV3` (3.0.0, P5) | `SDKategorie` erhält `istAngeheftet: Bool = false` (F-04, `Kategorie.istAngeheftet`). |
| `SchemaV4` (4.0.0, P6) | Neu: `SDGrabstein` (`id`, `entitaetsTyp: String`, `revision: Int64`, `geraeteID: UUID`) – der Rest einer endgültig gelöschten `Ausgabe` (F-10, ADR-009 §4.7). Rein additiv, alle sechs übrigen Modelle unverändert. |
| `SchemaV5` (5.0.0, P7) | Neu: vier Wiederholungs-Tabellen `SDWiederholungsSerie`, `SDWiederholungsRegelVersion`, `SDWiederholungsVorkommnis`, `SDWiederholungspause` (F-11 bis F-16, ADR-005). Rein additiv, alle sieben übrigen Modelle unverändert. |
| `SchemaV6` (6.0.0, aktuell, P9.1) | `SDHaendler` erhält `standardKategorieID: UUID?`, `symbol: String?` und die vier Logo-Deskriptorfelder `logoFormat`/`logoKantenlaenge`/`logoByteGroesse`/`logoPruefsumme`; `SDZahlungsquelle` erhält `istStandard: Bool = false` (E-1, E-3, E-10). Rein additiv, alle neun übrigen Modelle unverändert. |

`AktuellesSchema.swift` bündelt Typaliase auf die jeweils aktuelle Version (`SchemaV6`), damit
`SwiftDataSpeicher` und die Mapping-Schicht nicht direkt auf eine konkrete Versionsnummer verweisen.

**Warum es in P3 bereits eine zweite Version gibt.** ADR-003 §6 verlangt: „Ein Migrationstest lädt
jeden [Fixture-]Stand und prüft nach der Migration die Datenwerte – nicht nur, dass das Öffnen
gelingt." Ohne eine zweite Version gäbe es nichts zu migrieren. Die Änderung ist bewusst realistisch
und nicht beliebig gewählt: ADR-006 §7 nennt Mehrwährungsfähigkeit ausdrücklich als plausible
spätere Erweiterung von `Geldbetrag`. `AusgabenDomain` selbst bleibt unverändert –
`waehrungscode` ist eine rein persistenzinterne Vorbereitung, die die Mapping-Schicht beim
Schreiben konstant auf `Geldbetrag.waehrung` setzt und beim Lesen validiert.

Die Migrationsstufe `migrationV1ZuV2` in `AusgabenMigrationPlan` ist bewusst `.custom` statt
`.lightweight`: Neben dem neuen Attribut normalisiert sie zusätzlich eine echte
Datenwert-Transformation – eine nur aus Leerraum bestehende `notiz` wird auf `nil` gesetzt. Das
macht die migrierten Datenwerte für einen Test tatsächlich prüfbar, statt nur eine strukturelle
Änderung zu demonstrieren.

**`SchemaV3` (P5): `Kategorie.istAngeheftet`.** F-04 verlangt, dass angeheftete Kategorien in den
Schnellkategorien vor allen anderen stehen (`Schnellkategorien.auswahl(...)`, `AusgabenDomain`).
`SDKategorie` erhält dafür `istAngeheftet: Bool = false` – CloudKit-tauglich (Vorgabewert, kein
`@Attribute(.unique)`, keine `@Relationship`, ADR-004 §4). Die Migrationsstufe `migrationV2ZuV3` ist
bewusst `.lightweight` statt `.custom`: Anders als bei `waehrungscode` gibt es hier keine
Datenwert-Transformation zu leisten – jede bestehende Zeile soll schlicht den Attribut-Vorgabewert
`false` erhalten, was `.lightweight` bereits rein strukturell leistet. `KategorieMapping.swift`
bildet das Feld in beiden Richtungen ab; `Kategorie`s `Codable`-Konformität liest ein fehlendes
`istAngeheftet` (z. B. aus einem vor P5 exportierten Datensatz) über `decodeIfPresent(...) ?? false`
mit derselben Vorwärtskompatibilitäts-Semantik.

## P6: Grabsteine, Import-Schreiber, Migrationssicherung

**`endgueltigLoeschen(ausgabeID:heute:)` (`AusgabeRepository+SwiftDataSpeicher.swift`) wendet
dasselbe Transaktionsmuster wie jedes einzelne `speichern(...)` an**, nur auf zwei Entitäten (Löschen
+ Anlegen) statt einer Aktualisierung: prüft `geloeschtAm != nil` vor jeder Kontextmutation (wirft
sonst `PapierkorbFehler.nichtImPapierkorb`/`.nichtGefunden`), berechnet die neue Änderungskennung über
`metadatenFuerSchreiben(...)`, löscht die `SDAusgabe`-Zeile, legt die `SDGrabstein`-Zeile an, genau
ein `sichernMitRollback()`. `PapierkorbBereinigung` (`AusgabenDomain`) ruft dies je fälligem
Papierkorb-Treffer einzeln auf – kein Batch-Transaktions-Anspruch über alle Treffer hinweg, jede
einzelne Löschung ist für sich atomar und die Sammel-Bereinigung dadurch robust gegen einen
Teilausfall (Invariante 13).

**`ImportSchreiber+SwiftDataSpeicher.swift`** setzt die beiden Import-Modi aus ADR-007 §4.6 um, jeder
Modus als **ein** `sichernMitRollback()`:

- `vollstaendigWiederherstellen(_:heute:)` löscht alle Zeilen der sieben Tabellen im Kontext und fügt
  den kompletten Dateiinhalt unverändert wieder ein – Metadaten direkt aus der Datei
  (`schreibeMetadaten(_:_:)` mit der gelesenen `EntitaetsMetadaten`, **kein** Aufruf von
  `Aenderungskennungsvergabe`, da der Modus keine Fassungen vergleicht, ADR-007 §4.6). Hebt
  `lokalerZaehler` auf `max(aktuell, SicherungsDatei.hoechsteRevision())` an, `geraeteID` bleibt
  unangetastet.
- `zusammenfuehrenSchreiben(_:heute:)` wendet einen bereits vollständig aufgelösten
  `ZusammenfuehrungsSchreibplan` (`AusgabenDomain`) an: Upserts je Typ (find-or-create über die
  bereits vorhandenen `zeile(...)`-Helfer, dieselben wie für die einzelnen Repository-Protokolle –
  dafür in `KategorieRepository`/`UnterkategorieRepository`/`ZahlungsquelleRepository`s
  SwiftData-Erweiterungen ebenfalls nicht mehr `private`), `ausgabenLoeschen`/`grabsteineLoeschen` als
  `context.delete(...)` (ADR-009 §4.8, beide Vergleichsrichtungen zwischen einer Ausgabe und ihrem
  Grabstein), Grabstein-Upserts. Hebt `lokalerZaehler` auf `max(aktuell,
  plan.hoechsteGesehenRevision)` an – über **alle gesehenen**, auch verlierende Revisionen (ADR-009
  §4.4).

Beide Methoden nutzen ausschließlich bereits vorhandene Bausteine, keine neue generische
Transaktionsabstraktion. Die eigentliche Merge-/Konfliktlogik (`Zusammenfuehrung`,
`ImportOrchestrierung`, `ReferentielleValidierung`) ist reine `AusgabenDomain`-Fachlogik ohne
SwiftData-Bezug – `ImportSchreiber` bekommt nur das bereits fertige Ergebnis zum Schreiben.

**Migrationssicherung vor dem Öffnen des produktiven Containers (ADR-003 §4).**
`AusgabenModelContainer.erzeugeProduktiv(...)` kopiert vor jedem Öffnen die vorhandene Store-Datei
1:1 (inkl. `-wal`/`-shm`) in eine einzelne, sich selbst überschreibende Datei
`Application Support/Migrationssicherung/vor-oeffnen.store` – ein roher Byte-Kopiervorgang statt
eines JSON-Exports (unabhängig vom Gelingen jeder späteren Lese-Operation über typisierte
Repositories), unbedingt bei jedem Start (kein Versuch, „steht eine Migration an" zuverlässig ohne
Kenntnis des SwiftData-internen Formats zu erkennen), rein Best-Effort (ein Kopierfehler blockiert
das Öffnen nicht – ein voller Datenträger darf die App nicht vollständig unbenutzbar machen). Nimmt
**nicht** an der 10-Stände/30-Tage-Regel der JSON-Sicherungsstände (`SicherungsVerwaltung`, unten)
teil – ausführliche Begründung in der P6-Akzeptanzmatrix, Abschnitt 2.2.

**`SicherungsVerwaltung`/`DateibasierteSicherungsVerwaltung`** (lokale JSON-Sicherungsstände, F-22,
ADR-007 §4.3/§4.4) liegen bewusst vollständig in `AusgabenDomain`, nicht in `AusgabenPersistenz`: rein
`Foundation`/`FileManager`-basiert, ohne SwiftData-Abhängigkeit, damit sie unabhängig von SwiftData
testbar bleiben (ADR-007 §6). Das Manifest liegt als eigene JSON-Datei neben den Sicherungsdateien,
außerhalb der SwiftData-Datenbank.

## P7: Wiederkehrende Ausgaben

**`SDWiederholungsRegelVersion` bildet `Wiederholungsintervall`/`Terminanker`/`WiederholungsVorlage`
als flache Attribute ab statt als kodierten Blob** – konsistent mit der bestehenden „flache Attribute
statt eingebetteter Wertetypen"-Linie (siehe `Aenderungskennung` oben): `intervallEinheit: String`,
`intervallVielfaches: Int`, vier optionale Anker-Felder (`ankerTyp`, `ankerWochentag`,
`ankerTagImMonat`, `ankerMonat` – `ankerTagImMonat` wird sowohl für `.tagImMonat` als auch für den
Tag-Anteil von `.monatUndTag` wiederverwendet) sowie sechs `vorlage*`-Felder. `WiederholungsRegelVersionMapping.swift`
kapselt die Hin-/Rückrichtung dieser Kodierung.

**`WiederholungsErzeugung.vollstaendigenLaufDurchfuehren(heute:)` (`WiederholungsErzeugung+SwiftDataSpeicher.swift`)
ist die größte Mehr-Entitäten-Transaktion des Projekts:** liest alle Serien sowie je Serie ihre
Versionen/Pausen/Vorkommnisse, berechnet über die reine `WiederholungsFaelligkeitsberechnung`
(`AusgabenDomain`) die fehlenden Termine, bereitet **alle** daraus entstehenden `SDAusgabe`-/
`SDWiederholungsVorkommnis`-Zeilen **aller** Serien im selben `ModelContext` vor und ruft danach
**ein einziges** `sichernMitRollback()` für den gesamten Lauf auf – bewusst eine Transaktion über
alle betroffenen Serien statt pro Serie atomar (P7-Akzeptanzmatrix, Entscheidung 7), damit ADR-005
§4.5 („in genau einem Speichervorgang") wörtlich statt als Verengung gelesen wird. Die zugehörige
Laufsperre (`WiederholungsErzeugungsLauf`, ein `actor` mit explizit verwalteter `laufenderTask`) liegt
vollständig in `AusgabenDomain`, da sie keinen SwiftData-Bezug hat – siehe deren ausführliche
Dokumentation zur Reentranz-Problematik reiner Aktor-Isolation.

`WiederholungsRegelAnlage`/`WiederholungsRegelAenderung`/`WiederholungsAusnahmeBearbeitung` folgen dem
etablierten Muster enger, mehrere Entitäten umfassender Transaktionen (`ErsteinrichtungAbschluss`,
`AusgabeErfassung`): jeweils **ein** `sichernMitRollback()` über die betroffenen Zeilen. Die
eigentliche Planungslogik (`erzeugungAb`-Wahl, Zeitplan-Übernahme bei einer Inhaltsänderung) liegt in
reinen, persistenzfreien `AusgabenDomain`-Funktionen (`WiederholungsRegelAnlagePlanung`,
`WiederholungsRegelAenderungPlanung`), die sowohl `SwiftDataSpeicher` als auch der
Domain-Test-Doppelgänger aufrufen – analog `Aenderungskennungsvergabe`.

## P9.1: Händlerdarstellung, Standardkategorie und Standard-Zahlungsquelle (`SchemaV6`)

`SchemaV6` ist rein additiv und ändert keinen einzigen Bestandswert. Die Migrationsstufe
`migrationV5ZuV6` ist deshalb `.lightweight` – aus demselben Grund wie `migrationV3ZuV4`/
`migrationV4ZuV5`: Jedes neue Attribut ist optional oder trägt einen CloudKit-tauglichen
Vorgabewert, es gibt nichts zu transformieren.

**Ausdrücklich kein `didMigrate`** (P9.1 E-18, Invariante I-11): Die Stufe legt weder eine
Zahlungsquelle „Bar" an, noch setzt sie rückwirkend eine Standardquelle oder eine
Händler-Standardkategorie. Beides wäre eine Wertänderung an Bestandsdaten. Nach der Migration gilt
für jede vorhandene Zeile: Händler ohne Standardkategorie, ohne Symbol, ohne Logo; Zahlungsquelle mit
`istStandard == false`.

**Der Logo-Deskriptor liegt flach, die Bildbytes liegen gar nicht in der Datenbank** (E-3).
`SDHaendler` trägt vier optionale Felder (`logoFormat`, `logoKantenlaenge`, `logoByteGroesse`,
`logoPruefsumme`) statt eines eingebetteten Wertetyps – dieselbe Linie wie `Aenderungskennung` und
`SDWiederholungsRegelVersion`. Die Bilddatei selbst liegt unter
`Application Support/Haendlerlogos/<haendlerUUID>.jpg`; **auch ihr Pfad wird nicht gespeichert**, er
wird aus `id` abgeleitet, weil ein persistierter absoluter Pfad nach einer App-Neuinstallation (neuer
Container-Pfad) ins Leere liefe. Der Grund für die Ablage außerhalb der Datenbank ist der heiße
Lesepfad: `HaendlerRepository.alle(...)` wird von Filterleiste, Auswertung und Export aufgerufen und
darf keine Blobs materialisieren (K14).

`HaendlerMapping.swift` kapselt die Zusammensetzung: **alle vier Felder gesetzt** → `HaendlerLogo`,
**alle vier `nil`** → kein Logo, **jede Mischform** → `HaendlerMappingFehler.unvollstaendigerLogoDeskriptor`.
Bewusst ein gemeldeter Lesefehler statt eines still verworfenen halben Deskriptors: Der Deskriptor ist
der Anker, an dem ein erneuter Import die Datei wiederherstellt (E-9) – ihn unbemerkt fallen zu lassen
wäre ein stiller Datenverlust. Über die Repository-Schreibpfade kann eine Mischform nicht entstehen,
weil `schreibeFachfelder(_:_:)` die vier Felder stets gemeinsam setzt oder gemeinsam löscht.

### Die Logodateien selbst (P9.1 Schritt 7, ADR-011)

Seit Schritt 7 werden die Bytes tatsächlich abgelegt – ausschließlich über den Vertrag
`HaendlerLogoSpeicher` und seine dateibasierte Umsetzung `DateibasierterHaendlerLogoSpeicher`
(`Foundation`/`FileManager`/`CryptoKit`, ohne SwiftData). Drei **Geschwisterverzeichnisse** unter
`Application Support/`:

| Verzeichnis | Zweck | Lebensdauer |
|---|---|---|
| `Haendlerlogos/` | Live-Bestand, `<haendlerUUID>.jpg`, einzige Quelle für Anzeige und Export | dauerhaft |
| `Haendlerlogos.eingehend/` | Phase 1 eines Imports: bereits gegen die Prüfsumme verifizierte eingehende Bytes | nur während eines Imports |
| `Haendlerlogos.vorherig/` | Phase 3/4: der vor einer vollständigen Wiederherstellung **verschobene** (nicht gelöschte) Live-Bestand | bleibt bestehen, solange der Abgleich Fehler meldet |

Dass es Geschwister und keine Unterverzeichnisse sind, ist die strukturelle Grundlage von T-33: Die
Verwaisten-Bereinigung liest ausschließlich reguläre `<UUID>.jpg`-Dateien **direkt** im
Live-Verzeichnis und kann ein Arbeitsverzeichnis gar nicht erfassen.

Geschrieben wird stets atomar (`.atomic`, bzw. `replaceItemAt` beim Übernehmen); ein fehlgeschlagener
Austausch lässt die vorherige Datei unverändert. Auf iOS trägt jede Datei zusätzlich die
Schutzklasse `.complete` (ADR-008 §4.3) – auf macOS, wo die SwiftPM-Tests laufen, lehnt Foundation
diese Option ab und sie entfällt dort. Nach jedem Schreibvorgang wird die Datei **erneut gelesen**
und gegen ihre Prüfsumme bestätigt, bevor der Deskriptor als gültig gilt.

**Löschen der App löscht `Haendlerlogos/` mit** – Datenbank, Sicherungsstände und Logodateien liegen
alle im App-Container. Ein Update über die bestehende Installation lässt sie unangetastet (I-15). Der
Rückweg nach einem Löschen ist ausschließlich die JSON-Sicherung der Formatversion 2 (Schritt 8).

**Referentielle Integrität der Standardkategorie liegt in der Repository-Schicht** (E-1, ADR-004 §4).
Sie wird an **drei** Stellen durchgesetzt, weil es drei Wege in den Bestand gibt:

1. `HaendlerRepository.speichern(...)` lehnt eine `standardKategorieID` ab, die auf keine vorhandene
   Kategorie zeigt (`HaendlerSpeichernFehler.standardKategorieUnbekannt`), geprüft **vor** jeder
   Kontextmutation, damit der Installationszustand unberührt bleibt.
2. `AusgabeErfassung.speichern(_:neuerHaendler:heute:)` ist der zweite Schreibpfad für Händlerzeilen
   und prüft dieselbe Bedingung an derselben Stelle des Ablaufs – sonst wäre die Zusicherung über
   diesen Pfad umgehbar (relevant ab E-2, wo der neu angelegte Händler die Formularkategorie
   übernimmt).
3. `ReferentielleValidierung.pruefen(...)` prüft sie beim **Import**, in beiden Modi. Das ist nötig,
   weil `ImportSchreiber` die Händlerzeilen bewusst direkt über `schreibeFachfelder(_:_:)` schreibt und
   die Repository-Validierung strukturell nicht durchläuft. `nil` ist zulässig; eine fehlende Kategorie
   führt zu `ImportFehler.haendlerOhneStandardkategorie` und benennt **alle** betroffenen Händler
   namentlich.

Anlass für Punkt 2 und 3 war ein Opus-Review-Befund: Eine Sicherungsdatei trägt die neuen Felder
bereits unter Formatversion 1, weil `Haendler.encode(to:)` sie unabhängig von der Formatversion
schreibt. Der Import ist damit schon heute ein aktiver Eingang für diese Felder – siehe
`docs/reviews/p9-1-schritt-3-review.md`.

Umgekehrt ist eine als Standardkategorie referenzierte Kategorie nicht löschbar
(`StammdatenLoeschFehler.nochReferenziert`) – dieselbe Regel wie für Ausgaben- und
Unterkategorieverweise. Kein Schreibpfad in `HaendlerRepository`/`SwiftDataSpeicher` fasst beim
Speichern eines Händlers `SDAusgabe`-Zeilen an; eine geänderte Standardkategorie ist ausschließlich
Vorbelegung für künftige Erfassungen (I-1).

`Zahlungsquelle.istStandard` liegt an der Entität statt in `Installationszustand` oder einer eigenen
Einstellungstabelle (E-10): So reist die Markierung ohne Sonderbehandlung durch Export, Import,
Zusammenführung und Migration. Dass höchstens **eine aktive** Zeile sie trägt (I-5), ist eine
Repository-Zusicherung, keine Datenbankzusicherung. Seit Schritt 4 setzen
`standardZahlungsquelleSetzen(id:heute:)`, `archivierenMitStandardwechsel(id:neuerStandard:heute:)`
und die Import-Normalisierung sie durch – je in genau einer Transaktion; `speichern(_:heute:)` ändert
das Feld gar nicht mehr. Die Regeln selbst liegen in der reinen Domänenfunktion
`StandardZahlungsquelle`; Details in
[`repository-vertraege.md`](repository-vertraege.md), Abschnitt „Standard-Zahlungsquelle".

**Rückwärtskompatibilität der Sicherungsdatei.** `Haendler.init(from:)` liest die drei neuen Felder
über `decodeIfPresent`, `Zahlungsquelle.init(from:)` liest `istStandard` über
`decodeIfPresent(...) ?? false`. Eine vor P9.1 exportierte Datei bleibt damit vollständig importierbar.

### Schritt 10, Stopp D: Sortierung in `HaendlerRepository.alle(...)` (K14-Nachbesserung)

Die Einführung der Händlerverteilung (S-9) ließ T-34 (Kalenderjahr-Auswertungsaggregat) den 250-ms-
Zielwert verfehlen (261,275 ms Median, siehe `docs/reviews/p9-1-schritt-10-replan.md`). Eine
kontrollierte Diagnose identifizierte u. a. die In-Swift-Sortierung in
`HaendlerRepository.alle(einschliesslichArchivierter:)` als eine der plausiblen Kostenstellen: Der
bisherige direkte `.sorted { $0.anzeigename ... }`-Komparator griff bei jedem Vergleich auf die
`@Model`-Eigenschaften der Zeile zu – dieselbe Kostenklasse, die für `AusgabeRepository.suchen(...)`
bereits in P9 gemessen und behoben wurde (siehe oben, „P9, K14-Nachtrag"). Die Behebung folgt exakt
demselben, dort bereits etablierten Muster: `sortiereHaendlerMitTieBreak(_:)`
(`HaendlerRepository+SwiftDataSpeicher.swift`) extrahiert `anzeigename`/`id.uuidString` einmalig je
Zeile in einen reinen Werttyp (`HaendlerSortierschluessel`), sortiert ausschließlich diesen und ordnet
die ursprünglichen `SDHaendler`-Zeilen per Permutation neu an. Vertrag unverändert (Primärsortierung
`anzeigename` aufsteigend, Tie-Break `id.uuidString` aufsteigend, identisch für archivierte und aktive
Händler); nur `alle(...)` betroffen, `vorschlaege(fuerEingabe:)` unverändert.

Gemeinsam mit einer Gruppierungsumstellung von `Auswertung.monatsverlauf`/`tagesansicht` (reine
`AusgabenDomain`-Funktionen, kein Schema-/Repository-Bezug – Details in `docs/testing/README.md`,
Abschnitt „P9.1 Schritt 10") senkte dieses Bündel den T-34-Median auf 235,974 ms (einziger neuer
Entscheidungslauf nach der Nachbesserung).

## Fixture-Store

`Tests/AusgabenPersistenzTests/Fixtures/SchemaV1/ausgaben-schema-v1.store` ist ein kleiner,
dauerhaft eingecheckter SwiftData-Store der Version 1 (ADR-003 §6: „Der Fixture-Store jeder Version
verbleibt dauerhaft im Repository"). Er enthält zwei Kategorien (darunter die Systemkategorie
„Sonstiges"), eine Unterkategorie, einen Händler, eine Zahlungsquelle und drei Ausgaben – darunter
eine mit nur aus Leerraum bestehender Notiz (prüft die Migrationsnormalisierung), eine wiederkehrend
erzeugte mit nicht leerer Notiz (muss unverändert bleiben) und eine im Papierkorb.

`Tests/AusgabenPersistenzTests/Fixtures/SchemaV2/ausgaben-schema-v2.store` (P5) ergänzt einen
zweiten, dauerhaften Ausgangsstand direkt in `SchemaV2` – notwendig, weil der Migrationsplan mit
`SchemaV3` erstmals zwei Stufen umfasst (`SchemaV1` → `SchemaV2` → `SchemaV3`) und ADR-003 §6
verlangt, dass **jeder** eingecheckte Fixture-Stand migriert und anhand von Datenwerten geprüft
wird – nicht nur der älteste. Struktur analog zum `SchemaV1`-Fixture (zwei Kategorien inklusive
„Sonstiges", eine Unterkategorie, ein Händler, eine Zahlungsquelle, drei Ausgaben – regulär,
wiederkehrend, im Papierkorb), mit eigenen IDs.

`Tests/AusgabenPersistenzTests/Fixtures/SchemaV3/ausgaben-schema-v3.store` (P6) ergänzt einen
dritten, dauerhaften Ausgangsstand direkt in `SchemaV3` – der Migrationsplan umfasst mit `SchemaV4`
(`SDGrabstein`) erstmals drei Stufen. Struktur analog zu den beiden vorherigen Fixtures, bewusst
**ohne** Grabstein-Zeile (Grabsteine existieren als Konzept erst ab `SchemaV4`) – die Migration prüft
hier die reine additive Struktur-Erweiterung.

`Tests/AusgabenPersistenzTests/Fixtures/SchemaV4/ausgaben-schema-v4.store` (P7) ergänzt einen
vierten, dauerhaften Ausgangsstand direkt in `SchemaV4` – der Migrationsplan umfasst mit `SchemaV5`
(vier Wiederholungs-Tabellen) erstmals vier Stufen. Struktur analog zu den vorherigen Fixtures,
zusätzlich mit einem Grabstein (existiert als Konzept seit `SchemaV4`), bewusst **ohne**
Wiederholungs-Zeile – die Migration prüft hier die reine additive Struktur-Erweiterung.

`Tests/AusgabenPersistenzTests/Fixtures/SchemaV5/ausgaben-schema-v5.store` (P9.1) ergänzt einen
fünften, dauerhaften Ausgangsstand direkt in `SchemaV5` – der Migrationsplan umfasst mit `SchemaV6`
erstmals fünf Stufen. Anders als die vier älteren Fixtures ist dieser Stand bewusst **vollständig
belegt**: alle elf `SchemaV5`-Tabellen tragen Zeilen, einschließlich Papierkorb, Grabstein und
sämtlicher Wiederholungsdaten (Serie, Regelversion, zwei Vorkommnisse, Pause). Grund ist die
Update-Zusicherung I-15 der P9.1-Akzeptanzmatrix: Genau diese Migration läuft auf dem Gerät über einen
gewachsenen Bestand; ein Fixture, das nur Stammdaten abdeckt, könnte einen Verlust in den Tabellen
nicht aufdecken, die dort am meisten wiegen.

Nur die SwiftData-Hauptdatei wird eingecheckt, keine `-shm`/`-wal`-Begleitdateien: Ein frisch
geschriebener, sauber geschlossener Store lässt sich beim erneuten Öffnen allein aus der
Hauptdatei rekonstruieren (empirisch verifiziert, bevor die Datei übernommen wurde).

`Tests/AusgabenPersistenzTests/Testhilfen/SchemaV1FixtureDaten.swift` bis `SchemaV5FixtureDaten.swift`
enthalten je die festen, dokumentierten IDs/Werte für Testassertions sowie
`erzeugeSchemaV1FixtureStore(an:)` … `erzeugeSchemaV5FixtureStore(an:)`, die die jeweiligen Stores
erzeugt haben. Der **eingecheckte** Store wird von keinem laufenden Test neu erzeugt – die Funktionen
werden dafür nur manuell aufgerufen, falls ein künftiges `SchemaV7` einen weiteren Fixture-Stand
braucht. Ein bestehender Fixture-Store wird dabei nie überschrieben: Er ist der historische
Ausgangsstand, dessen Neuerzeugung genau die Regression verdecken würde, die er nachweisen soll.
Einzige Ausnahme in der Nutzung – nicht in der Datei – ist die Update-Simulation T-44 (siehe unten),
die `erzeugeSchemaV5FixtureStore(an:)` bewusst gegen ein **temporäres** Verzeichnis aufruft.

Migrationstests (`MigrationTests.swift`, seit P9.1 fünf `@Suite`s – „Migration SchemaV1 -> SchemaV6"
bis „Migration SchemaV5 -> SchemaV6") kopieren den jeweils eingecheckten, schreibgeschützten Fixture
in ein temporäres Verzeichnis, öffnen ihn dort mit `AusgabenModelContainer.erzeugeAnURL(_:)`
(`SchemaV6` + `AusgabenMigrationPlan`) und
prüfen anschließend konkrete Datenwerte aller migrierten Entitäten – nicht nur, dass der Store sich
öffnen lässt. Die ersten beiden Suiten prüfen zusätzlich, dass migrierte Kategorien
`istAngeheftet == false` tragen (Attribut-Vorgabewert der `.lightweight`-Stufe `migrationV2ZuV3`); die
dritte Suite prüft, dass die `SDGrabstein`-Tabelle nach der Migration leer, aber lesbar ist und
`endgueltigLoeschen(...)` auf dem migrierten Bestand unmittelbar funktioniert; die vierte Suite prüft
entsprechend für die vier neuen Wiederholungs-Tabellen sowie, dass ein vollständiger Erzeugungslauf
unmittelbar nach der Migration funktioniert. Jede der fünf Suiten prüft zusätzlich, dass die in
`SchemaV6` neu hinzugekommenen Attribute nach der Migration ihre Vorgabewerte tragen – kein Händler
hat eine Standardkategorie, ein Symbol oder ein Logo, keine Zahlungsquelle ist Standardquelle, und
„Bar" entsteht nicht (I-11).

**Update-Simulation (`@Suite` „T-44 – Update-Simulation SchemaV5 -> SchemaV6").** Zusätzlich zu den
Fixture-Suiten bildet eine eigene Suite nach, was auf dem Gerät bei einem Build über die vorhandene
Installation geschieht: Ein dateibasierter Store mit vollständigem Bestand entsteht **im Testlauf**
in `SchemaV5`, wird geschlossen, mit `SchemaV6` erneut geöffnet und Feld für Feld gegen den
Ausgangsbestand verglichen (Stammdaten, Ausgaben, Papierkorb, Grabsteine, Wiederholungsdaten,
Installationszähler). Ein zweiter Öffnungszyklus belegt zusätzlich, dass wiederholtes Öffnen den
Bestand nicht verändert. Der Unterschied zur Fixture-Suite ist bewusst: Dort ist der Ausgangsstand die
eingecheckte, unveränderliche Datei, hier entsteht er frisch – ein künftiger Fehler im
Fixture-Generator selbst kann so nicht beide Prüfungen gleichzeitig blind machen.

## Testabdeckung: Haltbarkeit und Nebenläufigkeit

Die Repository-Tests (siehe `docs/testing/README.md`, Ebene 2) laufen bewusst gegen einen
In-Memory-`ModelContext` und decken deshalb zwei Fragen nicht ab, die für P3 zentral sind. Beide
werden in `DurabilitaetUndNebenlaeufigkeitTests.swift` gesondert geprüft:

- **Haltbarkeit über einen Neustart hinweg** – der eigentliche Zweck jeder Persistenzschicht –, da
  `fetch` gegen einen In-Memory-Kontext auch ungespeicherte Objekte im selben Kontext sieht und ein
  In-Memory-Test allein deshalb keinen echten Neustart simuliert. Der Test schreibt über
  `AusgabenModelContainer.erzeugeAnURL(_:)` in eine temporäre Datei, lässt Container und Speicher
  den Gültigkeitsbereich verlassen, öffnet an derselben URL einen zweiten, unabhängigen Container und
  prüft sowohl die Entität als auch `Installationszustand.lokalerZaehler` im neuen Speicher.
- **Echte Nebenläufigkeit auf demselben `SwiftDataSpeicher`**: Alle übrigen Tests rufen
  `speichern(...)` sequenziell auf; die in ADR-009 §4.3 geforderte Eindeutigkeit vergebener
  Revisionen wird dadurch nie unter tatsächlicher Nebenläufigkeit geprüft. Ein `withThrowingTaskGroup`
  mit 25 gleichzeitigen `speichern(...)`-Aufrufen auf **einen** Speicher belegt, dass die
  Actor-Isolation N verschiedene, lückenlose Revisionen `1...N` erzwingt und `lokalerZaehler`
  anschließend exakt `N` beträgt.

`AusgabenModelContainer.erzeugeProduktiv()` bleibt bewusst ohne eigenen Test: Ihn auszuführen würde
entweder in das echte `Application Support`-Verzeichnis der ausführenden Maschine schreiben oder eine
Umgebungsvariablen-Manipulation (`HOME`) erfordern, deren Zuverlässigkeit über Foundation-Implementierungen
hinweg nicht gesichert ist – beides ein schlechterer Kompromiss als die Lücke selbst. Der
gemeinsame Risikoanteil (derselbe `ModelContainer(for:migrationPlan:configurations:)`-Aufruf, nur
mit einer anderen `ModelConfiguration`) ist über den Haltbarkeitstest gegen `erzeugeAnURL(_:)`
abgedeckt; nur die Verzeichnisauflösung selbst bleibt ungetestet.

## Bekannte Einschränkung: Testausführung erfordert `--no-parallel`

Werden mehrere `AusgabenPersistenzTests`-Testfunktionen von Swift Testing gleichzeitig als
nebenläufige Tasks ausgeführt (Vorgabeverhalten), stürzt der Testprozess vereinzelt mit Signal 11
ab – reproduzierbar bei mehrfachem Lauf ohne `--no-parallel`, nie damit. Ursache ist das
gleichzeitige Anlegen mehrerer unabhängiger In-Memory-`ModelContainer` in rascher Folge; dies
betrifft ausschließlich die Testausführung (jede Testfunktion erzeugt ihren eigenen Container über
`neuerSpeicher()`), nicht die Produktivarchitektur, die pro Installation genau einen Container
vorsieht. `scripts/pruefen.sh` ruft deshalb `swift test --no-parallel` auf; dies wurde über mehrere
Wiederholungen als zuverlässig verifiziert.

**Abgrenzung zur Nebenläufigkeit innerhalb eines Speichers:** Der `withThrowingTaskGroup`-Test in
`DurabilitaetUndNebenlaeufigkeitTests.swift` (siehe oben) belegt über mehrere Wiederholungen
zuverlässig, dass 25 gleichzeitige Schreibvorgänge auf **einen** `SwiftDataSpeicher` korrekt
serialisiert werden. Das Signal-11-Problem entsteht ausschließlich beim gleichzeitigen **Anlegen
mehrerer unabhängiger `ModelContainer`** (ein Container je Testfunktion) und ist damit auf
SwiftDatas Container-Erzeugung selbst eingegrenzt, nicht auf eine unsichere Nebenläufigkeit
innerhalb von `SwiftDataSpeicher`.

## Nicht Teil dieses Pakets

- CloudKit-Anbindung, echte CloudKit-Schemavalidierung (P13).
- Wiederkehrende Ausgaben in Export/Import (`ExportErzeugung`/`SicherungsDatei`/`ImportSchreiber`):
  P7 liefert Domäne und Persistenz vollständig, aber noch keine Aufnahme der vier neuen Tabellen in
  den JSON-Sicherungs-/Wiederherstellungsumfang – bleibt Folgearbeit, sobald P8 eine tatsächliche
  Regelverwaltungs-UI liefert, deren Bestand auch gesichert werden muss.
- Externer Zielordner-Export mit 14-Tage-Erinnerung (ADR-007 §4.5) – bewusst zurückgestellte
  Folgearbeit, siehe P6-Akzeptanzmatrix, Abschnitt „Nicht-Scope". Die lokalen JSON-Sicherungsstände
  (`SicherungsVerwaltung`) sind die notwendige Grundlage dafür, aber Ordnerauswahl,
  sicherheitsbezogenes Lesezeichen und die Erinnerung selbst fehlen noch.
- Grabsteine für Stammdaten: Kategorien/Unterkategorien/Händler/Zahlungsquellen bleiben beim
  `loeschen(...)`-Pfad ohne neue Änderungskennung und ohne Grabstein (P6-Akzeptanzmatrix,
  Entscheidung 1 – F-10 gilt wortgetreu nur für Ausgaben).
- Manuelles endgültiges Löschen einzelner Papierkorb-Einträge vor Ablauf der 30 Tage – F-10 sieht
  ausschließlich die automatische Bereinigung vor.
- ~~Leistungstests gegen den K14-Referenzbestand (25.000 Ausgaben)~~ **erledigt in P9, siehe
  Abschnitt „P9: K14-Leistungsnachweis" unten.**

## P9: K14-Leistungsnachweis

`docs/reviews/p9-akzeptanzmatrix.md` Version 1.3, Abschnitt 7. Referenzbestand: 25.000 Ausgaben, 5
Jahre, 40 Kategorien, 300 Händler (`ReferenzbestandGenerator`, fester Seed), als dateibasierter
SwiftData-Store unter `Tests/AusgabenPersistenzTests/Fixtures/Referenzbestand/`.

**Ursprünglicher Befund:** `AusgabeRepository.suchen(...)` filterte nur den Papierkorb-Status auf
SQL-Ebene vor; jeder Aufruf materialisierte praktisch immer den gesamten nicht gelöschten Bestand
als `SDAusgabe`-Objekte. Zusätzlich lief `AusgabeMapping.domaene(_:)` über einen JSON-Encode-/
Decode-Rundlauf je Treffer. Behoben durch: Zeitraum zusätzlich als SQL-Prädikat (gemeinsam mit dem
Papierkorb-Status in einem `#Predicate`); JSON-Rundlauf ersetzt durch die direkte, nicht validierende
Rekonstruktion `Ausgabe.ausBestandsdaten(...)` (dieselbe K10-Ausnahme wie `init(from: Decoder)`, ohne
JSON). Eine gezielte Messung deckte danach eine weitere, ursprünglich falsch zugeordnete
Kostenstelle auf: nicht der SwiftData-Fetch, sondern die anschließende In-Swift-Sortierung mit
UUID-Tie-Break war mit ~230 von ~443 ms dominant (wiederholter Zugriff auf `@Model`-Eigenschaften
während der Sortiervergleiche). Behoben durch eine Sortier-Vorextraktion in reine Werttypen
(Akzeptanzmatrix Entscheidung 16) – vollständige Herleitung in `docs/reviews/p9-k14-replan.md` und
`docs/reviews/p9-k14-variante-b-befund.md`/`p9-k14-variante-e-befund.md`.

**Gemessene Werte gegen den echten `AusgabeRepository`-Aufruf** (nicht nur den isolierten Prototyp),
Messmethode: ein ungestoppter Warm-up-Durchlauf, danach fünf gestoppte Durchläufe, bewertet wird der
Median. Umgebung: macOS 26.6, Xcode 26.6 (Build 17F113), Swift 6.3.3, Apple M1 Pro, lokaler Mac-Host
(`swift test --no-parallel`). Datum der Messung: 31. August 2026. Vier unabhängige Testprozess-Läufe:

| Messung | Zielwert | Lauf 1 | Lauf 2 | Lauf 3 | Lauf 4 |
|---|---|---|---|---|---|
| Gefilterte Listenabfrage (Monat + Kategorie) | < 100 ms | Median 13,2 ms (Min 13,2 / Max 13,8) | 12,9 ms (12,9/13,2) | 13,1 ms (12,8/13,4) | 13,4 ms (13,1/14,4) |
| Limit-begrenzte Abfrage (jüngste 20, Monat) | < 100 ms | 15,0 ms (14,9/15,2) | 15,1 ms (15,0/17,1) | 15,2 ms (14,8/16,2) | 15,3 ms (14,9/15,9) |
| Auswertungsaggregat (Kalenderjahr, ~4.884 Treffer) | < 250 ms | 237,5 ms (236,1/237,8) | 243,0 ms (237,0/**257,5**) | 236,9 ms (233,2/240,3) | 235,6 ms (233,7/246,7) |

**Marge beim Auswertungsaggregat ist real, aber nicht groß** (Median durchgehend 236–243 ms, ca.
7–15 ms/3–6 % unter dem Zielwert; ein einzelner Maximalwert eines Laufs erreichte 257,5 ms, ohne den
für den Zielwert maßgeblichen Median zu verfehlen). Sollte ein künftiges Paket (P11, größere
Datenmengen oder zusätzliche Auswertungsfelder) diese Marge weiter aufzehren, ist das dokumentiert und
kein überraschender Regressionsbefund.

**Marge und CI-Flakiness-Risiko, präzisiert (Opus-Review-Befund T-3, P9 v1.3).** Der unabhängig vom
Hauptagenten nachgemessene Wertebereich des Auswertungsaggregats lag mit 235,9–245,9 ms geringfügig
höher als die oben dokumentierten 235,6–243,0 ms – der engste beobachtete Median lag damit nur rund
1,6 % unter dem 250-ms-Zielwert, nicht bei den optimistischeren „3–6 %" oben. Beide Messreihen stammen
vom selben Mac-Debug-Build-Verfahren (Abschnitt „Messmethode" oben) und widersprechen sich nicht
grundsätzlich, zeigen aber: Die Marge ist knapp genug, dass eine langsamere CI-Maschine oder gleichzeitige
Systemhintergrundlast den Median über 250 ms drücken könnte, ohne dass sich an Code oder Datenbestand
etwas ändert. Kein Blocker für P9 (der Test bleibt korrekt: Er schlägt in diesem Fall zu Recht fehl,
statt eine Regression zu verschleiern) – aber eine explizit zu benennende CI-Flakiness-Quelle für
`AuswertungsPerformanceTests.testAuswertungsaggregat`, falls sie künftig auf einer langsameren oder
stärker ausgelasteten Maschine als diesem lokalen Mac-Host läuft.

**Bekannte Einschränkung: Bildschirmaufbau bei Mehrmonatszeiträumen (Opus-Review-Befund I-2(ii), P9
v1.3).** `AuswertungenInhaltAnsicht.laden()` setzt vier Repository-Aufrufe ab (Haupt-, Vorperioden-,
Top-N- und Kategorien-Fetch als `async let`), die auf dem gemeinsamen `SwiftDataSpeicher`-Actor
**seriell** laufen – weder `suchen(...)` noch `alle(...)` enthalten einen inneren
`await`-Suspensionspunkt, und Swifts Default-Actor-Executor ist seriell, nicht präemptiv (empirisch
durch den Opus-Reviewer belegt: eine `async let`-Variante und eine strikt sequentielle `await`-Variante
lagen innerhalb der Messstreuung, 0,2–1,7 % Abweichung über drei Läufe). Das ist **kein
K14-Vertragsbruch** – Matrix §7 verlangt für die dritte Pflichtmessung wörtlich nur `suchen(...)` plus
`Auswertung`-Berechnung, weder Vorperioden- noch Top-N-Fetch. Es bedeutet aber: Im Standardzeitraum
`.aktuellerMonat` (Default beim Öffnen der Auswertungen) ist der vollständige Bildschirmaufbau in
~62 ms fertig; bei bewusster Wahl eines mehrmonatigen Zeitraums (Kalenderjahr, YTD, 365 Tage,
mehrmonatig benutzerdefiniert) dauert er stattdessen ~620 ms, weil die vier Aufrufe sich addieren statt
sich zu überlappen. Kein automatisierter Test deckt diesen Bildschirmaufbau als Ganzes ab (nur die
einzelnen Pflichtmessungen aus Matrix §7). Zurückgestellte, über den K14-Vertrag hinausgehende
Optimierung (aus I-2 abgeleitet, siehe `docs/reviews/p9-review.md`, Abschnitt „Disposition je Befund"):
`monatsverlauf`/`tagesansicht` von O(Monate/Tage × n) auf einen einzelnen Gruppierungsdurchlauf
umzustellen, statt (oder zusätzlich zu) einer echten Parallelisierung der vier Fetches.

**Verbleibendes Risiko: `Ausgabe.ausBestandsdaten(...)` ist ein öffentlicher, validierungsfreier
Konstruktionsweg (Opus-Review-Befund I-12, P9 v1.3).** Anders als der reguläre, validierende
`Ausgabe`-Initialisierer lehnt `ausBestandsdaten(...)` (siehe oben, eingeführt für P9-K14) kein
Zukunftsdatum ab (F-02) – Schutz vor Fehlgebrauch besteht ausschließlich durch den Doc-Kommentar
„Nicht für neue Benutzereingaben oder Regelerzeugung", nicht durch den Zugriffsmodifizierer: Die
Methode ist `public`, damit `AusgabenPersistenz` sie über die Modulgrenze aufrufen kann, und ist damit
technisch auch von jedem anderen Aufrufer innerhalb von `AusgabenDomain`/`AusgabenPersistenz`/der App
erreichbar. Aktuell gibt es keinen fehlerhaften Aufruf – die einzige Verwendung ist
`AusgabeMapping.domaene(_:)` beim Rücklesen einer bereits validiert gespeicherten Zeile, ein
sachlich korrekter Anwendungsfall. Kein Code-Fix, da eine engere Sichtbarkeit (z. B. ein eigenes
`@_spi`- oder Paket-internes Zugriffsniveau) über die SwiftPM-Modulgrenze zwischen `AusgabenDomain`
und `AusgabenPersistenz` hinweg keine einfache, verlässliche Eingrenzung böte, ohne die Zwei-Paket-
Struktur (ADR-010) selbst anzufassen – rein dokumentiertes Risiko, zu beachten bei jeder künftigen
Erweiterung, die `ausBestandsdaten(...)` an einer neuen Stelle aufruft.
