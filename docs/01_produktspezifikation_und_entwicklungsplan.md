# Ausgaben-Tracking-App – Produktspezifikation und Entwicklungsplan

Stand: 12. August 2026  
Status: fachlich abgestimmte Arbeitsgrundlage; noch keine Produktivimplementierung

## 1. Produktvision

Die App hilft einer einzelnen Person, bereits bezahlte private Ausgaben schnell, vollständig und nachvollziehbar zu erfassen und auf dem iPhone auszuwerten. Wiederkehrende Zahlungen werden automatisch als tatsächliche Ausgaben bis zum heutigen Tag erzeugt. Die App soll die tägliche Erfassung so niedrigschwellig machen, dass auch spontane kleine Ausgaben nicht verloren gehen.

Die erste Ausbaustufe ist eine deutschsprachige, lokale iPhone-App. Sie funktioniert offline und wird kostenlos aus Xcode auf dem eigenen Gerät installiert. iPad, Mac und iCloud-Synchronisation sind bewusst vorbereitet, aber nicht Teil der ersten umsetzbaren Ausbaustufe.

### Zielgruppe und Benutzerrolle

Es gibt im MVP genau eine Rolle: die private Eigentümerin bzw. der private Eigentümer der Daten. Es gibt keine Konten, Mehrbenutzerfunktionen, Freigaben oder Rollenverwaltung.

### Ziele

- Eine spontane Ausgabe in höchstens zwei Kernschritten erfassen: Betrag eingeben, Schnellkategorie wählen.
- Vergangene Ausgaben nach Zeitraum, Kategorie, Unterkategorie, Händler, Zahlungsquelle und Art nachvollziehen.
- Regelmäßige Ausgaben zuverlässig abbilden, ohne Vergangenheitsdaten bei Änderungen zu verfälschen.
- Daten auch während der kostenlosen Entwicklungsinstallation sicher sichern, wiederherstellen und migrieren können.
- Eine ruhige, minimalistische, native Apple-Bedienung bieten.
- Eine spätere Erweiterung auf iPad, Mac und private iCloud-Synchronisation ermöglichen, ohne das Datenmodell neu zu erfinden.

### Bewusste Nicht-Ziele des MVP

- Einnahmen, Kontosalden, Überweisungen und doppelte Buchführung.
- Budgets, Limits, Prognosen oder Finanzberatung.
- Aufgeteilte Ausgaben mit mehreren Kategorien.
- Android, Web-App, eigenes Backend, eigene Website und eigene Benutzerkonten.
- Bankanbindung, Zahlungsimport, Belegscan, OCR oder externe Finanzdienste.
- Tags, Wochenauswertungen, Sankey-Diagramme und komplexe Statistik.
- Geplante bzw. offene Ausgaben: Der MVP enthält ausschließlich bereits bezahlte Ausgaben.

## 2. Produktumfang und Anforderungen

### 2.1 Funktionale Anforderungen

| ID | Anforderung |
|---|---|
| F-01 | Die App legt beim ersten Start die Standardkategorien und die Zahlungsquelle „Bar“ automatisch und atomar an (P9.1 Schritt 5). Ein Einrichtungsablauf entfällt; Händler und weitere Zahlungsquellen werden unter „Verwaltung“ gepflegt. |
| F-02 | Eine einmalige Ausgabe benötigt Betrag und Kategorie. Datum ist standardmäßig heute, aber bis einschließlich heute änderbar. Unterkategorie, Händler, Zahlungsquelle und Notiz sind optional und unabhängig voneinander. |
| F-03 | Beträge werden in Euro und centgenau gespeichert. 0 EUR und negative Beträge sind ungültig. |
| F-04 | Häufig verwendete Kategorien erscheinen als Schnellaktionen. Angeheftete Favoriten stehen zuerst; weitere Plätze werden aus der Nutzungshäufigkeit ergänzt. Auf dem iPhone sind sechs bis acht Aktionen sichtbar. |
| F-05 | Händler werden beim Tippen aus bereits verwendeten Händlern vorgeschlagen. Vorschläge sind niemals verpflichtend und werden nicht ohne Zustimmung zusammengeführt. |
| F-06 | Kategorien haben höchstens eine Unterkategorie-Ebene. Ausgaben dürfen direkt auf einer Hauptkategorie liegen. Kategorien und Unterkategorien sind frei anlegbar, umbenennbar, sortierbar, archivierbar sowie mit Symbol und Farbe gestaltbar. |
| F-07 | Die vordefinierte Kategorie „Sonstiges“ bleibt immer verfügbar und kann nicht archiviert werden. |
| F-08 | Zahlungsquellen sind rein organisatorisch: Name und optionales Symbol, keine Salden, IBANs oder Kartendaten. Sie sind optional, anpassbar und archiviert statt gelöscht, solange Historie existiert. |
| F-09 | Einzelne Ausgaben können geändert werden (Betrag, Datum, Kategorie, Unterkategorie, Händler, Zahlungsquelle, Notiz) und erhalten nach dem Speichern eine kurze Rückgängig-Möglichkeit. |
| F-10 | Gelöschte Ausgaben gehen für 30 Tage in einen Papierkorb und können dort wiederhergestellt werden. Danach werden sie bereinigt. |
| F-11 | Wiederkehrende Ausgaben unterstützen „alle n Tage/Wochen/Monate/Jahre“ mit n >= 1 sowie die Oberflächenabkürzung „vierteljährlich“. Monatliche bzw. jährliche Termine, die auf einen nicht vorhandenen Kalendertag fallen, werden am letzten Kalendertag des Zeitraums erzeugt. |
| F-12 | Wiederkehrende Ausgaben erzeugen bis einschließlich heute automatisch bereits bezahlte Ausgaben; Zukunftstermine erscheinen nur als Vorschau und zählen nicht zu Auswertungen. |
| F-13 | Eine Wiederholungsregel übernimmt Kategorie, optionale Unterkategorie, Händler, Zahlungsquelle, Notiz und Standardbetrag als Vorlage für ihre Instanzen. |
| F-14 | Eine Änderung an einer einzelnen Instanz ist eine dauerhafte Ausnahme. Die Aktion „Regel ab diesem Datum ändern“ erzeugt stattdessen eine Folgeregel; Vergangenheitsdaten bleiben unverändert. |
| F-15 | Einzelne Termine können übersprungen werden und bleiben als sichtbare übersprungene Ausnahme erhalten. Regeln können bis Datum oder ohne Enddatum pausiert und später fortgesetzt werden. Eine Kündigung stoppt neue Termine ab einem Datum, archiviert aber Regel und Historie. |
| F-16 | Wird eine Regel mit vergangenem Startdatum angelegt, wählt die Person ausdrücklich zwischen „nur ab heute erzeugen“ und „vergangene fällige Termine ab Startdatum erzeugen“. Doppelte Instanzen sind ausgeschlossen. |
| F-17 | Die Übersicht zeigt für einen Zeitraum mindestens Gesamtausgaben, Vergleich zum vorherigen gleich langen Zeitraum, Anzahl der Ausgaben, aktuelle Verteilung und jüngste Ausgaben. |
| F-18 | Auswertungen unterstützen aktuellen Monat, frei gewählten Monat, Kalenderjahr, letztes Kalenderjahr, Year-to-date, letzte 365 Tage und einen benutzerdefinierten Zeitraum von maximal einem Jahr. |
| F-19 | Der MVP zeigt Kategorie-/Unterkategorie-Aufteilung als Kreisdiagramm, Monatsverlauf als Balken- oder Liniendiagramm, Tagesansicht innerhalb eines Monats, wiederkehrend gegenüber unregelmäßig sowie größte Einzel-Ausgaben. Kategorien ohne Unterkategorie zählen zur Hauptkategorie. |
| F-20 | Eine durchsuchbare Ausgabenliste unterstützt strukturierte Filter nach Zeitraum, Kategorie/Unterkategorie, Händler, Zahlungsquelle und wiederkehrend/unregelmäßig sowie Volltextsuche in Händler und Notiz. Einträge lassen sich direkt aus der Liste öffnen und korrigieren. |
| F-21 | Ein vollständiger JSON-Export und -Import dient der Sicherung/Wiederherstellung. Import bietet „vollständig wiederherstellen“ und „zusammenführen“, zeigt vorher die Wirkung an und erzeugt zwingend vorher eine Sicherung. CSV-Export/-Import folgt später. |
| F-22 | Die App bewahrt maximal zehn lokale Sicherungsstände und maximal 30 Tage auf, je nachdem, was früher eintritt. |
| F-23 | Eine aktivierbare App-Sperre nutzt Face ID/Touch ID und bei Bedarf den Gerätecode. Nach App-Start und jeder Rückkehr aus dem Hintergrund wird sofort geschützt. Die App-Umschaltansicht zeigt keine sensiblen Beträge. |
| F-24 | Die Startansicht ist je Gerät einstellbar. Auf dem iPhone ist „Neue Ausgabe“ der Standard; Übersicht, Ausgaben, Erfassung, Auswertungen und Verwaltung bleiben direkt erreichbar. |

### 2.2 Nicht-funktionale Anforderungen

| Bereich | Anforderung |
|---|---|
| Bedienung | Minimalistisch, clean, aufgeräumt und klar Apple-nativ. Eine Standardausgabe darf nicht durch Pflichtfelder oder Verwaltungsdialoge ausgebremst werden. |
| Plattform | Erste Umsetzung: iPhone, iOS 18 oder neuer, Hochformat. Hell-/Dunkelmodus, Dynamic Type, hoher Kontrast und reduzierte Bewegung werden respektiert. Deutsch ist die einzige ausgelieferte Sprache; Lokalisierbarkeit bleibt gewahrt. |
| Offline | Lesen, Erfassen, Korrigieren, Regeln, Auswertungen, Export und Import funktionieren ohne Netzwerk. Keine Kernaktion wartet auf Synchronisation. |
| Performance | Eine typische Erfassung wird lokal unmittelbar bestätigt; Listen, Filter und Diagramme bleiben bei mehreren Jahren persönlicher Daten flüssig. Leistung wird mit repräsentativen großen Testdaten geprüft. |
| Zuverlässigkeit | Speichervorgänge sind atomar: Bei einem Fehler bleibt entweder der vorherige Zustand oder die vollständige Änderung erhalten, nie ein Teilzustand. Wiederkehrende Erzeugung ist idempotent. |
| Wartbarkeit | Fachlogik ist von SwiftUI-Ansichten und Persistenzzugriff getrennt, deterministisch testbar und deutsch dokumentiert. |
| Erweiterbarkeit | Eindeutige IDs, Änderungszeitpunkte, Löschmarkierungen und Migrationsgrenzen werden von Beginn an vorgesehen. Dies ist Voraussetzung für spätere CloudKit-Synchronisation und weitere Plattformen. |
| Fehlerbehandlung | Fehlermeldungen sind deutsch, verständlich und handlungsorientiert. Sie enthalten keine privaten Daten und bieten, soweit möglich, eine Wiederholung an. |
| Logging | Nur begrenzte lokale technische Diagnoseprotokolle ohne Betrag, Händler, Notiz oder sonstige Ausgabedaten; keine automatische Übertragung. |

## 3. MVP-Abgrenzung

### Im ersten iPhone-MVP

- Lokale Offline-Datenhaltung und Datenmigrationen.
- Schnelle Erfassung, Kategorien/Unterkategorien, Händler, Zahlungsquellen und Notizen.
- Wiederkehrende Ausgaben samt Versionen, Ausnahmen, Pausen, Kündigungen und Vorschau.
- Übersicht, Suche, Filter und die beschriebenen Kern-Auswertungen.
- Papierkorb, lokale Sicherungsstände, JSON-Export/-Import.
- Optionaler Geräteschutz und Datenschutzmaßnahmen.
- Tests, technische Dokumentation und nachvollziehbare Git-Historie.

### Spätere Erweiterungen

- Apple Developer Program, CloudKit/iCloud-Synchronisation und Konfliktoberfläche.
- iPad- und Mac-Oberflächen mit adaptivem Layout.
- TestFlight für bequeme private Beta-Updates.
- CSV-Export und -Import.
- Budgets, Limits und optionale Erinnerungen.
- Sankey-Diagramm (z. B. Kategorie zu Händler), Wochenansichten, weitere Visualisierungen und statistische Kennzahlen.
- Einnahmen, Split-Buchungen, Tags, Beleganhänge und Bankimport.

### Bewusst nicht vorgesehen

Kein eigener Cloudflare-Worker, kein eigenes Backend, keine Website als Funktionsvoraussetzung, keine Werbe-/Analyse-/Trackingdienste und keine öffentliche Veröffentlichung als Projektziel.

## 4. UX und zentrale Abläufe

### Visuelle Leitlinie

Die Oberfläche folgt nativen iOS-Mustern, verwendet Systemschrift, SF Symbols und systemkonforme Bedienelemente. Wenige, ruhige Flächen und klare Gruppierung sind wichtiger als dekorative Elemente. Farben kennzeichnen Kategorien konsistent, dürfen aber nie allein Bedeutung tragen. Die Erfassungsaktion hat Vorrang vor dekorativen Übersichten.

### Schnellerfassung auf dem iPhone

1. Die App startet standardmäßig direkt in „Neue Ausgabe“.
2. Der Betrag ist fokussiert und wird über eine für Geld geeignete Tastatur eingegeben.
3. Sechs bis acht Schnellkategorien sind unmittelbar sichtbar.
4. Antippen einer Kategorie speichert die Ausgabe mit heutiger Datierung; eine Rückgängig-Meldung erscheint.
5. „Weitere Details“ öffnet Datum, Unterkategorie, Händler, Zahlungsquelle und Notiz. Für seltene Kategorien führt der Ablauf Betrag -> Kategorie -> Speichern.

### Wiederkehrende Ausgaben verwalten

Die Regelübersicht zeigt aktive, pausierte und archivierte Regeln getrennt. Beim Anlegen werden Betrag, Startdatum, Intervall und Vorlagenfelder festgelegt. Eine Vorschau zeigt kommende, noch nicht erzeugte Termine. Beim Bearbeiten muss die Person klar zwischen Einzelinstanz und „ab diesem Datum“ unterscheiden. Kritische Aktionen (Kündigen, vergangene Termine nacherzeugen, Wiederherstellen) erklären ihre Wirkung vor Bestätigung.

### Korrektur und Löschung

Aus jeder Liste und Auswertung lässt sich der Belegungsdatensatz öffnen. Einzelkorrekturen einer wiederkehrenden Ausgabe sind als Ausnahme kenntlich. Löschen führt nicht unmittelbar zum Verlust, sondern in den Papierkorb. Die zeitlich begrenzte Rückgängig-Aktion ist die schnellste Korrektur für Fehlbedienungen.

### Übersicht und Auswertung

Die Übersicht ist kompakt und nach der Erfassung erreichbar. Auswertungen beginnen mit Zeitraum und Kennzahlen; Diagramme dienen der Erklärung, nicht als Selbstzweck. Das Kreisdiagramm zeigt zunächst Hauptkategorien und wechselt bei Auswahl in deren Unterkategorien. Zahlungsquellen sind filterbar, aber kein eigener Diagramm-Schwerpunkt.

### Spätere größere Geräte

iPad und Mac erhalten keine vergrößerte iPhone-Oberfläche. Sie zeigen Übersicht und Auswertungen mit breiterer Navigation und gleichzeitig sichtbaren Detailbereichen; die Schnellaktion bleibt immer erreichbar. Das Datenmodell und die Fachlogik müssen diese Erweiterung ohne Verhaltensunterschied tragen.

## 5. Fachliches Datenmodell

### Entitäten

| Entität | Wesentliche Felder | Regeln |
|---|---|---|
| `Expense` | UUID, Betrag in Cent, Währung EUR, Ausgabedatum, Kategorie-ID, optionale Unterkategorie-ID, Händler-ID/Name, Zahlungsquellen-ID, Notiz, Herkunft, Änderungsmetadaten, Löschmarkierung | Ein Betrag ist positiv. `origin` unterscheidet manuell und wiederkehrend. Eine tatsächliche Ausgabe ist niemals für die Zukunft datiert. |
| `Category` | UUID, Name, Symbol, Farbe, Sortierung, archiviert, Systemkategorie | Eine Ebene. „Sonstiges“ ist Systemkategorie und nicht archivierbar. |
| `Subcategory` | UUID, Elternkategorie-ID, Name, Symbol/Farbe optional, Sortierung, archiviert | Eindeutig nur innerhalb der Elternkategorie. |
| `Merchant` | UUID, Anzeigename, normalisierter Suchwert, archiviert | Schreibvarianten werden nicht automatisch zusammengeführt. |
| `PaymentSource` | UUID, Name, Symbol, Sortierung, archiviert | Keine Kontodaten, Salden oder Transaktionen. |
| `RecurringRuleSeries` | UUID, Name/Anzeige, Status, Erstell-/Änderungsmetadaten | Hält die fachliche Reihe zusammen, auch wenn sich Bedingungen ändern. |
| `RecurringRuleVersion` | UUID, Serien-ID, wirksam ab/bis, Betrag, Intervall, Terminanker, Vorlagenfelder, Pause/Kündigung | Änderungen „ab Datum“ schließen die alte Version und erzeugen eine neue. Vergangenes bleibt unverändert. |
| `RecurringOccurrence` | UUID, Regelversions-ID, Fälligkeitsdatum, Status erzeugt/übersprungen, verknüpfte Ausgabe-ID optional | Sichert Idempotenz und macht Überspringen sichtbar. Nur erzeugte Instanzen haben eine Ausgabe. |
| `BackupSnapshot` | UUID, Zeitpunkt, Grund, Dateireferenz, Formatversion | Lokaler Sicherungsstand; bereinigt nach Aufbewahrungsregel. |
| `ImportSession` | UUID, Zeitpunkt, Modus, Ergebnis, Sicherungs-ID | Auditierbarer Importablauf ohne sensible externe Protokollierung. |

### Modellierungsgrundsätze

- Geldwerte werden als ganze Cent gespeichert; die Darstellung nutzt deutsches Euroformat. Keine Fließkommazahlen.
- Datum einer Ausgabe ist ein lokales Kalenderdatum, kein Zeitpunkt. Wiederholungsregeln verwenden ebenfalls lokale Kalenderregeln, damit Zeitzonenwechsel keine ungewollte Verschiebung auslösen.
- Kategorien beantworten „wofür“, Händler „bei wem“. Beide Felder können fehlen; eine Unterkategorie ist optional.
- Referenzierte Kategorien und Zahlungsquellen werden archiviert, nicht entfernt. Historische Daten bleiben auswertbar.
- Jede persistierte Entität erhält eine stabile UUID, Erstell-/Änderungszeitpunkt und eine Löschmarkierung bzw. Archivierung, soweit erforderlich. Diese Metadaten sind für Migration, Import und spätere Synchronisation nötig.

### Wiederholungsregeln im Detail

- Unterstützte Einheiten: Tage, Wochen, Monate, Jahre; frei wählbares positives Vielfaches. „Vierteljährlich“ entspricht alle drei Monate.
- Monats-/Jahresanker am 29., 30. oder 31. werden in kürzeren Monaten auf den letzten Kalendertag gelegt. Der gewählte Anker bleibt für spätere Monate erhalten.
- Beim Start, beim Wechsel in den Vordergrund und vor regelbezogenen Auswertungen prüft die App fehlende Fälligkeiten bis heute. Die Erzeugung ist transaktional und wiederholbar ohne Duplikate.
- Eine Änderung einer erzeugten Instanz ändert nicht die Vorlage. Eine Änderung der Regel ab Stichtag legt eine neue Regelversion an.
- Überspringen ist keine Löschung: `RecurringOccurrence` bleibt im Status `skipped`. Pausen verhindern die Erzeugung in ihrem Bereich. Kündigungen beenden künftige Fälligkeiten, ohne vergangene Ausgaben zu verändern.
- Werden vergangene Termine bewusst nacherzeugt, erfolgt dies als überprüfbare Sammelaktion. Bereits vorhandene oder übersprungene Vorkommnisse werden nicht erneut erzeugt.

## 6. Use Cases und Akzeptanz

| Use Case | Erfolgskriterium |
|---|---|
| UC-01 Einmalige Ausgabe erfassen | Betrag und Kategorie reichen; die Ausgabe erscheint sofort in der Liste und korrekten Auswertung. |
| UC-02 Ausgabe mit Details erfassen | Alle optionalen Felder können einzeln oder gemeinsam leer bleiben; Händler werden vorgeschlagen. |
| UC-03 Regel anlegen | Regel erzeugt nur Termine bis heute bzw. nach expliziter Nachholentscheidung. Zukunft bleibt Vorschau. |
| UC-04 Regelinstanz korrigieren | Änderung ist als Ausnahme dauerhaft; Folgeinstanzen bleiben unverändert. |
| UC-05 Regel ab Stichtag ändern | Historie bleibt unverändert, die neue Version steuert nur den Stichtag und die Zukunft. |
| UC-06 Termin überspringen/pause/kündigen | Keine ungewollte Ausgabe wird erzeugt; übersprungene Termine und Regelhistorie sind nachvollziehbar. |
| UC-07 Kategorie verwalten | Archivierte Elemente verschwinden aus neuen Eingaben, bleiben aber in Historie und Auswertung sichtbar. |
| UC-08 Falsche Ausgabe löschen/wiederherstellen | Löschung ist im Papierkorb 30 Tage rückgängig zu machen; Bereinigung erfolgt erst danach. |
| UC-09 Zeitraum auswerten | Alle Kennzahlen, Diagramme, Listen und Vergleichswerte verwenden exakt denselben Filterkontext. |
| UC-10 Daten sichern und wiederherstellen | Export ist vollständig; Wiederherstellung bzw. Zusammenführen ist bestätigt, vorab gesichert und ohne stille Überschreibung. |
| UC-11 Geräteinstallation aktualisieren | Datenmodellmigration bewahrt vorhandene Daten beim Update; ein Test simuliert mindestens eine Vorgängerversion. |

## 7. Datenschutz und Sicherheit

- Primäre Datenhaltung ist lokal auf dem Gerät. In der ersten Phase gibt es keinerlei serverseitige Speicherung.
- Es gibt keine Analyse, Werbung, Crash- oder Tracking-SDKs und keine externen Produktdienste.
- Face ID/Touch ID wird ausschließlich über System-APIs abgefragt; die App erhält und speichert keine biometrischen Daten. Der Gerätecode ist die Rückfallmethode.
- Beim Übergang in den Hintergrund werden sensible Ansichten verdeckt.
- JSON-Backups sind im MVP nicht zusätzlich passwortverschlüsselt. Die App erläutert beim Export, dass die Datei sensible Daten enthält und sicher (z. B. privates iCloud Drive) abgelegt werden soll. Passwortgeschützte Exporte sind eine spätere Option.
- Lokale Diagnoseprotokolle enthalten keine Beträge, Namen, Notizen, Händler oder Exportinhalte und werden nicht automatisch versendet.
- Eine spätere CloudKit-Synchronisation nutzt ausschließlich die private iCloud-Datenzone der angemeldeten Apple-ID. Sie wird erst nach bewusster Entscheidung für das kostenpflichtige Apple Developer Program aktiviert.

## 8. Architektur und ADR-Kandidaten

### Arbeitsarchitektur

- Swift und SwiftUI für die Oberfläche.
- SwiftData als lokale Persistenz für iOS 18.
- Fachdomäne und Anwendungslogik getrennt von Ansichten und Persistenzadaptern.
- Repository-/Service-Grenzen für Datenzugriff, Wiederholungsberechnung, Auswertungen, Export/Import, Backup und Sperre.
- Keine Cloud-Abhängigkeit im iPhone-MVP. CloudKit wird später hinter einer Synchronisationsgrenze ergänzt.

### ADRs, die vor bzw. während der Umsetzung angelegt werden

1. **ADR-001 Plattformstrategie:** iPhone zuerst; iPad/macOS vorbereitet, aber aufgeschoben.
2. **ADR-002 UI-Technologie:** SwiftUI und native Apple-Designsprache.
3. **ADR-003 Lokale Persistenz:** SwiftData mit expliziter Migrations- und Backupstrategie.
4. **ADR-004 Synchronisationsstrategie:** später CloudKit in privater iCloud-Zone; kein eigenes Backend.
5. **ADR-005 Modell wiederkehrender Ausgaben:** Serien, versionierte Regeln und explizite Vorkommnisse/Ausnahmen.
6. **ADR-006 Geld und Zeit:** Cent als Ganzzahl sowie lokale Kalenderdaten.
7. **ADR-007 Datenhoheit:** JSON-Sicherung/Wiederherstellung als MVP-Sicherheitsfunktion; CSV später.
8. **ADR-008 Datenschutz:** keine Drittanbietertelemetrie, optionaler Geräteschutz, minimale lokale Logs.
9. **ADR-009 Konfliktstrategie für spätere Synchronisation:** parallele Neuanlagen werden vereinigt; Konflikte bei derselben Entität werden transparent behandelt, statt Daten still zu verlieren.

### Spätere Synchronisation

CloudKit wird nicht implementiert, bevor eine Apple-Developer-Program-Mitgliedschaft bewusst erworben wurde. Bei der späteren Einführung gilt:

- Offline erstellte unterschiedliche Ausgaben auf mehreren Geräten müssen beide erhalten bleiben.
- Konflikte betreffen nur zeitgleiche Änderungen derselben Entität. Sie benötigen Änderungsmetadaten und eine klar definierte Regel, zunächst „neueste Änderung gewinnt“ nur für eindeutig auflösbare Feldänderungen; unklare Fälle werden sichtbar zur Prüfung vorgelegt.
- Löschungen dürfen nicht durch verspätete ältere Kopien unabsichtlich wiederauferstehen. Löschmarkierungen werden daher synchronisierbar modelliert.
- Synchronisation blockiert weder Erfassung noch lokale Auswertung.

## 9. Teststrategie

### Testebenen

| Ebene | Gegenstand | Beispiele |
|---|---|---|
| Unit Tests | Reine Fachlogik | Geldformatierung, Validierung, Filter, Zeitraumvergleich, Wiederholungskalender, Monatsende, Versionierung, Ausnahme-/Pausenregeln. |
| Persistenz-/Integrationstests | SwiftData, Transaktionen, Repositories, Migration, Export/Import | Atomarer Speichervorgang, Archivierung, Papierkorb-Bereinigung, JSON-Roundtrip, Zusammenführen, Wiederherstellen, Backups. |
| UI Tests | Kritische iPhone-Flows | Zweischritt-Erfassung, Details, Rückgängig, Suche, Filter, Sperrbildschirm, Regeländerung ab Stichtag, Importwarnung. |
| Accessibility Checks | Bedienhilfen und Darstellung | Dynamic Type, VoiceOver-Labels, Kontrast, reduzierte Bewegung, keine informationstragende Farbe allein. |
| Manuelle Geräteprüfung | Reales iPhone und spätere Geräte | Tastaturfluss, Hintergrund-/Vordergrund-Sperre, App-Neuinstallation/Update, Datensicherung über Dateien-App. |
| Spätere Synchronisationstests | Mehrgeräte- und Fehlerszenarien | Gleichzeitige Neuanlagen, Offline-Änderungen, gleichzeitiges Editieren, Löschung gegen Änderung, Wiederholung nach Netzfehler. |

### Risikoorientierte Testfälle

- 29./30./31. als Monatsanker, Februar in Schalt- und Nichtschaltjahr, Jahreswechsel, Zeitzonenwechsel.
- App wird mehrfach geöffnet oder stürzt während der Fälligkeitsprüfung ab: keine doppelte Regelinstanz.
- Regel wird nachträglich angelegt, vergangene Erzeugung gewählt, dann erneut ausgelöst: keine Duplikate.
- Einzelinstanz wird bearbeitet und anschließend Regel ab demselben Datum geändert: beide Regeln bleiben korrekt getrennt.
- Pause, Kündigung und Überspringen auf Termin-/Grenzdaten.
- Kategorie wird archiviert, obwohl historische Ausgaben und Unterkategorien existieren.
- Such-/Filterkontext stimmt mit Diagrammen, Summen, größten Ausgaben und Vergleichszeitraum überein.
- Import derselben JSON-Datei zweimal; Import mit unbekannter/neuer Formatversion; fehlerhafte bzw. unvollständige Datei; Abbruch während Import.
- Migration mit bereits vorhandenen Ausgaben, Regeln, Ausnahmen und Papierkorbobjekten.
- Betragsgrenzen, Rundungsfehler, Unicode in Händler/Notiz und leere optionale Werte.

Typische Agentenfehler, gegen die ausdrücklich getestet und überprüft wird: `Double` für Geld, Datum/Zeitpunkt-Verwechslung, ungetestete Monatsenden, Duplikate bei Wiederholungen, unabsichtliches Überschreiben von Historie, ausgelassene Migrationspfade, Diagramme mit abweichenden Filtern, Fake-Tests ohne relevante Assertions sowie UI-Tests, die nur Elemente finden statt Ergebnis und Persistenz zu prüfen.

## 10. Definition of Done

Ein Feature gilt erst als fertig, wenn alle folgenden Punkte erfüllt sind:

1. Akzeptanzkriterien und nicht-funktionale Anforderungen sind vollständig erfüllt.
2. Die Architekturgrenzen und relevanten ADRs sind eingehalten bzw. aktualisiert.
3. Produktivänderungen wurden vom Hauptagenten selbst oder, bei begründeter Delegation, von einem geeigneten Worker implementiert; Opus implementiert keinen Produktivcode.
4. Aussagekräftige Unit-, Integrations- und erforderliche UI-Tests existieren und laufen erfolgreich.
5. Edge Cases, Fehlerfälle, Migration und mögliche Regressionen wurden explizit geprüft.
6. Bei risikoreichen oder schwer reversiblen Paketen hat ein eigens beauftragter Opus-Reviewer unabhängig Anforderungen, Diff, Architektur, Tests und Testaussagekraft überprüft; bei normalen, klar begrenzten Paketen genügt die dokumentierte Selbstprüfung des Hauptagenten mit Tests, Diff-Prüfung und bekannten Grenzen.
7. Erforderliche Code-Kommentare und deutsche Dokumentation unter `docs/` sind aktualisiert.
8. Der Git-Diff ist auf unbeabsichtigte Änderungen geprüft; Arbeitsbaum und relevante Checks sind sauber dokumentiert.
9. Ein kleiner, logisch abgeschlossener, nachvollziehbar benannter Commit wurde erstellt. Keine destruktiven Git-Operationen ohne ausdrückliche Zustimmung.

## 11. Abhängigkeitsorientierte Roadmap

| Paket | Ziel und Voraussetzungen | Ergebnis/Akzeptanz | Arbeitsweise |
|---|---|---|---|
| P0 Projektgrundlage | Vor jedem Produktcode: Repo-Konventionen, Dokumentationsstruktur, Test-/Lint-Workflow, ADR-Vorlagen. | Reproduzierbare lokale Checks, deutsche Projektgrunddokumentation, keine App-Funktion. | Hauptagent implementiert allein, da Grundlage für alle folgenden Pakete; Opus-Review bei Bedarf, weil schwer reversibel. |
| P1 Architektur- und Datenmodellbasis | P0; ADR-001 bis ADR-008 konkretisieren. | Modellgrenzen, Migrationskonzept, Testdatenstrategie und Entscheidungsprotokolle stehen. | Hauptagent implementiert selbst wegen domänenübergreifender Entscheidungen; kein paralleler Produktcode. |
| P2 App-Skelett und Designsystem | P1. | iOS-26-Projekt (ADR-001), minimale Navigation, Hell/Dunkel, Bedienhilfen, deutsche Strings, keine Fachdaten als Attrappe. | Hauptagent implementiert selbst; optionale Delegation an einen Haiku-Worker, sobald die Schnittstellen zu P3 stabil sind und keine Dateiüberschneidung besteht. |
| P3 Lokale Persistenz und Migration | P1. | Persistenzadapter, atomare Transaktionen, Versionierung, Migrationstests. | Hauptagent implementiert selbst; hoher Datenrisikoanteil, nicht parallel zu widersprüchlichen Modelländerungen. |
| P4 Stammdaten und Einrichtungsablauf | P2 + P3. | Kategorien, Unterkategorien, Zahlungsquellen, Archivierung, Standarddaten, überspringbares Onboarding (**das Onboarding entfällt wieder in P9.1 Schritt 5**, siehe F-01 oben). | Hauptagent implementiert selbst; optionale Delegation an einen Haiku-Worker möglich, da klar abgegrenzt. |
| P5 Einmalige Ausgaben und Schnellerfassung | P2–P4. | Zwei-Schritt-Erfassung, Details, Händler-Vorschläge, Validierung, Rückgängig, Bearbeiten. | Hauptagent implementiert selbst; mehrere Schichten und hoher UX-Wert. |
| P6 Papierkorb, Backup und JSON | P3 + P5. | 30-Tage-Papierkorb, Sicherungsstände, vollständiger Export sowie sicherer Wiederherstellungs-/Merge-Import. | Hauptagent implementiert selbst; keine Abkürzungen bei Datenverlust. |
| P7 Wiederkehrende Fachlogik | P3–P5. | Versionierte Regeln, Erzeugung, Ausnahmen, Pausen, Kündigung, Monatsende, Vorschau und umfangreiche Tests. | Hauptagent implementiert selbst; kritisch und weitgehend sequenziell. |
| P8 Wiederkehrende UI | P2 + P7. | Regelverwaltung und verständliche kritische Dialoge; alle Fachfälle erreichbar. | Hauptagent implementiert selbst, nachdem P7 stabil ist; optionale Delegation an einen Haiku-Worker möglich. |
| P9 Übersicht, Suche und Auswertungen | P5 + P7. | Ein gemeinsamer Filterkontext, Kennzahlen, Listen, Diagramme und Drill-down. | Hauptagent implementiert selbst; kann parallel zu P8 laufen, wenn dafür ein Worker mit klar abgegrenzten, stabilen Abfragen und ohne Dateiüberschneidung eingesetzt wird. |
| P10 Sicherheit und Fehlerverhalten | P2 + P3 + P6. | Biometriesperre, Hintergrundschutz, datensparsame Logs, verständliche Fehler-/Wiederholungswege. | Hauptagent implementiert selbst; optionale Delegation an einen Haiku-Worker möglich, bei klaren Grenzen parallel zu P9. |
| P11 Qualitäts- und Geräteabnahme | P4–P10. | Regression, Accessibility, große Testdaten, reale iPhone-Prüfung, Migrations- und Backup-Durchlauf. | Hauptagent koordiniert Selbstprüfung; Opus-Review der unabhängigen Prüfung; gezielte Nachbesserung durch den Hauptagenten oder einen Worker. Keine Parallelität um ihrer selbst willen. |
| P12 Persönlicher iPhone-MVP | P11. | Dokumentierter Xcode-Installationsprozess, bekannte Grenzen der 7-Tage-Signierung, vollständiger JSON-Notfallpfad. | Hauptagent implementiert selbst, mit Opus-Review als schwer reversiblem Abschluss; optionale Delegation an einen Haiku-Worker für reine Konfiguration. |
| P13 Apple-Mitgliedschaft und CloudKit | Bewusste Kostenentscheidung nach stabiler lokaler Nutzung. | Private iCloud-Synchronisation, Mehrgeräte-Konflikttests, Datensicherheitsprüfung. | Hauptagent implementiert selbst; erst nach ADR-009 und separater Freigabe. |
| P14 iPad/macOS und TestFlight | P13; Synchronisierung stabil. | Adaptive Oberflächen, geräteübergreifende Abnahme, private Beta-Verteilung. | Hauptagent implementiert selbst; optionale Delegation an einen Haiku-Worker für klar abgegrenzte UI-Teilaufgaben. |
| P15 Erweiterungen | P14 oder nach separat priorisierten Bedarf. | CSV, Budgets, Erinnerungen, Sankey etc. jeweils mit eigener Spezifikation/ADR. | Hauptagent implementiert selbst; Delegation nur nach Aufwand und Unabhängigkeit der Teilaufgabe. |

## 12. Agentische Umsetzung

### Rollenmodell

- **Sonnet-Hauptagent (Normalfall):** plant im kleinen Rahmen, implementiert, testet, dokumentiert, prüft den eigenen Diff und committet ein klar abgegrenztes Arbeitspaket normalerweise selbst. Startet keine Subagents aus Gewohnheit.
- **Opus-Reviewer:** nur auf ausdrücklichen Auftrag als unabhängiger, lesender Reviewer bei riskanten oder schwer reversiblen Paketen (z. B. Persistenz, Import/Restore, Konfliktauflösung, Datenverlust-, Sicherheits- oder Architekturfragen). Kein Produktivcode, auch keine Kleinständerungen. Ergebnis ausschließlich `APPROVED`, `REVISION_REQUIRED` oder `REPLAN_REQUIRED`.
- **Haiku-Worker:** optional für einfache, klar abgegrenzte und unabhängige Teilaufgaben – kleine Implementierungen, Tests nach Vorgabe, Dokumentationsänderungen.
- **Sonnet-Worker:** optional, nur für eine große, wirklich unabhängige Parallelaufgabe ohne Dateiüberschneidung mit der eigenen Arbeit des Hauptagenten. Für ein zusammenhängendes Arbeitspaket implementiert der Hauptagent selbst.
- **Subagents:** Delegation ist die Ausnahme, kein Normalfall. Erlaubt ist genau ein manuell gestarteter Subagent je Bedarfsfall. Subagents dürfen niemals weitere Agents starten – keine Agentenketten.

### Auftragsschablone für jedes Paket

Jeder Auftrag enthält Ziel, fachlichen Kontext, explizite Nicht-Ziele, Voraussetzungen, betroffene Komponenten, Akzeptanzkriterien, erforderliche Tests, Dokumentationspflicht, erlaubten Änderungsumfang und erwarteten Commit. Bei Delegation berichtet der Worker dem Hauptagenten Risiken und offene Entscheidungen, statt sie stillschweigend zu entscheiden.

### Selbstprüfung und Opus-Review

1. Vor der Umsetzung: Paket gegen Abhängigkeiten, ADRs und MVP-Grenze prüfen.
2. Nach der Implementierung: Diff, Tests und Architektur durch Selbstprüfung des Hauptagenten gegenprüfen; Tests nicht nur ausführen, sondern fehlende Grenz- und Fehlerfälle identifizieren.
3. Bei riskanten oder schwer reversiblen Paketen: ausdrücklich einen Opus-Reviewer beauftragen, der Anforderungen, Diff, Architektur, Tests und Testaussagekraft unabhängig prüft.
4. Dokumentation, Migration, Datenschutz und Git-Status prüfen.
5. Bei Befund: gezielte Nachbesserung durch den Hauptagenten oder den ursprünglich beauftragten Worker; Opus schreibt keinen Produktivcode.
6. Erst danach committen.

## 13. Bereitstellung und Kosten

- Zu Beginn: kostenlose Installation über Xcode auf dem eigenen iPhone. Die Signierung muss periodisch erneuert werden; dies ist keine dauerhafte Verteilungsstrategie.
- Während dieser Phase sind lokale Daten, getestete Updates und JSON-Backup/-Restore zwingend, weil keine CloudKit-Synchronisation verfügbar ist.
- Später nach bewusster Kostenentscheidung: Apple Developer Program (laut Apple derzeit 99 USD pro Jahr bzw. lokaler Preis). Erst dann CloudKit und TestFlight planen.
- Kein öffentlicher App-Store-Release als Ziel. TestFlight dient ausschließlich der privaten, bequemen Beta-Nutzung; Builds haben eine begrenzte Laufzeit. Eine langfristige Distributionsentscheidung wird erst dann separat getroffen.

