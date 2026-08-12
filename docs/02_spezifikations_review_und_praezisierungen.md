# Spezifikations-Review und beschlossene Präzisierungen

Stand: 12. August 2026
Status: abgeschlossen für die Pakete P0 und P1; gilt bis zur nächsten Änderung der Produktspezifikation

## Zweck dieses Dokuments

Die [Produktspezifikation](01_produktspezifikation_und_entwicklungsplan.md) bleibt unverändert die verbindliche fachliche Grundlage. Die Prüfung vor Beginn der Implementierung hat jedoch Stellen ergeben, die entweder mehrdeutig sind oder bei wörtlicher Umsetzung zu Datenverlust, Duplikaten oder nicht prüfbaren Anforderungen führen würden.

Dieses Dokument hält jede dieser Stellen fest — Befund, Wirkung, Entscheidung und betroffene Anforderung — damit die Abweichung nachvollziehbar bleibt, statt später als unerklärlicher Unterschied zwischen Spezifikation und Code aufzutauchen. Die tragenden Entscheidungen sind zusätzlich als ADR unter [`decisions/`](decisions/) dokumentiert.

## Übersicht

| Nr. | Kurzfassung | Betrifft | Entscheidung in |
|---|---|---|---|
| K1 | Idempotenzschlüssel an die Serie binden, nicht an die Regelversion | F-12, F-14, Kap. 5 | ADR-005 |
| K2 | „Nur ab heute erzeugen" braucht eine persistierte Untergrenze | F-16 | ADR-005 |
| K3 | Terminanker gehört zur Serie, nicht zur Version | F-11, F-14 | ADR-005 |
| K4 | Pause und Kündigung getrennt von der Inhaltsversionierung | F-15 | ADR-005 |
| K5 | Papierkorb und Grabstein sind zwei verschiedene Konzepte | F-10, Kap. 8 | ADR-009 |
| K5a | Wiederherstellung gegen Grabstein in beiden Richtungen regeln | F-10, UC-08 | ADR-009 |
| K6 | Merge-Semantik des Imports festlegen | F-21, UC-10 | ADR-009 |
| K6a | Tie-Breaker braucht `geraeteID`; Entitäts-UUID taugt nicht | Kap. 8 | ADR-009 |
| K7 | Sicherungsindex außerhalb des gesicherten Datenbestands | F-21, F-22 | ADR-007 |
| K8 | CloudKit-Auflagen ab Schemaversion 1 einhalten | Kap. 8, „Erweiterbarkeit" | ADR-004 |
| K9 | Erzeugung ist ein Vorgang, kein Nebeneffekt des Lesens | Kap. 5 | ADR-005 |
| K10 | Rückwärts laufende Uhr und Zeitzonenwechsel abfangen | F-12, Kap. 9 | ADR-005, ADR-006 |
| K11 | Vergleichszeitraum eindeutig definieren | F-17, F-18 | dieses Dokument |
| K12 | Händler nur sichtbar vorschlagen, nie still wiederverwenden | F-05, Kap. 5 | dieses Dokument |
| K13 | Uhr- und Kalenderzugriff injizieren | „Wartbarkeit", Kap. 9 | ADR-006 |
| K14 | Leistungsanforderung messbar machen | „Performance" | ADR-010 |

## Befunde im Einzelnen

### K1 — Idempotenzschlüssel der Wiederholungen

**Befund.** Kapitel 5 beschreibt `RecurringOccurrence` mit einer Regelversions-ID. Eine Duplikatprüfung über (Version, Fälligkeitsdatum) findet nach einer Änderung „ab Stichtag" die bereits erzeugte Instanz nicht mehr, weil diese zur alten Version gehört.

**Wirkung.** Doppelte Ausgaben genau dann, wenn die Person meint, lediglich den Betrag angepasst zu haben.

**Entscheidung.** Fachlicher Eindeutigkeitsschlüssel ist **(Serien-ID, Fälligkeitsdatum)**. Die erzeugende Version wird als Nachweis mitgeführt, nimmt aber an der Duplikatprüfung nicht teil.

### K2 — „Nur ab heute erzeugen"

**Befund.** F-16 lässt die Wahl zwischen Nacherzeugung und Erzeugung ab heute. Für den zweiten Fall entsteht kein Datensatz — es gibt also nichts, woran ein späterer Lauf erkennen könnte, dass die Vergangenheit bewusst übergangen wurde.

**Wirkung.** Der nächste Generatorlauf holt die abgelehnten Termine nachträglich doch nach.

**Entscheidung.** Feld `erzeugungAb` an der Serie als harte Untergrenze. Termine davor werden nie erzeugt und in der Regelansicht als „nicht nacherzeugt" ausgewiesen. Die Alternative, jeden übergangenen Termin als `uebersprungen` zu materialisieren, wurde verworfen: bei täglichen Regeln mit Jahren Rückstand entstünden tausende Datensätze, und die Historie würde eine Entscheidung suggerieren, die nie getroffen wurde.

### K3 — Terminanker gegen Regelversionen

**Befund.** `RecurringRuleVersion` enthält laut Kapitel 5 einen Terminanker. Leitet eine neue Version ihn aus ihrem Wirksamkeitsdatum ab, verschiebt eine reine Betragsänderung zum 15. eines Monats alle künftigen Fälligkeiten vom Monatsersten auf den Fünfzehnten.

**Wirkung.** Stillschweigende Datumsverschiebung, die erst Monate später auffällt.

**Entscheidung.** Der Anker gehört zur **Serie** und bleibt stabil. Eine Version ändert ihn nur, wenn Intervall oder Anker ausdrücklich geändert werden; „wirksam ab" steuert ausschließlich die inhaltliche Bewertung.

### K4 — Pause und Kündigung gegen die Versionierung

**Befund.** Kapitel 5 legt Pause und Kündigung als Felder der Regelversion ab. Damit müsste eine Pause entweder eine neue Inhaltsversion erzeugen oder eine bestehende nachträglich verändern.

**Wirkung.** Entweder verwässert die Änderungshistorie, oder die Zusicherung „Vergangenes bleibt unverändert" wird verletzt.

**Entscheidung.** Versionen beschreiben nur den Inhalt. Aktivität wird getrennt abgebildet: `Wiederholungspause` (Serie, von, optionales bis) und `beendetAm` an der Serie. So sind auch mehrere Pausen im Zeitverlauf darstellbar.

### K5 — Papierkorb und Grabstein

**Befund.** F-10 verlangt die endgültige Bereinigung nach 30 Tagen, Kapitel 8 gleichzeitig synchronisierbare Löschmarkierungen.

**Wirkung.** Wird endgültig gelöscht, bringt der Merge-Import einer älteren Sicherung alle bereinigten Ausgaben zurück — lautlos, weil sie im Zielbestand fehlen und deshalb wie Neuanlagen wirken.

**Entscheidung.** Zwei getrennte Konzepte: `geloeschtAm` für den wiederherstellbaren Papierkorb, ein schlanker **Grabstein** (UUID, Entitätstyp, Änderungskennung) ab der endgültigen Bereinigung. Grabsteine werden exportiert.

### K5a — Wiederherstellung gegen Grabstein

**Befund.** Nicht geregelt war, was gilt, wenn eine lokal wiederhergestellte Entität auf einen Grabstein derselben UUID trifft — etwa aus einem importierten Bestand, in dem sie bereits bereinigt war.

**Wirkung.** Ohne Regel entscheidet die Verarbeitungsreihenfolge darüber, ob die Wiederherstellung Bestand hat.

**Entscheidung.** Eine Wiederherstellung schreibt eine höhere Revision und überstimmt damit einen vorhandenen Grabstein, der anschließend entfernt wird. Ein später eintreffender älterer Grabstein darf die Wiederherstellung nicht erneut löschen. Beide Richtungen sind Pflichttestfälle.

### K6 — Merge-Semantik des Imports

**Befund.** F-21 nennt den Modus „zusammenführen", definiert aber weder Identität noch Vorrang.

**Wirkung.** Die risikoreichste Funktion des MVP wäre implementierungsabhängig.

**Entscheidung.** Die UUID ist die einzige Identität; kein Abgleich über Inhalte. Bei gleicher UUID gewinnt eine Fassung vollständig — kein feldweises Mischen, weil sonst eine Ausgabe entstehen kann, die es nie gegeben hat. Unbekannte Formatversion führt zur vollständigen Ablehnung, niemals zum Teilimport.

### K6a — Der Tie-Breaker

**Befund.** Als Ordnungskriterium war zunächst ein Änderungszeitpunkt vorgesehen. Zeitstempel allein sind bei abweichenden Geräteuhren unzuverlässig; eine rein lokale Revisionsnummer ist nicht global eindeutig; und die Entitäts-UUID taugt nicht als letzter Schiedsrichter, weil sie bei beiden Kandidaten desselben Konflikts zwangsläufig identisch ist.

**Wirkung.** Ein nicht auflösbarer Gleichstand führt dazu, dass zwei Geräte unterschiedlich entscheiden und sich dauerhaft gegenseitig überschreiben.

**Entscheidung.** Jede Installation erzeugt eine stabile `geraeteID`, die kein Import überschreibt. Die Änderungskennung besteht aus `(revision, geaendertAm, geraeteID)`; verglichen wird in dieser Reihenfolge, mit der größeren `geraeteID` als rein deterministischem Schiedsrichter. Beim Übernehmen einer fremden Fassung gilt `revision = max(lokal, fremd) + 1`, damit eine Installation mit niedrigem Zählerstand nicht dauerhaft verliert. Entscheidend ist nicht, welche Fassung gewinnt, sondern dass alle Geräte dieselbe wählen.

### K7 — Sicherungsindex im gesicherten Bestand

**Befund.** `BackupSnapshot` und `ImportSession` sind in Kapitel 5 als Entitäten des Datenmodells geführt.

**Wirkung.** Eine vollständige Wiederherstellung ersetzt den Bestand und löscht dabei das Verzeichnis aller Sicherungen und die Import-Historie — in genau der Situation, in der man sie am dringendsten braucht.

**Entscheidung.** Sicherungsdateien und Manifest liegen im Dateisystem außerhalb der Datenbank. Zusätzlich: Die vor einem Import erzeugte Sicherung ist angeheftet und wird von der Aufbewahrungsregel (10 Stände / 30 Tage) nicht erfasst.

### K8 — CloudKit-Auflagen

**Befund.** Ein später CloudKit-fähiger SwiftData-Store verträgt keine `@Attribute(.unique)`, keine Pflichtattribute ohne Vorgabewert, keine Pflichtbeziehungen und keine `.deny`-Löschregeln.

**Wirkung.** Werden sie im MVP verwendet, ist bei Einführung der Synchronisation eine Migration des Gesamtbestands nötig — zu dem Zeitpunkt, an dem erstmals mehrere Geräte beteiligt sind.

**Entscheidung.** Die Auflagen gelten ab Schemaversion 1. Fachliche Eindeutigkeit wird in der Repository-Schicht durchgesetzt und durch Tests belegt.

### K9 — Erzeugung als Nebeneffekt des Lesens

**Befund.** Kapitel 5 sieht die Fälligkeitsprüfung „vor regelbezogenen Auswertungen" vor.

**Wirkung.** Schreibvorgänge während des Renderns: Zwei Ansichten lösen gleichzeitig eine Erzeugung aus, beide sehen denselben Ausgangszustand, beide schreiben.

**Entscheidung.** Erzeugung nur bei App-Start, Wechsel in den Vordergrund, Datumswechsel während der Laufzeit, nach Regeländerung und bei manueller Auslösung — serialisiert über einen einzigen Actor mit Laufsperre. Auswertungen lesen ausschließlich.

### K10 — Uhr und Zeitzone

**Befund.** „Bis einschließlich heute" hängt von der Gerätezeit ab.

**Wirkung.** Nach Reise oder Zeitkorrektur kann eine bereits erzeugte Ausgabe in der Zukunft liegen und mit der Regel „keine Zukunftsdatierung" kollidieren.

**Entscheidung.** Erzeugte Ausgaben werden nie automatisch entfernt, der Generator arbeitet nur vorwärts, und die Regel „kein Zukunftsdatum" gilt für Benutzereingaben, nicht rückwirkend für Bestandsdaten. Ausdrücklicher Testfall.

### K11 — Vergleichszeitraum

**Befund.** F-17 verlangt den Vergleich mit dem „vorherigen gleich langen Zeitraum". Für Kalendermonate mit 28 bis 31 Tagen ist das nicht eindeutig.

**Wirkung.** Kennzahl und Diagramm könnten unterschiedliche Vorperioden verwenden.

**Entscheidung.**

- Kalenderbasierte Zeiträume (Monat, Kalenderjahr) vergleichen mit dem entsprechenden vorherigen Kalenderzeitraum, unabhängig von der Tagesanzahl.
- Year-to-date vergleicht mit dem gleichen Ausschnitt des Vorjahres (1. Januar bis zum entsprechenden Tag).
- Tagesbasierte Zeiträume (letzte 365 Tage, benutzerdefiniert) vergleichen mit dem unmittelbar davorliegenden Fenster gleicher Tagesanzahl.

Kennzahlen, Listen, Diagramme und Vergleichswerte einer Ansicht verwenden immer denselben Filterkontext (UC-09).

### K12 — Händler

**Befund.** Kapitel 5 nennt für `Expense` ein Feld „Händler-ID/Name" und für `Merchant` einen normalisierten Suchwert. Unklar blieb, ob die Ausgabe einen Text oder eine Referenz führt und wofür die Normalisierung verwendet wird.

**Wirkung.** Eine Normalisierung, die stillschweigend einen bestehenden Händler wiederverwendet, wäre ein automatisches Zusammenführen von Schreibvarianten — genau das, was F-05 ausschließt.

**Entscheidung.**

- Die Ausgabe referenziert ausschließlich eine Händler-ID. Der Händlerbezug bleibt **optional**.
- Der normalisierte Suchwert (Kleinschreibung, Diakritika- und Leerraumnormalisierung) dient **ausschließlich dem Auffinden von Vorschlägen**.
- Tippt die Person „EDEKA" und existiert bereits „Edeka", zeigt die App den bestehenden Händler sichtbar zur Übernahme an. Die Person entscheidet, ob sie ihn übernimmt oder bewusst einen zweiten Händler mit der abweichenden Schreibweise anlegt.
- Kein Codepfad darf einen bestehenden Händler ohne diese Entscheidung zuordnen. Nachträgliches manuelles Zusammenführen ist ausdrücklich nicht MVP.

### K13 — Uhr- und Kalenderzugriff

**Befund.** Ohne Abstraktion greift die Fachlogik direkt auf `Date()` und `Calendar.current` zu.

**Wirkung.** Die Testfälle mit dem höchsten Risiko — 29. Februar, Monatsende bei Anker 31, Jahreswechsel — sind dann nicht reproduzierbar, sondern hängen vom Ausführungstag ab.

**Entscheidung.** `Uhr`- und `KalenderProvider`-Protokoll ab Paket P1, in der gesamten Fachlogik injiziert. Das Prüfskript stellt sicher, dass in der Fachdomäne kein direkter Zugriff verbleibt.

### K14 — Leistungsanforderung

**Befund.** „Flüssig bei mehreren Jahren persönlicher Daten" ist nicht prüfbar.

**Entscheidung.** Referenzbestand: 25.000 Ausgaben über 5 Jahre, 40 Kategorien, 300 Händler, deterministisch aus festem Startwert erzeugt. Zielwerte: gefilterte Listenabfrage unter 100 ms, Auswertungsaggregat unter 250 ms, Kaltstart bis Erfassungsbereitschaft unter 1,5 s auf dem realen Gerät.

## Kleinere Präzisierungen

Diese Punkte sind reversibel und mit den Projektregeln vereinbar; sie wurden ohne Rückfrage entschieden und hier festgehalten:

- **Betragsgrenzen:** 1 bis 9.999.999.999 Cent in `Int64`; Additionen prüfen auf Überlauf.
- **Währung:** Feld bleibt erhalten, Wert konstant EUR, per Validierung erzwungen.
- **Systemkategorie:** „Sonstiges" wird über ein Systemkennzeichen identifiziert, nicht über den Namen. Umbenennen bleibt erlaubt, Archivieren nicht.
- **Löschen von Stammdaten:** Kategorien, Unterkategorien und Zahlungsquellen sind nur löschbar, solange kein einziger Verweis existiert; sonst ausschließlich archivierbar.
- **Unterkategorien** können im MVP nicht in eine andere Hauptkategorie verschoben werden.
- **Ausnahmemarkierung:** wird beim Bearbeiten einer wiederkehrenden Instanz ausdrücklich gesetzt, nicht durch Vergleich mit der Vorlage erkannt (der bei späterer Vorlagenänderung falsch liegt).
- **Rückgängig-Fenster:** 6 Sekunden, genau eine Aktion, nicht stapelbar.
- **Papierkorb-Bereinigung:** läuft beim App-Start, spätestens beim nächsten Start nach Ablauf der 30 Tage.
- **Standardkategorien** für den Einrichtungsablauf (F-01): Lebensmittel, Restaurant & Café, Wohnen, Mobilität, Gesundheit, Freizeit, Anschaffungen, Abos & Verträge, Sonstiges.
- **Testframework:** Swift Testing für Unit- und Integrationstests, XCUITest für die kritischen Oberflächenabläufe.

## Bewusste Abweichungen von der Spezifikation

| Thema | Spezifikation | Beschlossen | Grund |
|---|---|---|---|
| Mindest-iOS | iOS 18 oder neuer | **iOS 26** | Ein bekanntes Zielgerät; Rückwärtskompatibilität ohne Empfängerkreis, aber mit dauerhaften Kosten (ADR-001) |
| App-Sperre | sofortiger Schutz bei jeder Rückkehr | Voreinstellung **sofort**, Karenzzeit einstellbar | Konflikt mit dem Ziel der Zwei-Schritt-Erfassung; Lockerung nur als sichtbare Entscheidung (ADR-008) |
| Sicherungen | lokale Stände | zusätzlich **externer Zielordner** mit Erinnerung nach 14 Tagen | Lokale Stände schützen nicht gegen das Löschen der App (ADR-007) |

## Umgebungsbefunde

- **Entwicklungsrechner:** macOS 26.6, Xcode 26.2, Swift 6.2.3.
- **iOS-Simulator-Runtime:** zum Zeitpunkt der Prüfung nicht installiert. Sie wird vor Paket P2 benötigt; P0 und P1 laufen ohne Simulator auf dem Mac-Host.
- **`swift-format`** ist in Xcode 26 enthalten (`xcrun swift-format`). Es wird kein Homebrew und kein SwiftLint benötigt.
- **Xcode-Projekt:** wird zu Beginn von P2 manuell angelegt und versioniert (ADR-010).

## Offene Punkte

Diese Fragen müssen erst zu einem späteren Zeitpunkt entschieden werden und sind hier festgehalten, damit sie nicht verloren gehen:

- Passwortgeschützte Exporte (spätestens wenn Sicherungen regelmäßig außerhalb des Geräts abgelegt werden).
- Verhalten der Dateischutzklasse `.complete`, sobald ein Widget oder eine Hintergrundaktualisierung hinzukommt (ADR-008).
- Konkrete Zonen-, Abonnement- und Fehlerbehandlungsstrategie für CloudKit (ADR-004, Paket P13).
- Manuelles Zusammenführen von Händler-Schreibvarianten (nicht MVP, siehe K12).
