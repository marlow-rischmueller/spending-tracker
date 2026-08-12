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

**4.6 Modus des Imports.** „Vollständig wiederherstellen" ersetzt den Bestand; „Zusammenführen" wendet die Regeln aus ADR-009 an. Beide Modi zeigen vorher eine Wirkungsübersicht (Anzahl neu, geändert, gelöscht, unverändert sowie **Konflikte**) und laufen als ein einziger Speichervorgang: Bei einem Fehler bleibt der vorherige Zustand vollständig erhalten. Konflikte werden vor dem Schreiben zur Entscheidung vorgelegt (ADR-009, 4.6); ohne Entscheidung wird nichts überschrieben.

Beide Modi heben zudem den logischen Zähler der Installation an (ADR-009, 4.4). Die `geraeteID` der Installation wird dabei nicht verändert, auch wenn die Datei die `geraeteID` eines anderen Geräts im Kopf führt.

## 5. Begründung

**Zu 4.3** — dies ist der wichtigste Punkt dieser ADR: Lägen `BackupSnapshot` und `ImportSession` als Entitäten in derselben Datenbank, würde eine vollständige Wiederherstellung den Bestand ersetzen und dabei das Verzeichnis aller Sicherungen sowie die Import-Historie mitlöschen. Nach dem Wiederherstellen eines alten Stands wüsste die App nichts mehr von den neueren Sicherungen, die noch auf der Platte liegen — genau in der Situation, in der man sie am dringendsten braucht. Sicherungsverwaltung muss deshalb außerhalb des gesicherten Gegenstands liegen.

**Zu 4.4:** Die Aufbewahrungsregel würde ohne Ausnahme die vor einem Import erzeugte Sicherheitskopie nach 30 Tagen entfernen. Bemerkt die Person erst später, dass ein Merge-Import Daten verändert hat, wäre der Rückweg verschlossen.

**Zu 4.5:** Die Antwort auf die Frage „Wo liegen die Daten, wenn das iPhone verloren geht?" darf nicht „im App-Container" lauten. Ein automatischer Export bei jeder Sicherung wurde bewusst verworfen: Er würde unverschlüsselte Klartextkopien ohne erneute Nachfrage in iCloud Drive schreiben; die Erinnerung erhält die bewusste Entscheidung, ohne sie zu erzwingen.

**Zu 4.2:** Ein toleranter Import ist bei Finanzdaten die schlechtere Wahl. Ein teilweise übernommener Bestand ist schwerer zu erkennen und zu reparieren als eine klare Ablehnung.

JSON wurde CSV vorgezogen, weil verschachtelte Strukturen — Regelversionen, Vorkommnisse, Ausnahmen — in CSV nur verlustbehaftet abbildbar sind. CSV bleibt als spätere Auswertungshilfe vorgesehen, nicht als Sicherungsformat.

## 6. Konsequenzen

- Der Export enthält vollständige Finanzdaten im Klartext. Beim Export weist die App ausdrücklich darauf hin und empfiehlt eine sichere Ablage. Eine Passwortverschlüsselung ist eine spätere Option (ADR-008).
- Die Sicherungsverwaltung erhält eine eigene Schnittstelle im Fachdomänen-Paket und arbeitet dateibasiert, damit sie unabhängig von SwiftData testbar ist.
- Pflichttestfälle: Rundlauf Export/Import, zweimaliger Import derselben Datei, unbekannte und fehlerhafte Formatversion, unvollständige Datei, Abbruch während des Imports, Aufbewahrungsgrenzen an beiden Rändern, angeheftete Sicherung bleibt erhalten, Wiederherstellung mit vorhandenen Papierkorbobjekten und Grabsteinen.
- Der vollständige JSON-Pfad ist zugleich der Ausweichweg für einen möglichen Persistenzwechsel (ADR-003).

## 7. Spätere Änderungsmöglichkeiten

Passwortgeschützte Exporte, CSV-Export und -Import sowie eine automatische Sicherung nach Zeitplan sind vorgesehen und erweitern diese Entscheidung, ohne das Format zu brechen — die `formatVersion` ist genau dafür vorhanden.
