# ADR-003: Lokale Persistenz und Migration

- Status: Angenommen
- Datum: 12. August 2026
- Bezug: Produktspezifikation Kapitel 5, 8, 9, UC-11 und nicht-funktionale Anforderungen „Offline", „Zuverlässigkeit", „Erweiterbarkeit"

## 1. Kontext und Problem

Alle Daten liegen im MVP ausschließlich lokal auf dem Gerät. Es gibt keine Cloud-Kopie, die einen Fehler auffangen könnte. Gleichzeitig wird die App während der kostenlosen Xcode-Signierung häufig neu installiert, sodass Schemaänderungen und Migrationen ein regelmäßiger Vorgang sind.

Zu entscheiden ist, welche Persistenztechnologie eingesetzt wird und wie Schemaänderungen sicher und prüfbar bleiben.

## 2. Anforderungen

- Speichervorgänge sind atomar: entweder der vorherige Zustand oder die vollständige Änderung, nie ein Teilzustand.
- Listen, Filter und Auswertungen bleiben bei mehreren Jahren Daten flüssig (Zielwerte siehe ADR-010 und Kapitel 9 der Spezifikation).
- Ein App-Update darf vorhandene Daten nicht verlieren; mindestens eine Vorgängerversion wird im Test simuliert (UC-11).
- Die spätere CloudKit-Synchronisation darf keine erneute Modellierung erzwingen (ADR-004).
- Die Fachlogik muss ohne laufende Datenbank testbar bleiben.

## 3. Betrachtete Alternativen

1. **SwiftData** mit versionierten Schemata und Migrationsplan.
2. **Core Data** direkt, mit manuell gepflegten Modellversionen.
3. **SQLite über GRDB** mit selbst geschriebenen Migrationen.

## 4. Entscheidung

Die lokale Persistenz wird mit **SwiftData** umgesetzt. Der Zugriff erfolgt ausschließlich über Repository-Protokolle, die im Fachdomänen-Paket definiert und im Persistenz-Target implementiert werden. Kein SwiftData-Typ verlässt die Persistenzschicht; die Fachlogik kennt nur Domänen-Wertetypen.

Für Migrationen gilt:

- Jede Schemaänderung erzeugt eine neue `VersionedSchema` mit fortlaufender Nummer.
- Migrationsschritte werden in einem `SchemaMigrationPlan` explizit deklariert, auch wenn sie automatisch möglich wären.
- Zu jeder veröffentlichten Schemaversion wird ein kleiner **Fixture-Store** im Repository abgelegt (Ausgaben, Regeln, Ausnahmen, Papierkorbobjekte). Ein Migrationstest lädt jeden dieser Stände und prüft nach der Migration die Datenwerte — nicht nur, dass das Öffnen gelingt.
- Vor einer Migration erzeugt die App eine Sicherung (ADR-007).

## 5. Begründung

SwiftData ist die für iOS 26 vorgesehene Technologie, entfällt als externe Abhängigkeit und arbeitet nahtlos mit SwiftUI zusammen. Core Data böte reifere Migrationswerkzeuge, aber deutlich mehr Zeremonie; GRDB brächte eine externe Abhängigkeit und vollständig manuelle Migrationen ohne Gegenwert für eine Ein-Personen-App.

Der eigentliche Risikoausgleich liegt nicht in der Technologiewahl, sondern in der **Repository-Grenze**: Weil die Fachlogik keine SwiftData-Typen kennt, bleibt ein späterer Technologiewechsel auf die Persistenzschicht begrenzt statt das gesamte Projekt zu erfassen. Diese Grenze ist zugleich die Voraussetzung dafür, dass sich Wiederholungs-, Auswertungs- und Zusammenführungslogik ohne Datenbank deterministisch testen lassen.

Explizite Migrationsschritte werden auch für triviale Änderungen deklariert, weil eine automatische Migration andernfalls unbemerkt Daten verwerfen kann — etwa beim Entfernen eines Attributs.

## 6. Konsequenzen

- Das Schema unterliegt ab der ersten Version den CloudKit-Auflagen aus ADR-004: keine `@Attribute(.unique)`, keine Pflichtattribute ohne Vorgabewert, keine Pflichtbeziehungen, keine `.deny`-Löschregeln. Eindeutigkeit wird stattdessen in der Repository-Schicht durchgesetzt und durch Tests belegt.
- Schreibvorgänge, die fachlich zusammengehören (etwa die Nacherzeugung wiederkehrender Termine), laufen in genau einem Speichervorgang; ein Fehler führt zum vollständigen Verwerfen.
- Persistenztests laufen gegen einen In-Memory-Container und benötigen keinen Simulator.
- Der Fixture-Store jeder Version verbleibt dauerhaft im Repository; das ist bewusst in Kauf genommener Ballast zugunsten echter Migrationstests.

## 7. Spätere Änderungsmöglichkeiten

Sollte sich SwiftData bei einer konkreten Migration als untragfähig erweisen — etwa weil eine benötigte Umformung nicht ausdrückbar ist —, ist der Ausweichpfad: Persistenz-Target auf Core Data oder GRDB umstellen, Repository-Protokolle unverändert lassen, Daten über den vollständigen JSON-Export aus ADR-007 überführen. Dieser Pfad ist der Grund, warum Export und Import bereits im MVP und nicht später umgesetzt werden.
