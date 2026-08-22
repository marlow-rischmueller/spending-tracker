# P8-Akzeptanzmatrix: Wiederkehrende UI

- Version: 1.2 (Abschnitt 3.4 – P7-Folgearbeit – vollständig umgesetzt und mit „Umsetzung"-Notizen je
  Punkt versehen; Korrekturrunde gegenüber der ersten Fassung: die zunächst gewählte Koaleszenz-Sperre
  (separates `laufendeTask`/`ausstehendesHeute`) schloss den Fall mehrerer dicht aufeinanderfolgender
  Generationsanforderungen noch nicht vollständig (Benutzerbefund) – ersetzt durch ein strukturelles
  Kettenspitzen-Modell, siehe Punkt 2; Punkt 1.0 → 1.1: drei vom Benutzer verlangte Präzisierungen vor
  Implementierungsbeginn – übersprungene Termine müssen dauerhaft, nicht nur aus der Vorschau entfernt,
  sichtbar bleiben und einen Persistenznachweis über einen erneuten Ladevorgang haben (Entscheidung 13);
  Termine vor `erzeugungAb` müssen als „nicht nacherzeugt" ausgewiesen werden (Entscheidung 14); die
  F-16-Auswahl „vergangene Termine nacherzeugen" braucht vor dem aktivierbaren Bestätigen zusätzlich zur
  reinen Pflichtauswahl eine sichtbare deutsche Wirkungsbeschreibung (Entscheidung 15))
- Status: Abgeschlossen. Implementierung vollständig – Abschnitt 3.4 (P7-Folgearbeit, Commits
  `cda75d9`, `101b309`, `79210f0`, `5aec211`) sowie Abschnitt 3.3 (UI-Bildschirme: Regelübersicht,
  Anlage, Inhalts-/Rhythmusänderung, Einzelausnahme-Routing, Überspringen, Pause/Kündigung,
  `RegelnUITests`) implementiert und getestet. Unabhängiger Opus-Review Runde 1
  (`git diff e2109d0..4e2fa36`): `REVISION_REQUIRED` (B-1 bis B-4, N-1 bis N-8); gebündelt behoben in
  Commit `b8421fc`. Gezielte Nachprüfung Runde 2 (`b8421fc`+`7539bec`): **`APPROVED`**, siehe
  `docs/reviews/p8-review.md`. Sechs neue, nicht-blockierende Punkte (NP-1 bis NP-6) als Folgearbeit
  in Abschnitt 8 vermerkt.
- Basis-Commit: `e2109d0` (P7 vollständig abgeschlossen, `APPROVED`, siehe `docs/reviews/p7-review.md`)
- Bezug: F-11 bis F-16, Produktspezifikation Kapitel 4 „Wiederkehrende Ausgaben verwalten“, UC-03 bis
  UC-06, ADR-005 (insb. §4.3.1 „Oberfläche zeigt die erste Fälligkeit vor dem Bestätigen“, §4.5
  „manuelle Auslösung“), `docs/reviews/p7-akzeptanzmatrix.md` (fachlicher Vertrag, unverändert
  gültig), `docs/reviews/p7-review.md` (dokumentierte P7-Folgearbeit)

Dieses Dokument ist ein **Entwurf zur Prüfung**, kein bereits abgestimmter Beschluss. Anders als P7
liefert P8 keine neue Fachlogik, sondern verdrahtet die bereits vollständig getestete Domäne
(`AusgabenDomain/Wiederholung`, `AppRepositories.wiederholung*`) mit einer Oberfläche. Ein Teil des
Pakets ist dennoch **kein reines UI-Paket**: Auf ausdrücklichen Wunsch des Benutzers schließt P8 vier
in `p7-akzeptanzmatrix.md` §8 dokumentierte, bislang zurückgestellte Punkte verbindlich mit ab
(Abschnitt 3.4) – drei davon mit echten `AusgabenDomain`-/`Ausgaben`-Änderungen, nicht nur UI.

---

## 1. Entscheidungen dieses Entwurfs (zur Prüfung)

1. **Kein neuer Tab.** F-24 nennt fünf Bereiche; eine Regelverwaltung ist keiner davon. Der Einstieg
   erfolgt über `VerwaltungAnsicht` als neuer Abschnitt „Wiederkehrende Regeln“, analog den
   bestehenden Einträgen „Papierkorb“ und „Sicherung“ (`Ausgaben/Verwaltung/VerwaltungAnsicht.swift`
   Zeile 97–111).
2. **Pause, Kündigung und Überspringen ohne neue atomare Domänen-Operation.** Alle drei sind
   Ein-Entitäts-Schreibvorgänge (`WiederholungsSerieRepository.speichern(_:heute:)` mit gesetztem
   `beendetAm` für Kündigung, `WiederholungspauseRepository.speichern(_:heute:)` für Pause/Fortsetzen,
   `WiederholungsVorkommnisRepository.speichern(_:heute:)` für Überspringen). Die UI ruft diese
   Repositories direkt auf – exakt das Muster, das `VerwaltungAnsicht.kategorieAnlegen(...)` bereits
   für Stammdaten verwendet. Eine zusätzliche atomare Mehr-Entitäten-Operation wäre spekulative
   Komplexität (CLAUDE.md §6): Keiner der drei Vorgänge berührt mehr als eine Entität.
3. **Neue, additive Repository-Methode `WiederholungsVorkommnisRepository.vorkommnis(ausgabeID:) async throws -> WiederholungsVorkommnis?`.**
   `Ausgabe` trägt laut P7-Entscheidung 3 bewusst keinen Rückbezug auf ADR-005-Typen. Um beim
   Bearbeiten einer Ausgabe mit `herkunft == .wiederkehrend` das zugehörige Vorkommnis zu finden (für
   F-14, siehe Entscheidung 5), fehlt eine Rückwärtssuche. Rein additiv: neue Protokollmethode, neue
   `SwiftDataSpeicher`-Implementierung (Abfrage über `ausgabeID`), keine Änderung an P7-Verhalten oder
   -Invarianten. Kein Verstoß gegen P7-Entscheidung 9 (keine `loeschen`-Methode) – dies ist eine
   zusätzliche Lesemethode.
4. **Neuer, persistenzfreier Domänentyp `WiederholungsSerieStatus`** (`aktiv`, `pausiert`,
   `gekündigt`) in `AusgabenDomain/Wiederholung/`, berechnet aus `WiederholungsSerie.beendetAm`, den
   Pausen der Serie und `heute` – reine Funktion, keine Persistenz. Begründung: Kapitel 4 der
   Produktspezifikation verlangt „aktive, pausierte und archivierte Regeln getrennt“; diese
   Klassifikation ist Fachlogik (wann genau gilt eine Serie als „pausiert“ – heute innerhalb `[von,
   bis]` einer offenen oder noch nicht beendeten Pause – ist keine reine Anzeigefrage) und gehört
   daher in `AusgabenDomain`, testbar ohne UI, statt als Ad-hoc-Berechnung in einer SwiftUI-View.
   Priorität bei gleichzeitig zutreffenden Zuständen: `gekündigt` vor `pausiert` vor `aktiv`
   (`beendetAm` gesetzt gewinnt immer, unabhängig von einer zusätzlich laufenden Pause).
5. **Einzelausnahme-Routing (F-14) liegt am Aufrufer, nicht in `ErfassungDetailAnsicht`.**
   `ErfassungDetailAnsicht` bleibt unverändert eine reine Formular-View ohne ADR-005-Bezug. Die
   Verzweigung geschieht in `AusgabenListeAnsicht`/`ErfassungAnsicht` an der Stelle, an der aktuell
   unbedingt `AusgabeAktualisierung` aufgerufen wird: Ist `ausgabe.herkunft == .wiederkehrend`, wird
   vor dem Speichern über die neue Repository-Methode (Entscheidung 3) das zugehörige
   `WiederholungsVorkommnis` geladen und `WiederholungsAusnahmeBearbeitung.bearbeiten(ausgabe:
   vorkommnisID:heute:)` statt des bisherigen Aktualisierungspfads aufgerufen. Das Formular selbst
   zeigt zusätzlich einen nicht entfernbaren Hinweis „Diese Ausgabe stammt aus einer wiederkehrenden
   Regel. Die Änderung gilt nur für diesen Termin.“ (Kapitel 4: „Einzelkorrekturen … sind als
   Ausnahme kenntlich“).
6. **Vorschau-Horizont fest 90 Tage.** `WiederholungsVorschau.kommendeTermine(...)` erwartet einen
   `horizont: Kalendertag`. Ein Datums- statt Anzahl-Horizont kann bei einer täglichen Regel bis zu 90
   Einträge liefern – für eine Ein-Personen-App unkritisch (P7-Matrix K14-Referenzgrößenordnung). Eine
   konfigurierbare Horizontlänge ist keine F-11–F-16-Anforderung und bleibt Nicht-Scope.
7. **Terminanker nie als eigenes UI-Feld bei der Anlage.** ADR-005 §4.3 „Beim Anlegen der Serie wird
   der Anker aus dem Startdatum abgeleitet“ ist bereits im Domänenvertrag verankert
   (`WiederholungsRegelAnlage.anlegen(..., anker: nil, ...)` leitet ab). Das Anlage-Formular fragt
   ausschließlich Einheit und Vielfaches ab, nie den Anker selbst. Nur bei einer **ausdrücklichen
   Zeitplanänderung** („Rhythmus ändern“, Entscheidung 8) zeigt die Oberfläche den aus dem Stichtag
   abgeleiteten Anker an und erlaubt ein bewusstes Abweichen (ADR-005 §4.3.1 „Die Person kann ihn
   abweichend setzen“) – mit Pflichtvorschau der resultierenden ersten neuen Fälligkeit vor
   Bestätigung (siehe Invariante 3).
8. **Bestätigungsmuster: inline Wirkungshinweis statt `.confirmationDialog`.** Die bestehende App
   verwendet für den einzigen bereits kritischen Vorgang (`ImportAnsicht`, „vollständig
   wiederherstellen“) keinen nativen Bestätigungsdialog, sondern eine rote Warnzeile plus sichtbare
   Wirkungsübersicht direkt im Formular, bestätigt durch einen eindeutig beschrifteten Button
   („import.fortfahren“). P8 übernimmt dasselbe Muster für Kündigen, Überspringen und
   Zeitplanänderung statt eines neuen `.alert`/`.confirmationDialog`-Idioms einzuführen – konsistent
   mit der einzigen bereits Opus-geprüften kritischen Aktion im Projekt. Konkrete Formulierungen sind
   ein kleines, reversibles UI-Detail und werden während der Implementierung final entschieden
   (CLAUDE.md §13).
9. **Manuelle Auslösung als sichtbare Aktion in der Regelübersicht.** Schließt die in
   `p7-akzeptanzmatrix.md` §3.3 explizit für P8 vorgesehene Lücke: ein Button „Jetzt aktualisieren“
   ruft `WiederholungsErzeugungsLauf.durchfuehren(heute:)` direkt auf (dieselbe geteilte Instanz aus
   `AppRepositories`) und zeigt das Ergebnis knapp an („3 neue Ausgaben erzeugt.“ /
   „Keine neuen Termine fällig.“).
10. **Kündigungsdatum: heute oder zukünftig, keine rückwirkende Kündigung über die UI.** Die Domäne
    erlaubt jedes `Kalendertag` für `beendetAm` (Invariante 9 der P7-Matrix regelt nur die Wirkung).
    Ein rückwirkendes `beendetAm` wäre für die Person schwer vorherzusagen („ab wann genau wurde
    schon nichts mehr erzeugt“). Die UI beschränkt die Datumsauswahl deshalb auf `>= heute` – eine
    reversible, kleine UX-Entscheidung (CLAUDE.md §13), keine Domänenänderung.
11. **Überspringen erfordert Bestätigung.** Anders als Pause (über „Fortsetzen“ jederzeit umkehrbar)
    gibt es für ein übersprungenes Vorkommnis keine Rücknahme (P7-Entscheidung 9: keine
    `loeschen`-Methode). Die UI behandelt Überspringen deshalb wie Kündigen (Entscheidung 8), nicht
    wie eine sofort wirksame, per Rückgängig-Banner umkehrbare Aktion (Muster aus
    `ErfassungAnsicht`/`AusgabenListeAnsicht`).
12. **Vier dokumentierte P7-Restpunkte werden in P8 verbindlich geschlossen, nicht zurückgestellt**
    (Benutzerauftrag, siehe Abschnitt 3.4): der Snapshot-Fall von B-4, die auf `Task.yield()`
    gestützte Nachlauf-Sperre, das unserialisierte Laden in `AusgabenListeAnsicht` (R-2) und das
    bislang unspezifizierte Abbruchverhalten der Laufsperre bei kooperativ abbrechbaren Aufrufern.
    Diese vier Punkte berühren `AusgabenDomain`/`AusgabenPersistenz`, nicht nur `Ausgaben` – P8 ist
    insofern kein reines UI-Paket.
13. **Übersprungene Termine bleiben dauerhaft als sichtbare Ausnahme in der Regelansicht, unabhängig
    von der 90-Tage-Vorschau (Korrektur gegenüber Version 1.0).** Kapitel 4/F-15 verlangt „bleiben als
    sichtbare übersprungene Ausnahme erhalten" – nicht nur „verschwinden aus der Vorschau". Ein
    übersprungener Termin, dessen Fälligkeitsdatum durch den Zeitablauf aus dem 90-Tage-Vorschaufenster
    fällt oder sogar in die Vergangenheit rückt, bleibt trotzdem sichtbar. `RegelDetailAnsicht` lädt
    dafür **alle** Vorkommnisse der Serie über `WiederholungsVorkommnisRepository.vorkommnisse(serieID:)`
    (nicht nur die zukunftsbezogene `WiederholungsVorschau.kommendeTermine(...)`-Berechnung) und zeigt
    `status == .uebersprungen`-Einträge in einem eigenen, immer aus der Persistenz neu geladenen
    Abschnitt „Übersprungene Termine" – unabhängig davon, ob deren Datum noch in der Vorschau läge.
    Kein neuer Domänentyp nötig: `vorkommnisse(serieID:)` existiert bereits seit P7 und liefert
    ohnehin alle Status.
14. **Termine vor `erzeugungAb` werden in der Regelansicht als „nicht nacherzeugt" ausgewiesen
    (Korrektur gegenüber Version 1.0).** ADR-005 §4.2 fordert das ausdrücklich, damit eine bei „nur ab
    heute erzeugen" bewusst getroffene Lücke nicht wie eine vergessene oder fehlerhafte Erzeugung
    aussieht. Da P7 diese übergangenen Termine bewusst **nicht** materialisiert (Begründung ADR-005 §5
    „Zu 4.2": tausende Datensätze bei einer alten täglichen Regel), existiert dafür keine Persistenz –
    die Liste muss aus dem Zeitplan der ersten (frühesten) Regelversion heraus rein rechnerisch
    ermittelt werden. Neue, dünne Domänenfunktion (Abschnitt 3.1): Sie ruft dieselbe
    `WiederholungsFaelligkeitsberechnung.faelligeTermine(...)` mit einer synthetischen Kopie der Serie
    auf, deren `erzeugungAb` auf `wirksamAb` der frühesten Version gesetzt ist, und begrenzt `bis` auf
    `serie.erzeugungAb.plus(tage: -1)` – identische Terminlogik wie die reale Erzeugung, nur mit
    vertauschter Grenze, kein eigener Kalenderalgorithmus.
15. **Die F-16-Auswahl „vergangene Termine nacherzeugen" zeigt zusätzlich zur reinen Auswahlpflicht
    (Entscheidung 6/Invariante 6) eine sichtbare deutsche Wirkungsbeschreibung je Option, bevor
    „Speichern" aktivierbar ist (Korrektur gegenüber Version 1.0).** Eine reine Radio-Auswahl ohne
    Erklärtext macht die Tragweite nicht klar – „vergangene Termine nacherzeugen" kann bei einer alten
    täglichen Regel hunderte Ausgaben rückwirkend anlegen. Je Option ein kurzer, für sich verständlicher
    Satz, sichtbar direkt neben/unter der Option (nicht erst nach einem weiteren Tap): z. B. „Es werden
    nur Termine ab heute erzeugt. Termine zwischen Startdatum und heute gelten als nicht nacherzeugt."
    bzw. „Alle fälligen Termine seit dem Startdatum werden jetzt als bereits bezahlte Ausgaben
    angelegt." Genauer Wortlaut ist ein kleines, reversibles UI-Detail (CLAUDE.md §13); verbindlich ist
    nur, dass der Text sichtbar ist, bevor „Speichern" aktivierbar wird (Invariante 10).

---

## 2. Ziel

- Alle sechs F-15/F-16-Vorgänge (Anlegen, Bearbeiten ab Stichtag – Inhalt, Bearbeiten ab Stichtag –
  Zeitplan, Einzelausnahme, Überspringen, Pause/Fortsetzen, Kündigen – siehe unten „sieben“) sind ohne
  Umweg über Tests oder Repository-Aufrufe direkt aus der iPhone-Oberfläche erreichbar.
- Die Regelübersicht zeigt aktive, pausierte und gekündigte Regeln getrennt (Kapitel 4).
- Kritische, schwer rückgängig zu machende Aktionen (Kündigen, Überspringen, Zeitplanänderung) erklären
  ihre Wirkung in verständlichem Deutsch, bevor sie ausgeführt werden (Kapitel 4, NFR „Bedienung“).
- Die vier in Abschnitt 1.12 genannten P7-Restpunkte sind behoben bzw. strukturell robust gemacht und
  in `p7-akzeptanzmatrix.md` §8 als geschlossen nachgetragen.

**Sieben UI-Vorgänge im Detail** (F-11 bis F-16 vollständig über die Oberfläche):

1. Regel anlegen, `startdatum >= heute` (kein F-16-Dialog nötig).
2. Regel anlegen, `startdatum < heute` (F-16-Pflichtauswahl: „nur ab heute“ vs. „vergangene Termine
   nacherzeugen“).
3. Regel ab Stichtag inhaltlich ändern (Betrag/Kategorie/Unterkategorie/Händler/Zahlungsquelle/Notiz;
   Zeitplan bleibt unverändert).
4. Regel ab Stichtag im Rhythmus ändern (Intervall/Anker; Pflichtvorschau der ersten neuen Fälligkeit).
5. Einzelinstanz bearbeiten (dauerhafte Ausnahme, F-14).
6. Einzelnen künftigen (noch nicht erzeugten) Termin überspringen (F-15).
7. Regel pausieren, fortsetzen, kündigen (F-15).

## 3. Scope

### 3.1 Domäne (`AusgabenDomain/Wiederholung/`) – kleine, additive Ergänzungen

- `WiederholungsSerieStatus.swift` (Entscheidung 4): `enum WiederholungsSerieStatus { case aktiv,
  pausiert, gekuendigt }` plus `static func ermitteln(serie:, pausen:, heute:) ->
  WiederholungsSerieStatus`. Reine Funktion, keine Metadaten, kein `EntitaetMitMetadaten`.
- `WiederholungsVorkommnisRepository` (Entscheidung 3): neue Protokollmethode `vorkommnis(ausgabeID:
  UUID) async throws -> WiederholungsVorkommnis?`.
- `WiederholungsNichtNacherzeugt.swift` (Entscheidung 14): `enum WiederholungsNichtNacherzeugt { static
  func ermitteln(serie:, versionen:, pausen:) -> [Kalendertag] }` – dünner Aufrufer wie
  `WiederholungsVorschau`, keine eigene Terminlogik. Liefert die Termine in `[fruehesteVersion.wirksamAb,
  serie.erzeugungAb)`, die ohne die F-16-Entscheidung „nur ab heute" fällig gewesen wären. Leere Liste,
  wenn `serie.erzeugungAb == fruehesteVersion.wirksamAb` (F-16 nicht gewählt bzw. `startdatum >= heute`
  bzw. „vergangene Termine nacherzeugen" gewählt).

### 3.2 Persistenz (`AusgabenPersistenz`)

- `SwiftDataSpeicher`-Implementierung von `vorkommnis(ausgabeID:)`: Abfrage über `SDWiederholungsVorkommnis.ausgabeID`
  (bereits ein flaches Attribut, `SchemaV5`, kein Migrationsbedarf – rein lesende Ergänzung einer
  bestehenden Tabelle, kein neues Schema).

### 3.3 UI (`Ausgaben`-App-Target)

Neuer Ordner `Ausgaben/Regeln/` (Namensmuster wie `Verwaltung`, `Erfassung`, `Papierkorb`,
`Sicherung`). Grobe Bildschirmaufteilung – Details (genaue Dateizuschnitte, Wiederverwendung von
Formularbausteinen aus `ErfassungDetailAnsicht` für die Vorlagenfelder) sind Implementierungsdetail
und werden beim Bauen entschieden (CLAUDE.md §13):

| Bildschirm | Zweck | Betroffene F-Nummern |
|---|---|---|
| `RegelnAnsicht` | Liste aktiv/pausiert/gekündigt getrennt (`WiederholungsSerieStatus`), „Neue Regel“, „Jetzt aktualisieren“ (Entscheidung 9). | F-15 (Übersicht), Kapitel 4 |
| `RegelAnlageAnsicht` | Vorlagenfelder + Startdatum + Intervall (kein Anker-Feld, Entscheidung 7); bei `startdatum < heute` erzwungene F-16-Auswahl **mit sichtbarer Wirkungsbeschreibung je Option** (Entscheidung 15), bevor gespeichert werden kann. | F-11, F-13, F-16 |
| `RegelDetailAnsicht` | Aktuelle Vorlage, Zeitplan, Status, Vorschauliste kommender Termine (90 Tage, Entscheidung 6) mit „Überspringen“ je Zeile; **dauerhafter Abschnitt „Übersprungene Termine“** aus `vorkommnisse(serieID:)`, unabhängig vom 90-Tage-Fenster (Entscheidung 13); **dauerhafter Abschnitt „Nicht nacherzeugte Termine“** aus `WiederholungsNichtNacherzeugt.ermitteln(...)`, nur sichtbar wenn nicht leer (Entscheidung 14); Einstieg in Inhalts-/Rhythmusänderung, Pause/Fortsetzen, Kündigen. | F-12, F-15, F-16, Kapitel 4, ADR-005 §4.2 |
| `RegelInhaltAendernAnsicht` | Wie `RegelAnlageAnsicht`, aber ohne Intervall/Anker-Felder, mit Stichtag-Auswahl (`> aktuelle wirksamAb`). | F-14 (Regelebene), UC-05 |
| `RegelRhythmusAendernAnsicht` | Stichtag, Intervall/Einheit, abgeleiteter Anker mit optionalem Override (Entscheidung 7), **Pflichtvorschau der ersten neuen Fälligkeit vor dem Bestätigen-Button** (ADR-005 §4.3.1, Invariante 3). | F-14, UC-05 |
| `RegelPauseAnsicht` (oder Abschnitt in `RegelDetailAnsicht`) | Von/Bis setzen (offen möglich), Pausenhistorie der Serie, „Fortsetzen“ für eine aktuell offene Pause. | F-15 |
| Kündigen-Abschnitt in `RegelDetailAnsicht` | Datumsauswahl `>= heute` (Entscheidung 10), inline Warnhinweis (Entscheidung 8, 11), „Kündigen“-Button. | F-15 |

**Einstieg:** `VerwaltungAnsicht` erhält einen neuen `Section`-Eintrag „Wiederkehrende Regeln“
(Entscheidung 1), analog Papierkorb/Sicherung.

**Einzelausnahme-Routing (Entscheidung 5):** Änderung an `AusgabenListeAnsicht.swift` (Zeile ~119) und
`ErfassungAnsicht.swift`: der `onGespeichert`/Speicher-Callback von `ErfassungDetailAnsicht` verzweigt
vor dem eigentlichen Schreibvorgang auf `ausgabe.herkunft`.

**Alle neu ins UI rufenden Aktionen starten einen eigenständigen `Task { }` aus einer Button-Aktion**,
nie einen `.task`-Modifier, der an die View-Lebensdauer gebunden ist – identisch zum bestehenden
Muster in `ImportAnsicht`/`VerwaltungAnsicht`/`ErfassungDetailAnsicht` (relevant für Punkt 3.4.4).

**Neue deutsche Lokalisierungseinträge** in `Localizable.xcstrings` für alle neuen Bildschirme,
Fehlermeldungen und Bestätigungstexte (CLAUDE.md §2).

### 3.4 P7-Folgearbeit, verbindlich in P8 (Benutzerauftrag, Entscheidung 12)

Alle vier Punkte sind in `docs/reviews/p7-akzeptanzmatrix.md` §8 im Detail hergeleitet; hier nur die
für P8 verbindliche Zielbeschreibung.

**1. Snapshot-Fall bei Regeländerung** (`WiederholungsRegelverwaltung.serieAnlegen`/`regelAendern`
liefert `neueAusgaben` fälschlich leer, wenn ein bereits laufender automatischer Lauf mit
**demselben** `heute` die soeben committete Serie/Version noch nicht sah).

- **Zielverhalten:** `WiederholungsErzeugungsLauf` führt statt eines reinen `heute`-Vergleichs einen
  monoton steigenden Schreib-Generationszähler. Skizze (Implementierungsdetail, nicht bindend):
  ```swift
  actor WiederholungsErzeugungsLauf {
      private var gestarteteGeneration = 0
      private var laufenderTask: Task<WiederholungsErzeugungsErgebnis, Error>?
      private var laufendeGeneration = 0

      // Von WiederholungsRegelAnlage/-Aenderung NACH dem eigenen Schreibvorgang aufgerufen, VOR
      // durchfuehren(heute:) – erhöht den Zähler synchron, ohne Suspendierungspunkt.
      func neueGenerationAnfordern() -> Int { gestarteteGeneration += 1; return gestarteteGeneration }

      // mindestensGeneration: von neueGenerationAnfordern() zurückgegebener Wert. Ein Aufruf hängt
      // sich nur an einen laufenden Task an, dessen Start-Generation >= mindestensGeneration ist;
      // sonst wird (nach Abwarten des alten Laufs, analog dem bestehenden Nachlauf-Mechanismus für
      // ein späteres `heute`) ein neuer Lauf erzwungen.
      func durchfuehren(heute: Kalendertag, mindestensGeneration: Int = 0) async throws -> WiederholungsErzeugungsErgebnis
  }
  ```
- **Pflichtkriterium:** `serieAnlegen`/`regelAendern` fordern vor dem Aufruf von `durchfuehren(...)`
  ihre eigene Generation an und übergeben sie; `neueAusgaben` weist die durch die Änderung fällig
  gewordenen Termine auch dann korrekt aus, wenn zum Zeitpunkt des Commits bereits ein Lauf mit
  identischem `heute` läuft, dessen Snapshot vor dem Commit gezogen wurde.
- **Nicht-Ziel:** Kein Umbau des bereits als korrekt geprüften `heute`-Nachlauf-Mechanismus (Runde 3)
  – beide Mechanismen bestehen nebeneinander (später `heute` **oder** höhere Generation erzwingt einen
  Nachlauf).
- **Umsetzung (weicht vom obigen Skizzen-Ansatz ab, erfüllt aber dasselbe Pflichtkriterium):**
  `generationNachSchreibenErmitteln()` liest `naechsteSegmentKennung`; `durchfuehren(heute:
  mindestensGeneration:)` erzwingt bei unzureichender Kettenspitze ein neu verkettetes Segment
  (Commits `cda75d9`, `79210f0`). Eine erste Fassung mit separatem `laufendeTask`/`ausstehendesHeute`
  ließ bei mehreren dicht aufeinanderfolgenden Anforderungen einen Aufrufer an ein zu schwach
  besetztes Zwischensegment anhängen (Benutzerbefund vor der P8-UI-Phase); das seit `79210f0`
  eingesetzte Kettenspitzen-Modell (siehe Punkt 2) schließt das strukturell. Deterministischer
  Actor-Test `testHoehereGenerationErzwingtNachlaufBeiGleichemHeute` sowie – für den
  Mehrfachänderungsfall – `testMehrereAufeinanderfolgendeGenerationenVerkettenJeEigenesSegment`
  (Commit `5aec211`, über einen `@testable`-Testhaken statt `Task.yield()`).

**2. Strukturelle Nachlauf-Sperre statt `Task.yield()`.**

- **Zielverhalten:** Der in Runde 3 gefundene Livelock-Schutz stützt sich aktuell auf übliches, nicht
  zugesichertes Executor-Verhalten. Ersetzen durch Task-Verkettung: Der Vorgänger-`await` wandert in
  den Rumpf der neu erzeugten `Task { }` selbst (statt davor im Aktor-Rumpf zu stehen), sodass
  Prüfung und Registrierung des Nachlaufs synchron und schleifenfrei bleiben – ohne ein zusätzliches
  `Task.yield()`.
- **Pflichtkriterium:** Der bestehende Actor-Test `testSpaeteresHeuteWaehrendLaufendemAufrufErzwingtNachlauf`
  (`WiederholungsErzeugungsLaufTests.swift`) bleibt grün, ohne dass `Task.yield()` mehr im
  Produktivcode vorkommt; über mindestens fünf Wiederholungen ohne Flake (gleiches Nachweisniveau wie
  Runde 3).
- **Umsetzung:** `WiederholungsErzeugungsLauf` verwaltet eine echte Kettenspitze
  (`kettenspitze`/`spitzenHeute`/`spitzenKennung`); jeder unzureichende Aufrufer verkettet synchron
  genau ein eigenes Segment an die dann aktuelle Spitze, statt an ein bereits „verkettet markiertes"
  Zwischensegment anzuhängen. Jedes Segment räumt seinen Zustand innerhalb des eigenen Task-Rumpfs
  auf (kein an eine Aufrufer-Stackframe gebundenes `defer` mehr). Kein `Task.yield()` mehr im
  Produktivcode; alle acht Lauf-Tests fünffach ohne Flake, zusätzlich der reale
  `WiederholungErzeugungAppStartUITests`-Simulatorlauf grün (Commits `cda75d9`, `79210f0`, `5aec211`).

**3. Serialisiertes Laden in `AusgabenListeAnsicht` (R-2).**

- **Zielverhalten:** `laden()` hält eine hochzählende Ladegeneration (oder einen gehaltenen,
  ersetzbaren Task-Handle); ein älterer, noch laufender Durchlauf darf die Zuweisungen eines
  zwischenzeitlich gestarteten neueren Durchlaufs nicht mehr überschreiben.
- **Pflichtkriterium:** Ein neuer, deterministischer Test (Ebene 3 oder ein gezielter Unit-Test der
  Ladefunktion, falls dafür extrahierbar) belegt: `.task`-Auslösung und
  `.onReceive(wiederholungsErzeugungAbgeschlossen)`-Auslösung dicht hintereinander lassen immer den
  **zuletzt gestarteten** Durchlauf gewinnen, nie den älteren.
- **Umsetzung:** Statt eines rohen `@State`-Zählers ein eigenständiger, unabhängig getesteter Typ
  `Ladekoordinator` (`Ausgaben/Infrastruktur/Ladekoordinator.swift`); `laden()` prüft
  `istAktuell()` vor jedem Schreiben in `@State`. Vier deterministische Unit-Tests
  (`LadekoordinatorTests`, erste echte Tests im zuvor leeren `AusgabenTests`-Target) belegen die
  Eigenschaft unabhängig von der tatsächlichen Abschlussreihenfolge zweier überlappender Durchläufe
  (Commit `79210f0`).

**4. Cancellation-Verhalten für UI-Tasks.**

- **Zielverhalten:** Dokumentiertes, getestetes Verhalten für den Fall, dass ein Aufrufer von
  `WiederholungsErzeugungsLauf.durchfuehren(...)` selbst kooperativ abgebrochen wird, während er auf
  `await neuerTask.value` wartet (z. B. eine `.task`-gebundene Ladeoperation, die abbricht, während im
  Hintergrund noch ein Erzeugungslauf läuft). Kernkriterium: Ein Abbruch des *wartenden* Aufrufers darf
  weder die Sperre vorzeitig räumen noch den tatsächlich laufenden Laufkörper unterbrechen – die
  Domänenregel „läuft bis zum Abschluss durch“ bleibt für den Laufkörper selbst unabhängig davon
  gültig, ob ein bestimmter Warter noch zuhört.
- **Ergänzend (Entscheidung 3.3):** Kein P8-UI-Aufrufer von `WiederholungsRegelverwaltung`/
  `WiederholungsErzeugungsLauf` hängt an einem `.task`-Modifier; alle laufen als eigenständige, per
  Button gestartete `Task { }`. Das entschärft das Risiko strukturell, ersetzt aber nicht den unten
  geforderten Nachweis für den Actor selbst.
- **Pflichtkriterium:** Ein neuer Actor-Test simuliert die Abbruchsituation (der wartende Aufrufer wird
  über `task.cancel()` abgebrochen, während der Fake-Laufkörper noch aktiv ist) und belegt: der
  Laufkörper läuft nachweislich bis zum Ende durch (Aufrufzähler/Abschlusssignal), `laufenderTask` wird
  erst nach echtem Abschluss zurückgesetzt, ein späterer unabhängiger Aufruf sieht keinen
  „hängengebliebenen" Zustand.
- **Umsetzung:** `testAbbruchDesWartersUnterbrichtLaufkoerperNichtUndRaeumtSperreNichtVorzeitig`
  belegt genau das (Commit `cda75d9`); die Ergänzung „kein P8-UI-Aufrufer über `.task`" bleibt als
  Invariante 8 (Abschnitt 5) verbindlich für die noch ausstehenden UI-Bildschirme.

## 4. Nicht-Scope

- P9 (Auswertungen, Suche, „wiederkehrend gegenüber unregelmäßig“-Filter in der UI).
- P10 (Geräte-/App-Sperre).
- CloudKit/P13.
- Spätere Änderung von `erzeugungAb` nach Anlage; Reaktivierung einer gekündigten Serie (P7-Matrix
  Entscheidungen 5/6 – gelten unverändert für P8; keine neue Fachfunktion dafür).
- Konfigurierbarer Vorschau-Horizont (Entscheidung 6).
- Zusätzliche Intervallformen jenseits Tage/Wochen/Monate/Jahre (ADR-005 §7).
- Jede neue Fachlogik außerhalb der vier in Abschnitt 3.4 genannten, bereits in P7 identifizierten
  Punkte. Kein neues Opus-Gesamtreview für P7 – die vier Punkte sind gezielte Nachbesserungen eines
  bereits `APPROVED` geprüften Pakets, kein Anlass, P7 als Ganzes erneut zu bewerten.
- Kein Produktivcode in diesem Schritt – dieses Dokument und der zugehörige Implementierungsplan sind
  das einzige Ergebnis dieser Runde.

## 5. Datenintegritäts- und UX-Invarianten (Pflicht)

1. `WiederholungsSerieStatus.ermitteln(...)` liefert `gekuendigt`, sobald `serie.beendetAm != nil`,
   unabhängig von einer zusätzlich laufenden Pause (Entscheidung 4).
2. `WiederholungsSerieStatus.ermitteln(...)` liefert `pausiert` genau dann, wenn `serie.beendetAm ==
   nil` und mindestens eine Pause der Serie `heute` abdeckt (`pause.von <= heute &&
   (pause.bis == nil || pause.bis >= heute)`) – exakt dieselbe Abdeckungsregel wie
   `WiederholungsFaelligkeitsberechnung` bereits für die Erzeugung verwendet (keine zweite,
   abweichende Definition von „pausiert“).
3. Eine Zeitplanänderung (`RegelRhythmusAendernAnsicht`) zeigt vor dem aktivierbaren
   Bestätigen-Button verbindlich die berechnete erste neue Fälligkeit an (ADR-005 §4.3.1) – der
   Bestätigen-Button ist deaktiviert, bis diese Berechnung sichtbar vorliegt.
4. Das Bearbeiten einer Ausgabe mit `herkunft == .wiederkehrend` ruft ausschließlich
   `WiederholungsAusnahmeBearbeitung.bearbeiten(...)`, nie den regulären
   `AusgabeAktualisierung`-Pfad – unabhängig davon, über welchen Bildschirm (Ausgabenliste,
   Regel-Detail-Vorschau ist hiervon nicht betroffen, da Vorschau-Termine keine Ausgabe sind) die
   Bearbeitung angestoßen wurde.
5. Überspringen eines Vorschau-Termins erzeugt ausschließlich ein `WiederholungsVorkommnis(status:
   .uebersprungen, ausgabeID: nil, ...)` – nie eine `Ausgabe`.
6. Die F-16-Auswahl ist beim Anlegen mit `startdatum < heute` ohne Vorbelegung (kein stillschweigender
   Standardwert) – identisch zur bereits in P7 durchgesetzten Domänenregel
   (`nacherzeugungswahlErforderlich`), jetzt zusätzlich in der UI selbst erzwungen (Button erst
   aktiv nach expliziter Auswahl).
7. Kein UI-Pfad kann `WiederholungsSerieRepository.speichern(...)` mit einem `beendetAm < heute`
   aufrufen (Entscheidung 10) – durchgesetzt über die Wertebereichsgrenze des Datumsfelds, nicht nur
   durch Konvention.
8. Jeder P8-Aufrufer von `WiederholungsRegelverwaltung`/`WiederholungsErzeugungsLauf` läuft als
   eigenständiger `Task { }` aus einer Button-Aktion, nie als `.task`-Modifier (Entscheidung 3.3,
   Abschnitt 3.4 Punkt 4).
9. Punkt 3.4.1–3.4.4 verändern kein bereits von P7 geprüftes, unverändert bleibendes Verhalten
   (insbesondere Invarianten 1–15 der P7-Matrix bleiben vollständig gültig) – neue Tests ergänzen,
   ersetzen aber keinen bestehenden P7-Test ohne dokumentierten Grund.
10. Der „Speichern"-Button in `RegelAnlageAnsicht` ist bei `startdatum < heute` erst aktivierbar, wenn
    **sowohl** eine F-16-Option gewählt **als auch** deren Wirkungsbeschreibung sichtbar dargestellt
    ist (Entscheidung 15) – reine Auswahl ohne sichtbaren Erklärtext reicht nicht.
11. Ein übersprungenes `WiederholungsVorkommnis` erscheint in `RegelDetailAnsicht` nach einem
    vollständigen View-Neuaufbau (View verlassen und erneut geöffnet, oder App-Neustart bei
    dateibasierter Persistenz) unverändert im Abschnitt „Übersprungene Termine" – der Abschnitt wird
    aus `vorkommnisse(serieID:)` neu geladen, nicht aus einem lokalen `@State`, das den Skip-Vorgang
    nur clientseitig markiert (Entscheidung 13).
12. `WiederholungsNichtNacherzeugt.ermitteln(...)` liefert für eine mit `startdatum >= heute` oder mit
    „vergangene Termine nacherzeugen" angelegte Serie stets eine leere Liste (Entscheidung 14) – der
    Abschnitt „Nicht nacherzeugte Termine" ist in diesen Fällen unsichtbar, nicht leer sichtbar.

## 6. Fehlerfälle (Pflicht)

- Anlegen mit `startdatum < heute` ohne getroffene F-16-Auswahl → Speichern-Button bleibt deaktiviert,
  kein Aufruf von `WiederholungsRegelAnlage.anlegen(...)` (UI-seitige Vorprüfung; der bereits
  bestehende Domänenfehler `nacherzeugungswahlErforderlich` bleibt als zweite Verteidigungslinie
  bestehen).
- Regeländerung mit `stichtag <= aktuelle wirksamAb` → deutsche Fehlermeldung im Formular (analog dem
  bestehenden `fehler.stammdaten.titel`-Alert-Muster), kein Speichervorgang.
- `WiederholungsAusnahmeBearbeitung.bearbeiten(...)` scheitert (z. B. `vorkommnisNichtGefunden`, falls
  die Rückwärtssuche aus Entscheidung 3 aus einem Datenrennen kein Ergebnis liefert) → deutsche
  Fehlermeldung, Formular bleibt offen, keine Ausgabe verändert.
- Kündigen/Pausieren/Fortsetzen mit einem durch einen zwischenzeitlichen Fremdzugriff bereits
  veränderten Serienstand (z. B. Revisionskonflikt) → deutsche Fehlermeldung, kein stiller
  Teil-Erfolg.
- „Jetzt aktualisieren“ (Entscheidung 9) schlägt fehl (z. B. injizierter Speicherfehler) → deutsche
  Fehlermeldung statt eines stillen No-ops; App bleibt bedienbar (kein blockierender Zustand, analog
  NFR „Zuverlässigkeit“).
- Cancellation-Testfall aus Abschnitt 3.4 Punkt 4: ein abgebrochener Warter erhält
  `CancellationError` oder das reguläre Ergebnis (je nach Cancellation-Zeitpunkt), löst aber nie einen
  Absturz oder einen dauerhaft blockierten `laufenderTask` aus.

## 7. Pflicht-Tests (Übersicht)

### Ebene 1 – `AusgabenDomainTests/Wiederholung/`

- `WiederholungsSerieStatusTests`: aktiv ohne jede Pause/Kündigung; pausiert bei offener Pause
  (`bis == nil`); pausiert bei `heute` exakt auf `von`/`bis`-Grenze; nicht mehr pausiert am Tag nach
  `bis`; gekündigt hat Vorrang vor einer gleichzeitig aktiven Pause; mehrere historische, nicht mehr
  greifende Pausen ergeben `aktiv`.
- `WiederholungsNichtNacherzeugtTests` (Entscheidung 14): `.nurAbHeute` mit `startdatum` Monate vor
  `heute` liefert exakt die zwischen `startdatum` und `erzeugungAb` fälligen Termine (Regressionstest
  gegen doppelte Zählung mit der realen Erzeugung: dieselbe Terminmenge, die
  `WiederholungsFaelligkeitsberechnung` für dieselbe Serie mit `erzeugungAb = startdatum` liefern würde,
  minus alles `>= erzeugungAb`); `startdatum >= heute` liefert leere Liste; „vergangene Termine
  nacherzeugen" (`erzeugungAb == startdatum`) liefert leere Liste; ein zwischenzeitlicher
  Zeitplanwechsel vor `erzeugungAb` wird korrekt berücksichtigt (Epochen-Algorithmus identisch zur
  realen Erzeugung); Pausen vor `erzeugungAb` unterdrücken auch hier die entsprechenden Termine (keine
  doppelte, widersprüchliche Aussage „nicht nacherzeugt" **und** „pausiert" für denselben Termin – die
  Pause hat Vorrang, der Termin erscheint nur im Pausen-Kontext, falls beide Ansichten kombiniert
  werden).
- `WiederholungsErzeugungsLaufTests` (erweitert, Abschnitt 3.4):
  `testGenerationErzwingtNachlaufBeiGleichemHeute` (Punkt 1) – ein Aufruf mit niedrigerer angeforderter
  Generation hängt sich an, ein Aufruf mit einer Generation über der des laufenden/zuletzt
  gestarteten Laufs erzwingt einen Nachlauf, auch bei identischem `heute`;
  `testNachlaufOhneTaskYield` (Punkt 2) – bestehender Nachlauftest bleibt grün, zusätzliche Prüfung,
  dass kein `Task.yield()` mehr im Pfad steht (z. B. über Codeinspektion/Kommentarpflicht oder einen
  Timing-unabhängigen Nachweis der Task-Verkettung); `testAbbruchDesWartersUnterbrichtLaufkoerperNicht`
  (Punkt 4) – wie oben beschrieben, mit `task.cancel()` auf dem wartenden Aufrufer.

### Ebene 2 – `AusgabenPersistenzTests`

- `WiederholungsVorkommnisRepositoryPersistenzTests` (erweitert): `vorkommnis(ausgabeID:)` findet das
  korrekte Vorkommnis, liefert `nil` für eine unbekannte oder manuell erfasste `ausgabeID`, liefert
  auch nach mehreren Vorkommnissen derselben Serie das richtige.
- `AusgabenListeAnsicht`-Ladeserialisierung (Punkt 3): sofern sinnvoll aus der View extrahierbar, ein
  gezielter Test der Ladegenerationslogik; andernfalls Nachweis über Ebene 3 (siehe unten).

### Ebene 3 – `AusgabenUITests`

Neue Datei `RegelnUITests.swift`, mindestens ein Test je der sieben Vorgänge aus Abschnitt 2:

- `testRegelAnlegenAbHeuteErzeugtKeineSofortigeAusgabe` (Vorgang 1).
- `testRegelAnlegenMitVergangenemStartdatumErzwingtF16Auswahl` (Vorgang 2) – „Speichern“ bleibt bis
  zur expliziten Auswahl deaktiviert; `nurAbHeute` und `vergangeneTermineNacherzeugen` je einmal
  durchgespielt mit sichtbar unterschiedlichem Ergebnis in der Ausgabenliste.
- `testF16AuswahlZeigtWirkungsbeschreibungVorBestaetigung` (Vorgang 2, Entscheidung 15) – prüft für
  **beide** Optionen einzeln: die zugehörige deutsche Wirkungsbeschreibung ist sichtbar, sobald die
  Option gewählt wird, und „Speichern" bleibt deaktiviert, solange keine Option gewählt ist – reine
  Auswahl ohne sichtbaren Text genügt nicht (Invariante 10).
- `testNichtNacherzeugteTermineWerdenInRegelDetailAusgewiesen` (Entscheidung 14) – legt eine Regel mit
  `startdatum` mehrere Monate vor `heute` und `.nurAbHeute` an, öffnet `RegelDetailAnsicht` und prüft,
  dass der Abschnitt „Nicht nacherzeugte Termine" die erwarteten Termine zwischen Startdatum und
  `erzeugungAb` zeigt; eine zweite, mit `.vergangeneTermineNacherzeugen` angelegte Regel zeigt diesen
  Abschnitt gar nicht (Invariante 12).
- `testUebersprungenerTerminBleibtNachErneutemLadenSichtbar` (Vorgang 6, Entscheidung 13,
  **Persistenznachweis**) – überspringt einen künftigen Termin, verlässt `RegelDetailAnsicht` und öffnet
  sie erneut (nicht nur Zustand im Speicher behalten): der Termin erscheint weiterhin im Abschnitt
  „Übersprungene Termine". Ergänzend, sofern im UI-Testrahmen praktikabel: App über
  `terminate()`/Neustart mit demselben dateibasierten Store neu starten und erneut prüfen, dass der
  übersprungene Termin weiterhin sichtbar ist (echter Persistenznachweis über einen Prozessneustart,
  nicht nur In-Memory-Zustand).
- `testRegelInhaltAbStichtagAendernLaesstFaelligkeitsdatenUnveraendert` (Vorgang 3) – Regressionstest
  gegen die stille Ankerverschiebung (K3), diesmal end-to-end über die UI.
- `testRegelRhythmusAendernZeigtErsteNeueFaelligkeitVorBestaetigung` (Vorgang 4) – Vorschauwert vor dem
  Bestätigen sichtbar, „Bestätigen“ bis dahin deaktiviert (Invariante 3).
- `testEinzelinstanzBearbeitenBleibtAusnahmeOhneRegelAenderung` (Vorgang 5) – bearbeitet eine erzeugte
  Instanz, prüft danach, dass ein weiterer Erzeugungslauf sie nicht erneut/anders erzeugt.
- `testKuenftigenTerminUeberspringenEntferntIhnAusVorschau` (Vorgang 6) – übersprungener Termin
  erscheint danach nicht mehr in der Vorschauliste, auch nach erneutem Laden.
- `testRegelPausierenUndFortsetzenUnterdrueckNurDenPausiertenZeitraum` (Vorgang 7, Pause).
- `testRegelKuendigenStopptZukuenftigeTermine` (Vorgang 7, Kündigung) – gekündigte Regel erscheint in
  der Übersicht getrennt von aktiv/pausiert.
- `testUebersichtTrenntAktivPausiertGekuendigt` – alle drei Zustände gleichzeitig sichtbar korrekt
  gruppiert.
- `testJetztAktualisierenZeigtErgebnis` (Entscheidung 9).

Für Vorgänge, die eine bereits fällige/erzeugte Instanz voraussetzen (5, 6 teilweise), kann der
bestehende `UI_TESTS_WIEDERHOLUNG_FAELLIGE_SERIE`-Seed-Mechanismus (P7, Entscheidung 12) wiederverwendet
werden, statt eine neue Regel live über mehrere App-Starts hinweg reifen zu lassen.

## 8. Nach P8 offen (voraussichtlich)

- Spätere Änderung von `erzeugungAb`, Reaktivierung gekündigter Serien (unverändert P7-Entscheidungen
  5/6, weiterhin zurückgestellt, siehe Nicht-Scope).
- Konfigurierbarer Vorschau-Horizont, falls sich in der Praxis 90 Tage als zu kurz/lang erweisen.
- Alles, was aus dem bereits abgeschlossenen P7-Review als P8-Folgearbeit *außerhalb* der vier in
  Abschnitt 3.4 genannten Punkte vermerkt wurde, ist mit diesem Dokument bereits vollständig
  berücksichtigt – es gibt keine zusätzlichen offenen P7-Punkte.

### Aus der gezielten Nachprüfung (Runde 2, `APPROVED`) – keiner blockierend, siehe `docs/reviews/p8-review.md`

- **NP-1:** Drei neue hartkodierte deutsche Fehlertexte in `RegelDetailAnsicht.swift` (Guards aus
  B-1/B-3/N-5), im selben Commit wie die N-6-Bereinigung entstanden – widerspricht der gerade erst
  durchgesetzten Konvention. Drei Localizable.xcstrings-Schlüssel nachziehen.
- **NP-2:** `fortsetzenAb` wird beim Öffnen des Fortsetzen-Formulars nicht auf die (ggf. erst durch
  eine künftig beginnende Pause verschobene) Untergrenze nachgezogen – derselbe UX-Mangel, den N-2 an
  den Stichtag-Pickern behoben hat, an neuer Stelle.
- **NP-3:** `try?` in `VorlagenFelderAbschnitte.swift`s neuem `.onChange` verschluckt einen
  Ladefehler beim Unterkategorien-Nachladen, statt ihn wie im übrigen Formular über
  `fehlermeldung` anzuzeigen (widerspricht dem eigenen Doc-Kommentar wenige Zeilen darunter).
- **NP-4:** `docs/testing/README.md`s Beschreibung von
  `testPausierenGefolgtVonFortsetzenBleibtNachErneutemLadenLadefaehig` sollte präzisiert werden: der
  Test belegt Happy Path/Reload, nicht den B-1-Guard selbst (über die UI nicht negativ prüfbar, da die
  Picker-Untergrenze den ungültigen Pfad unerreichbar macht).
- **NP-5:** `scrolleNachObenBisSichtbar` ist an seiner einzigen Aufrufstelle voraussichtlich ein
  No-op (Zielelement bereits materialisiert); für „nach oben scrollen" wäre `isHittable` das
  richtige Abbruchkriterium statt `exists`.
- **NP-6 (vorbestehend, nicht durch P8-Fixes verursacht):** Eine befristete Pause, die `heute`
  abdeckt, lässt `WiederholungsSerieStatus.ermitteln` `.pausiert` liefern, obwohl `offenePause` (bzw.
  vormals `pausen.first(where: { $0.bis == nil })`) `nil` ist – „Fortsetzen" führt dann zu einem
  stillen No-op ohne Fehlermeldung. Kein Datenverlust, aber eine UX-Sackgasse.
- Fehlende Testabdeckung, als Nachprüfungs-Restrisiko benannt: B-2 (Unterkategorie-Auswahl F-13) hat
  keinerlei UI-Testabdeckung; B-3 (Zeitzonen-Tagesversatz, Kündigungs-Guard) ist nicht testbelegt;
  N-3 (verzögerte Betragsfehleranzeige im Regelformular) ist nicht getestet.
