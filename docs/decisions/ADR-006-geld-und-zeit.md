# ADR-006: Geld- und Datumsmodell

- Status: Angenommen
- Datum: 12. August 2026
- Bezug: Produktspezifikation F-03, Kapitel 5 („Modellierungsgrundsätze"), Kapitel 9

## 1. Kontext und Problem

Geldbeträge und Kalenderdaten sind die beiden Werte, an denen eine Finanz-App am leichtesten unbemerkt falsch wird: Fließkommazahlen verlieren Cent, und ein als Zeitpunkt gespeichertes Datum verschiebt sich bei Zeitzonenwechsel oder Sommerzeitumstellung um einen Tag. Beide Fehler fallen erst in Summen und Monatsauswertungen auf, oft Wochen später.

## 2. Anforderungen

- Beträge in Euro, centgenau, ohne Rundungsverluste; 0 EUR und negative Beträge sind ungültig.
- Darstellung im deutschen Euroformat.
- Das Datum einer Ausgabe ist ein lokales Kalenderdatum, kein Zeitpunkt.
- Wiederholungsregeln verwenden lokale Kalenderregeln; ein Zeitzonenwechsel darf keine Verschiebung auslösen.
- Monats- und Jahresenden inklusive Schaltjahren müssen deterministisch testbar sein.

## 3. Betrachtete Alternativen

Für Geld: `Double` · `Decimal` · **ganzzahlige Cent**.
Für Datum: `Date` als Zeitpunkt · `DateComponents` · **eigener Wertetyp `Kalendertag`**.

## 4. Entscheidung

**Geld** wird als `Geldbetrag` modelliert, ein Wertetyp über ganzzahligen Cent in `Int64`. Gültiger Bereich: 1 bis 9.999.999.999 Cent. Arithmetik findet ausschließlich auf ganzen Cent statt; Formatierung und Eingabeauswertung nutzen das deutsche Euroformat über `FormatStyle` mit fest gesetzter Locale `de_DE`. Das Währungsfeld bleibt im Modell erhalten, ist aber konstant EUR und wird per Validierung erzwungen.

**Datum** wird als `Kalendertag` modelliert — ein Wertetyp aus Jahr, Monat und Tag ohne Uhrzeit und ohne Zeitzone. Persistiert wird er als `Date` auf Mitternacht **UTC**, damit Sortierung und Bereichsabfragen in der Datenbank funktionieren; die Umwandlung findet ausschließlich an der Repository-Grenze statt. Ein `Kalendertag` wird nie mit der lokalen Zeitzone gerendert.

**Zeit als Abhängigkeit:** Die Fachlogik greift nie direkt auf `Date()` oder `Calendar.current` zu. Stattdessen werden ein `Uhr`-Protokoll (`heute() -> Kalendertag`) und ein `KalenderProvider` injiziert. In Tests werden feste Werte gesetzt.

## 5. Begründung

`Double` ist für Geld ausgeschlossen, weil 0,1 nicht exakt darstellbar ist und sich Fehler über Summen hinweg anhäufen. `Decimal` wäre korrekt, ist aber in Vergleichen und Persistenz umständlicher als ein Integer und lädt dazu ein, Zwischenergebnisse mit Nachkommastellen zu erzeugen. Ganze Cent machen jede Rundungsentscheidung zu einer bewussten Codezeile.

Beim Datum ist die eigentliche Falle nicht die Speicherung, sondern die Vermischung: Sobald irgendwo ein Zeitpunkt entsteht, verschiebt eine Reise nach Neuseeland ein „31. März" auf den 30. oder 1. Ein eigener Wertetyp macht diesen Fehler unmöglich, weil es schlicht keine Uhrzeit gibt, die verrutschen könnte. UTC-Mitternacht als Speicherform ist die übliche und stabilste Wahl, solange die Umwandlung an genau einer Stelle liegt.

Die Uhr-Abstraktion ist keine Stilfrage: Ohne sie sind die Testfälle „29. Februar im Schaltjahr", „Monatsende bei Anker 31" und „Jahreswechsel" nicht reproduzierbar prüfbar, sondern hängen vom Ausführungstag ab. Genau diese Fälle tragen das größte Fehlerrisiko der App.

## 6. Konsequenzen

- `Geldbetrag` und `Kalendertag` liegen im Fachdomänen-Paket und werden ohne Simulator getestet (ADR-010).
- Eingaben oberhalb der Obergrenze werden mit einer deutschen, handlungsorientierten Meldung abgelehnt; Additionen prüfen auf Überlauf statt still umzubrechen.
- Das Prüfskript stellt sicher, dass in der Fachdomäne weder `Date()` noch `Calendar.current` verwendet wird.
- Pflichttestfälle: Anker 29./30./31. über 24 Folgemonate, Februar in Schalt- und Nichtschaltjahr, Jahresanker 29.02., Zeitzonenwechsel Europe/Berlin gegen Pacific/Auckland ohne Datumsverschiebung, Sommerzeitgrenzen, Betragsgrenzen bei 0, negativ, Maximum und Überlauf, deutsche Formatierung (`1.234,56 €`).

## 7. Spätere Änderungsmöglichkeiten

Mehrwährungsfähigkeit würde `Geldbetrag` um eine Währungskennung und die Auswertungen um eine Umrechnungsstrategie erweitern; sie ist ausdrücklich nicht MVP und erfordert eine eigene Entscheidung. Am Datumsmodell ist keine Änderung vorgesehen — geplante, in der Zukunft liegende Ausgaben würden ebenfalls `Kalendertag` verwenden.
