# ADR-009: Konflikt- und Zusammenführungsstrategie

- Status: Angenommen
- Datum: 12. August 2026
- Bezug: Produktspezifikation F-10, F-21, UC-08, UC-10, Kapitel 8 („Spätere Synchronisation")

## 1. Kontext und Problem

Zwei Vorgänge müssen entscheiden, welche von zwei Fassungen derselben Entität gilt: der Merge-Import einer JSON-Sicherung (F-21, bereits im MVP) und später die CloudKit-Synchronisation zwischen mehreren Geräten (ADR-004). Beide stehen vor derselben Frage, und beide dürfen Daten weder still verlieren noch still wiederauferstehen lassen.

Die Prüfung der Spezifikation hat drei Lücken ergeben: Die Zusammenführungsregeln waren nicht definiert, das Verhältnis von Papierkorb und Löschmarkierung war unklar, und für gleichzeitige Änderungen fehlte ein tragfähiges Ordnungskriterium.

## 2. Anforderungen

- Offline auf mehreren Geräten erstellte unterschiedliche Ausgaben bleiben beide erhalten.
- Konflikte an derselben Entität werden nach einer klar definierten Regel aufgelöst; unklare Fälle werden sichtbar vorgelegt statt still entschieden.
- Löschungen dürfen nicht durch verspätete ältere Kopien wiederauferstehen.
- Eine Wiederherstellung aus dem Papierkorb darf nicht durch eine ältere Löschung wieder rückgängig gemacht werden.
- Kein Teilimport; die Wirkung ist vor dem Import sichtbar.

## 3. Betrachtete Alternativen

1. **Datensatzweises „neueste Änderung gewinnt"** mit einer geräteübergreifend eindeutigen Änderungskennung.
2. **Feldweises Mischen** der beiden Fassungen.
3. **Jeden Konflikt der Person vorlegen.**
4. Als Ordnungskriterium: reiner Zeitstempel · nur eine lokale Revisionsnummer · **Revision, Zeitstempel und Geräte-Kennung gemeinsam**.

## 4. Entscheidung

**4.1 Identität.** Die einzige Identität einer Entität ist ihre UUID. Es findet kein Abgleich über Namen, Beträge oder andere Inhalte statt. Zwei Datensätze mit verschiedenen UUIDs sind zwei Datensätze — auch wenn sie identisch aussehen.

**4.2 Änderungskennung.** Jede Installation erzeugt beim ersten Start eine stabile `geraeteID` (UUID). Sie wird lokal gehalten und **niemals durch einen Import überschrieben**. Jede Entität führt eine Änderungskennung aus drei Teilen:

| Teil | Bedeutung |
|---|---|
| `revision` | lokal vergebener, bei jeder Änderung erhöhter Zähler |
| `geaendertAm` | Zeitpunkt der Änderung |
| `geraeteID` | Installation, die diese Änderung geschrieben hat |

**4.3 Vergleichsregel.** Bei gleicher UUID gewinnt genau eine Fassung **vollständig**; es wird nie feldweise gemischt. Verglichen wird in dieser Reihenfolge:

1. höhere `revision`,
2. bei Gleichstand jüngeres `geaendertAm`,
3. bei erneutem Gleichstand die größere `geraeteID`.

Die dritte Stufe ist ein reiner Schiedsrichter ohne fachliche Bedeutung. Sie ist notwendig, weil die Entitäts-UUID hier nicht helfen kann — sie ist bei beiden Kandidaten zwangsläufig identisch — und liefert auf allen beteiligten Geräten dasselbe Ergebnis.

**4.4 Lamport-Regel.** Übernimmt eine Installation eine fremde Fassung, setzt sie die lokale Revision dieser Entität auf `max(lokal, fremd) + 1`. Ohne diese Regel würde eine Installation mit niedrigem Zählerstand dauerhaft gegen eine mit hohem verlieren — auch bei später vorgenommenen Änderungen.

**4.5 Papierkorb und Grabstein sind zwei verschiedene Dinge.**

- `geloeschtAm` markiert eine Entität als im Papierkorb: wiederherstellbar, 30 Tage sichtbar, weiterhin vollständig vorhanden.
- Ein **Grabstein** (UUID, Entitätstyp, Änderungskennung) entsteht erst bei der endgültigen Bereinigung nach 30 Tagen. Er überdauert den Inhalt, wird exportiert und nimmt am Vergleich aus 4.3 teil wie jede andere Fassung.

**4.6 Wiederherstellung gegen Grabstein.** Eine Wiederherstellung aus dem Papierkorb setzt `geloeschtAm` zurück und schreibt eine neue, höhere Revision. Existiert lokal bereits ein Grabstein für dieselbe UUID, wird er durch diese neuere Änderung überstimmt und entfernt. Umgekehrt darf ein später eintreffender **älterer** Grabstein eine wiederhergestellte Entität nicht erneut löschen. Beide Richtungen sind Pflichttestfälle.

**4.7 Sichtbarkeit.** Vor jedem Merge-Import zeigt die App eine Wirkungsübersicht: wie viele Datensätze neu hinzukommen, wie viele ersetzt werden, wie viele durch Grabsteine entfernt werden und wie viele unverändert bleiben. Der Import läuft als ein einziger Speichervorgang.

## 5. Begründung

**Zu 4.2 und 4.3:** Ein reiner Zeitstempel ist als alleiniges Ordnungskriterium untauglich, weil Geräteuhren abweichen und eine Änderung dadurch scheinbar vor einer früheren liegt. Eine reine Revisionsnummer ist untauglich, weil sie pro Installation vergeben wird und damit nicht global eindeutig ist: Zwei Geräte können unabhängig voneinander die Revision 5 schreiben. Die Kombination löst beides — die Revision bildet die kausale Reihenfolge innerhalb einer Installation ab, der Zeitstempel ordnet zwischen Installationen, und die `geraeteID` garantiert, dass der Restfall überhaupt entscheidbar ist.

Entscheidend ist dabei nicht, *welche* Fassung im Gleichstand gewinnt, sondern dass **beide Geräte dieselbe wählen**. Wäre die Regel nicht deterministisch, würden zwei Geräte dauerhaft auseinanderlaufen und sich gegenseitig überschreiben.

**Zu 4.3, kein feldweises Mischen:** Ein feldweiser Merge könnte einen Betrag aus der einen und ein Datum aus der anderen Fassung übernehmen und so eine Ausgabe erzeugen, die es nie gegeben hat. Bei Finanzdaten ist eine nachvollziehbar verlorene Änderung besser als ein still erfundener Datensatz.

**Zu 4.5:** Die Spezifikation verlangt an einer Stelle die endgültige Bereinigung nach 30 Tagen und an anderer Stelle synchronisierbare Löschmarkierungen. Beides zugleich geht nur, wenn nach der Bereinigung ein kleiner Rest zurückbleibt. Ohne Grabstein bringt der Merge-Import einer älteren Sicherung sämtliche gelöschten Ausgaben zurück — und zwar lautlos, weil sie in der Zieldatenhaltung schlicht fehlen und deshalb wie Neuanlagen aussehen.

**Zu 4.6:** Der Fall ist real: Ein Bestand wird importiert, in dem eine Ausgabe bereits endgültig bereinigt war, während sie lokal noch im Papierkorb liegt und wiederhergestellt wird. Ohne ausdrückliche Regel entscheidet der Zufall der Verarbeitungsreihenfolge darüber, ob die Wiederherstellung Bestand hat.

Alternative 3 (jeden Konflikt vorlegen) wurde für die Regelfälle verworfen: Bei einem Import mit tausenden Datensätzen wäre das unbedienbar. Sie bleibt aber für Fälle vorgesehen, die die Regel nicht eindeutig auflöst — etwa eine unbekannte Entitätsart oder eine verletzte Beziehung.

## 6. Konsequenzen

- Die Zusammenführungslogik wird als eigenständige, testbare Einheit im Fachdomänen-Paket gebaut — ohne CloudKit- und ohne SwiftData-Typen — und in P6 vom Import, später in P13 von der Synchronisation genutzt.
- Jede schreibende Operation muss die Änderungskennung fortschreiben. Das ist eine Zusicherung der Repository-Schicht, nicht der Aufrufer.
- Die `geraeteID` gehört nicht zum Nutzerinhalt und wird beim vollständigen Wiederherstellen nicht übernommen.
- Pflichttestfälle: gleiche Revision bei unterschiedlichem Zeitstempel · gleiche Revision und gleicher Zeitstempel bei unterschiedlicher `geraeteID`, geprüft in **beiden** Vergleichsrichtungen mit identischem Ergebnis · Änderung nach einer Übernahme (Lamport-Regel) · Grabstein gegen ältere Änderung · Grabstein gegen neuere Wiederherstellung · zweimaliger Import derselben Datei ohne Wirkung beim zweiten Mal.

## 7. Spätere Änderungsmöglichkeiten

Bei Einführung von CloudKit (P13) wird diese ADR um das Verhalten bei Teilübertragungen, Netzfehlern und Wiederholungen ergänzt. Eine feinere, feldweise Auflösung für ausgewählte Felder bleibt möglich, erfordert aber eine bewusste Entscheidung und eine Oberfläche, die das Ergebnis sichtbar macht.
