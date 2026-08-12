# ADR-004: Synchronisationsstrategie

- Status: Angenommen
- Datum: 12. August 2026
- Bezug: Produktspezifikation Kapitel 3, 7, 8, 13 und nicht-funktionale Anforderung „Erweiterbarkeit"

## 1. Kontext und Problem

Die spätere private Synchronisation zwischen iPhone, iPad und Mac ist ein erklärtes Produktziel, aber weder Teil des MVP noch derzeit technisch möglich: CloudKit setzt eine kostenpflichtige Apple-Developer-Mitgliedschaft voraus, die bewusst noch nicht erworben wurde.

Die Gefahr ist nicht, dass Synchronisation zu spät kommt, sondern dass das MVP-Schema sie später unnötig teuer macht.

## 2. Anforderungen

- Kein eigenes Backend, keine Website als Funktionsvoraussetzung, keine externen Produktdienste.
- Daten liegen später ausschließlich in der privaten iCloud-Datenzone der angemeldeten Apple-ID.
- Keine Kernaktion wartet auf Synchronisation; Erfassung und Auswertung bleiben offline vollständig nutzbar.
- Offline auf mehreren Geräten erstellte unterschiedliche Ausgaben müssen beide erhalten bleiben.
- Löschungen dürfen nicht durch verspätete ältere Kopien wiederauferstehen.

## 3. Betrachtete Alternativen

1. **CloudKit später ergänzen, Schema aber ab v1 CloudKit-tauglich halten.**
2. **CloudKit-Auflagen ignorieren** und das Schema bei Einführung migrieren.
3. **Eigenes Backend** oder ein Fremdanbieter-Dienst.

## 4. Entscheidung

CloudKit wird erst nach bewusster Kostenentscheidung eingeführt (Paket P13), ausschließlich in der privaten iCloud-Zone. Ein eigenes Backend ist dauerhaft ausgeschlossen.

**Das SwiftData-Schema hält ab der ersten Version die CloudKit-Auflagen ein:**

- kein `@Attribute(.unique)`,
- alle Attribute besitzen einen Vorgabewert oder sind optional,
- alle Beziehungen sind optional und besitzen eine inverse Beziehung,
- keine `.deny`-Löschregeln,
- jede Entität trägt UUID, Erstell- und Änderungszeitpunkt, Änderungskennung (ADR-009) und, wo nötig, eine Löschmarkierung.

Fachliche Eindeutigkeit — insbesondere der Schlüssel (Serie, Fälligkeitsdatum) aus ADR-005 — wird in der Repository-Schicht durchgesetzt und durch Tests belegt, nicht durch eine Datenbank-Zusicherung.

## 5. Begründung

Ein mit CloudKit synchronisierter SwiftData-Store akzeptiert die genannten Konstrukte nicht. Werden sie im MVP verwendet, ist bei Einführung der Synchronisation eine Migration des gesamten Bestands nötig — genau zu dem Zeitpunkt, an dem erstmals mehrere Geräte im Spiel sind und ein Fehler am schwersten zu korrigieren wäre. Die Auflagen jetzt einzuhalten kostet dagegen nur den Verzicht auf eine Datenbank-Zusicherung, die ohnehin durch Repository-Logik ersetzt werden muss, weil Eindeutigkeit hier fachlich (Serie plus Fälligkeitsdatum) und nicht technisch definiert ist.

Ein eigenes Backend würde Betriebskosten, Datenschutzpflichten und eine Angriffsfläche für sehr persönliche Finanzdaten schaffen — ohne jeden Vorteil gegenüber der privaten iCloud-Zone, in der ausschließlich die Eigentümerin bzw. der Eigentümer Zugriff hat.

## 6. Konsequenzen

- Der Verlust der Datenbank-Eindeutigkeit muss durch Tests aufgefangen werden: doppelte Erzeugung, gleichzeitige Läufe und wiederholte Importe gehören zu den Pflichtfällen in P6 und P7.
- Die Zusammenführungslogik aus ADR-009 wird bereits für den JSON-Merge-Import gebaut und später von CloudKit wiederverwendet. Sie wird deshalb frei von CloudKit-Typen gehalten.
- Bis zur Einführung von CloudKit ist der JSON-Export der einzige Weg, Daten auf ein zweites Gerät zu bringen (ADR-007).
- Vor P13 sind Mehrgeräte-Konflikttests und eine erneute Datenschutzprüfung erforderlich.

## 7. Spätere Änderungsmöglichkeiten

Die Einführung von CloudKit erfolgt als eigenes Paket mit eigener Freigabe. Diese ADR wird dann um die konkrete Zonen-, Abonnement- und Fehlerbehandlungsstrategie erweitert. Eine Synchronisation über einen anderen Anbieter würde diese Entscheidung ersetzen und eine neue ADR erfordern.
