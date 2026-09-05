# ADR-007: Datenhoheit, Sicherung und Wiederherstellung

- Status: Angenommen
- Datum: 12. August 2026
- Bezug: Produktspezifikation F-21, F-22, UC-10, Kapitel 7 und 13

## 1. Kontext und Problem

Solange die App über die kostenlose Xcode-Signierung installiert wird, gibt es keine CloudKit-Synchronisation und keine App-Store-Sicherung. Die einzige Kopie der Daten liegt im App-Container des iPhones. Wird die App gelöscht — versehentlich, oder weil eine abgelaufene Signierung dazu verleitet —, ist der gesamte Bestand weg.

Sicherung, Export und Wiederherstellung sind deshalb im MVP keine Komfortfunktion, sondern die einzige Absicherung gegen Totalverlust.

## 2. Anforderungen

- Vollständiger JSON-Export und -Import als Sicherung und Wiederherstellung.
- Import bietet „vollständig wiederherstellen" und „zusammenführen", zeigt die Wirkung vorher an und erzeugt zwingend vorher eine Sicherung.
- Maximal zehn lokale Sicherungsstände, maximal 30 Tage — je nachdem, was früher eintritt.
- Keine stille Überschreibung; kein Teilimport bei Fehlern.
- CSV folgt später.

## 3. Betrachtete Alternativen

1. **JSON mit Formatversion**, Sicherungen im Dateisystem, zusätzlich ein externer Zielordner.
2. **Nur In-App-Sicherungen** im App-Container, Export ausschließlich manuell.
3. **Automatischer Export jeder Sicherung** in einen zuvor gewählten Ordner.

## 4. Entscheidung

**4.1 Format.** Der Export ist eine einzelne JSON-Datei mit einem Kopf aus `formatVersion`, Erstellungszeitpunkt, App-Version und `geraeteID` (ADR-009), gefolgt von allen Entitäten inklusive Papierkorbobjekten und Grabsteinen. Die Datei ist vollständig: Ein Import in eine leere Installation muss den Zustand exakt rekonstruieren.

**4.2 Unbekannte Formatversion.** Ist die Formatversion neuer als die von der App unterstützte, wird die Datei vollständig abgelehnt, mit einer deutschen Meldung, die den Grund benennt. Es gibt keinen Teilimport und keinen Versuch, „so viel wie möglich" zu übernehmen.

**4.3 Sicherungen liegen außerhalb des Datenbestands.** Sicherungsdateien und ihr Manifest liegen im Dateisystem unter `Application Support/Sicherungen/`, nicht in der SwiftData-Datenbank. Das Manifest führt je Stand Zeitpunkt, Anlass, Dateiname, Formatversion und die Angabe, ob der Stand angeheftet ist.

**4.4 Aufbewahrung.** Ein Stand wird bereinigt, sobald eine der beiden Grenzen überschritten ist — mehr als zehn Stände oder älter als 30 Tage. **Ausnahme:** Die unmittelbar vor einem Import erzeugte Sicherung ist angeheftet und wird nie automatisch bereinigt.

**4.5 Externer Zielordner.** Zusätzlich zu den lokalen Ständen wählt die Person einmalig einen Zielordner in der Dateien-App (etwa im privaten iCloud Drive). Der Zugriff wird über ein sicherheitsbezogenes Lesezeichen dauerhaft gespeichert. Liegt der letzte externe Export mehr als 14 Tage zurück, weist die App ruhig und nicht blockierend darauf hin. Der Export in diesen Ordner geschieht auf Auslösung, nicht automatisch bei jeder Sicherung.

**4.6 Die beiden Modi des Imports.** Sie sind fachlich verschiedene Vorgänge und werden nicht gemeinsam behandelt. Gemeinsam ist ihnen nur dreierlei: Vorher wird zwingend eine Sicherung erzeugt (4.4), vorher wird die Wirkung angezeigt, und geschrieben wird in genau einem Speichervorgang — bei einem Fehler bleibt der vorherige Zustand vollständig erhalten.

**„Vollständig wiederherstellen" ist kein Zusammenführen.** Der Modus ersetzt den gesamten Nutzerbestand bewusst durch den Inhalt der Datei. Es findet kein Abgleich mit dem bisherigen lokalen Bestand statt, und es entstehen deshalb **keine inhaltlichen Konflikte**; die Regeln aus ADR-009 kommen nicht zur Anwendung. Die Wirkungsübersicht erklärt stattdessen den Ersetzungsvorgang: wie viele Datensätze der bisherige Bestand umfasst, wie viele die Datei enthält, aus welchem Zeitpunkt sie stammt und dass der bisherige Bestand vollständig entfällt. Der Rückweg ist die unmittelbar zuvor erzeugte, angeheftete Sicherung (4.4).

**„Zusammenführen" wendet ADR-009 an.** Nur dieser Modus vergleicht Fassungen, kann Konflikte erzeugen und benötigt Entscheidungen zwischen lokaler und eingehender Fassung. Seine Wirkungsübersicht weist neu, geändert, gelöscht, unverändert und **Konflikte** getrennt aus. Konflikte werden vor dem Schreiben zur Entscheidung vorgelegt (ADR-009, 4.6); ohne Entscheidung wird nichts überschrieben.

**4.6a Formatversion 2 und die Händlerlogos (P9.1 Schritt 8, ADR-011).** Die Sicherungsdatei führt seit Formatversion 2 die zusätzliche Top-Level-Liste `haendlerLogos` mit Händler-ID, Format, Kantenlänge, SHA-256-Prüfsumme und Base64-Bytes je Logo. Die Bytes liegen bewusst **außerhalb** der Händlerzeilen, weil `HaendlerRepository.alle(...)` von Filterleiste, Auswertung und Export aufgerufen wird und keine Bilddaten materialisieren darf. Formatversion 1 bleibt vollständig importierbar (das Feld wird über `decodeIfPresent(...) ?? []` gelesen), eine Formatversion-2-Datei ohne Logos ist gültig, und eine unbekannte höhere Version wird weiterhin vor jeder anderen Verarbeitung abgelehnt (4.2). Dass eine Formatversion-2-Datei von einer älteren App-Fassung nicht gelesen werden kann, ist bewusst akzeptiert.

**Die Logodateien folgen dem Datenbestand, sie sind nicht Teil seiner Transaktion.** 4.6 fordert „genau einen Speichervorgang" für den **Datenbestand**; Dateien im Dateisystem können daran nicht teilnehmen. Der Import läuft deshalb in vier Phasen: (1) alle eingehenden Bytes prüfen und in ein Arbeitsverzeichnis schreiben, ohne Datenbank und Live-Dateien zu berühren; (2) der unveränderte, atomare Datenbankimport; (3) nur nach dessen Erfolg die Dateien der tatsächlich gewinnenden Händlerfassungen übernehmen – bei „vollständig wiederherstellen" wird der bisherige Live-Bestand zuvor **verschoben, nicht gelöscht**; (4) Abgleich jeder Händlerzeile mit Deskriptor gegen ihre Datei und ein vollständiger, namentlicher Bericht. Ein Abbruch vor dem Commit lässt alles unverändert; ein Dateifehler danach rollt den Finanzbestand **nicht** zurück, sondern erscheint im Bericht und ist durch einen erneuten Import derselben Sicherung vollständig behebbar. Die Begründung dieser bewussten Abweichung von der sonst durchgängigen Alles-oder-nichts-Linie steht in ADR-011: Ein Bild ist reproduzierbar wiederherstellbar, der Datenbestand nicht.

**4.6b Größenwirkung der Formatversion 2 auf angeheftete Stände – geprüft und beziffert (Opus-Review B-9).**

Auch die vor jedem Import zwingend erzeugte, dauerhaft **angeheftete** Sicherung (4.4) enthält seit Formatversion 2 sämtliche Logos als Base64 – rund ein Drittel mehr als die Rohbytes. Die konkrete Grenze je Stand ergibt sich unmittelbar aus den bereits festgelegten Bildgrenzen (P9.1-Akzeptanzmatrix E-5: 512×512, JPEG, höchstens 256 KB je Datei; weiches Gesamtbudget 300 Logos):

| Fall | Rohbytes | Sicherungsdatei mit Base64 |
|---|---|---|
| Typisch (30–60 KB je Logo, 300 Händler) | ~13 MB | **~24 MB** (Schätzung aus E-4) |
| Worst Case an der harten Grenze (256 KB × 300) | ~77 MB | **~102 MB** |

**Diese Größe ist nicht reduzierbar, ohne den Zweck aufzugeben.** Die Vor-Import-Sicherung ist der Rückweg für genau den Import, der gleich läuft; eine Sicherung ohne Bilder wäre kein vollständiger Rückweg, und ein späteres Zurückspielen ließe die Logos endgültig fehlen. Der Inhalt ist damit akzeptanzkonform festgelegt und wird nicht beschnitten.

**Was die Größe zusätzlich verschärft und hier ausdrücklich benannt ist:** Je Import entsteht ein solcher Stand, angeheftete Stände sind von beiden Aufbewahrungsgrenzen ausgenommen (4.4), und die Sicherungsansicht bietet derzeit **keinen** Weg, einen Stand zu lösen oder zu löschen – die Verträge `SicherungsVerwaltung.loesen(id:)` und `loeschen(id:)` existieren seit P6, sind aber nicht in der Oberfläche verdrahtet. Die Summe über alle Stände ist deshalb heute nur durch die Anzahl der tatsächlich durchgeführten Importe begrenzt, nicht durch eine Regel.

**Bewertung.** Für den vorgesehenen Gebrauch ist das tragbar: Importe sind seltene Ausnahmevorgänge (Wiederherstellung nach Verlust, Übernahme von einem anderen Gerät), keine Routine. Eine Aufbewahrungsregel eigens für angeheftete Stände oder eine Verwaltungsmöglichkeit in der Oberfläche wäre eine **Produktentscheidung an 4.4** – dort ist die Ausnahme von der Aufbewahrung ausdrücklich und begründet festgelegt (»Bemerkt die Person erst später, dass ein Merge-Import Daten verändert hat, wäre der Rückweg verschlossen«). Sie wird deshalb hier **nicht** eigenmächtig getroffen, sondern als benannte Folgearbeit geführt.

**Konkreter Auslöser für eine erneute Bewertung:** sobald entweder mehr als fünf angeheftete Vor-Import-Stände zusammenkommen oder der Sicherungsordner 500 MB überschreitet. Beides ist am Gerät ablesbar; bis dahin bleibt die Ausnahme aus 4.4 unverändert gültig.

**4.7 Installationszustand beim Import.** `geraeteID` und `lokalerZaehler` gehören zur Installation, nicht zum Nutzerinhalt (ADR-009, 4.2). Sie bleiben in **beiden** Modi erhalten: Die `geraeteID` wird nie übernommen, auch wenn die Datei die `geraeteID` eines anderen Geräts im Kopf führt. Der `lokalerZaehler` wird in beiden Modi mindestens auf die höchste importierte Revision angehoben — nach einer vollständigen Wiederherstellung ebenso wie nach einem Zusammenführen —, damit spätere lokale Änderungen verlässlich über allem liegen, was der Bestand mitbringt.

## 5. Begründung

**Zu 4.3** — dies ist der wichtigste Punkt dieser ADR: Lägen `BackupSnapshot` und `ImportSession` als Entitäten in derselben Datenbank, würde eine vollständige Wiederherstellung den Bestand ersetzen und dabei das Verzeichnis aller Sicherungen sowie die Import-Historie mitlöschen. Nach dem Wiederherstellen eines alten Stands wüsste die App nichts mehr von den neueren Sicherungen, die noch auf der Platte liegen — genau in der Situation, in der man sie am dringendsten braucht. Sicherungsverwaltung muss deshalb außerhalb des gesicherten Gegenstands liegen.

**Zu 4.4:** Die Aufbewahrungsregel würde ohne Ausnahme die vor einem Import erzeugte Sicherheitskopie nach 30 Tagen entfernen. Bemerkt die Person erst später, dass ein Merge-Import Daten verändert hat, wäre der Rückweg verschlossen.

**Zu 4.5:** Die Antwort auf die Frage „Wo liegen die Daten, wenn das iPhone verloren geht?" darf nicht „im App-Container" lauten. Ein automatischer Export bei jeder Sicherung wurde bewusst verworfen: Er würde unverschlüsselte Klartextkopien ohne erneute Nachfrage in iCloud Drive schreiben; die Erinnerung erhält die bewusste Entscheidung, ohne sie zu erzwingen.

**Zu 4.2:** Ein toleranter Import ist bei Finanzdaten die schlechtere Wahl. Ein teilweise übernommener Bestand ist schwerer zu erkennen und zu reparieren als eine klare Ablehnung.

**Zu 4.6 — warum die beiden Modi getrennt beschrieben sind.** „Vollständig wiederherstellen" und „Zusammenführen" beantworten verschiedene Fragen. Die Wiederherstellung ist die Antwort auf „Ich will den Stand von damals zurück" — hier ist das Ersetzen des bisherigen Bestands die ausdrücklich gewünschte Wirkung und kein Konflikt, den es aufzulösen gälte. Würde die Wiederherstellung Fassungen vergleichen und Entscheidungen verlangen, wäre sie im Ernstfall unbenutzbar und ihre Wirkung nicht mehr vorhersagbar. Die Absicherung liegt an anderer Stelle: in der zwingenden, angehefteten Sicherung unmittelbar davor und in einer Wirkungsübersicht, die den Umfang des Ersetzens klar benennt, statt ihn als Zusammenführung zu tarnen.

**Zu 4.7:** Der Installationszustand ist kein Nutzerinhalt. Würde er aus der Datei übernommen, hätten nach einer Wiederherstellung zwei Installationen dieselbe `geraeteID` — womit parallele Änderungen nicht mehr unterscheidbar wären (ADR-009, 4.5). Bliebe umgekehrt der Zähler nach einer Wiederherstellung stehen, erhielten spätere lokale Änderungen Revisionen unterhalb der wiederhergestellten Fassungen und würden bei einem späteren Abgleich verlieren.

JSON wurde CSV vorgezogen, weil verschachtelte Strukturen — Regelversionen, Vorkommnisse, Ausnahmen — in CSV nur verlustbehaftet abbildbar sind. CSV bleibt als spätere Auswertungshilfe vorgesehen, nicht als Sicherungsformat.

## 6. Konsequenzen

- Der Export enthält vollständige Finanzdaten im Klartext. Beim Export weist die App ausdrücklich darauf hin und empfiehlt eine sichere Ablage. Eine Passwortverschlüsselung ist eine spätere Option (ADR-008).
- Die Sicherungsverwaltung erhält eine eigene Schnittstelle im Fachdomänen-Paket und arbeitet dateibasiert, damit sie unabhängig von SwiftData testbar ist.
- Pflichttestfälle: Rundlauf Export/Import, zweimaliger Import derselben Datei, unbekannte und fehlerhafte Formatversion, unvollständige Datei, Abbruch während des Imports, Aufbewahrungsgrenzen an beiden Rändern, angeheftete Sicherung bleibt erhalten, Wiederherstellung mit vorhandenen Papierkorbobjekten und Grabsteinen.
- Pflichttestfälle zur Modus-Trennung: Eine vollständige Wiederherstellung erzeugt **keine** Konfliktvorlage, auch wenn der lokale Bestand abweichende Fassungen derselben UUIDs enthält; sie hinterlässt exakt den Inhalt der Datei. Die `geraeteID` der Installation ist nach beiden Modi unverändert. Der `lokalerZaehler` liegt nach beiden Modi mindestens auf der höchsten importierten Revision, und eine unmittelbar danach vorgenommene lokale Änderung gewinnt gegen jede importierte Fassung.
- Der vollständige JSON-Pfad ist zugleich der Ausweichweg für einen möglichen Persistenzwechsel (ADR-003).

## 7. Spätere Änderungsmöglichkeiten

Passwortgeschützte Exporte, CSV-Export und -Import sowie eine automatische Sicherung nach Zeitplan sind vorgesehen und erweitern diese Entscheidung, ohne das Format zu brechen — die `formatVersion` ist genau dafür vorhanden.
