# ADR-010: Projekt- und Modulstruktur

- Status: Angenommen
- Datum: 12. August 2026
- Bezug: Produktspezifikation Kapitel 8, 9, 10, Roadmap-Pakete P0 bis P2, nicht-funktionale Anforderung „Wartbarkeit"

## 1. Kontext und Problem

Die Entwicklung erfolgt überwiegend agentisch: Ein Supervisor plant und prüft, spezialisierte Worker implementieren. Das stellt zwei Anforderungen an die Projektstruktur, die bei rein menschlicher Entwicklung weniger wiegen — die Prüfkette muss vollständig über die Kommandozeile laufen, und die Architekturgrenze zwischen Fachlogik und Oberfläche muss technisch erzwungen sein, nicht nur vereinbart.

Zum Zeitpunkt dieser Entscheidung ist zudem keine iOS-Simulator-Runtime installiert. Ein Aufbau, in dem jeder Test einen Simulator benötigt, wäre sofort blockiert und dauerhaft langsam.

## 2. Anforderungen

- Fachlogik ist von SwiftUI-Ansichten und Persistenzzugriff getrennt und deterministisch testbar.
- Lokale Prüfungen sind reproduzierbar und ohne Zusatzinstallationen ausführbar.
- Die Struktur trägt später iPad und macOS, ohne die Fachlogik zu duplizieren.
- Änderungen bleiben im Git-Diff nachvollziehbar.

## 3. Betrachtete Alternativen

1. **Lokales SwiftPM-Paket für Fachlogik und Persistenz, App-Target in einem versionierten Xcode-Projekt.**
2. **Alles im App-Target**, Trennung nur durch Ordner und Konvention.
3. **Projektdatei generieren** (XcodeGen oder Tuist) statt sie zu versionieren.

## 4. Entscheidung

**4.1 Aufbau.**

```
app_coding_test/
├── Package.swift              # lokales SwiftPM-Paket
├── Sources/AusgabenDomain/    # Wertetypen, Entitäten, Fachlogik, Repository-Protokolle
├── Sources/AusgabenPersistenz/# SwiftData-Umsetzung der Protokolle (ab P3)
├── Tests/                     # Unit- und Integrationstests, laufen auf dem Mac
├── scripts/pruefen.sh         # lokale Prüfkette
└── Ausgaben.xcodeproj         # App-Target, manuell angelegt, versioniert (ab P2)
```

**4.2 Abhängigkeitsrichtung.** `AusgabenDomain` hängt von nichts ab und importiert weder SwiftUI noch SwiftData. `AusgabenPersistenz` hängt von `AusgabenDomain` ab. Das App-Target hängt von beiden ab. Es gibt keine Abhängigkeit in die Gegenrichtung.

**4.3 Plattformböden.** Das Paket deklariert die niedrigste Version, die die tatsächlich genutzten APIs verlangen — für die reine Fachdomäne genügt ein konservativer Wert. Die Mindestversion iOS 26 (ADR-001) gehört an das App-Target, nicht an das Paket. Braucht ein Target später eine neuere API, wird der Boden dort angehoben und begründet.

**4.4 Prüfkette.** `scripts/pruefen.sh` führt Formatprüfung (`xcrun swift-format lint --strict`), `swift build` und `swift test` aus, gibt deutsche Meldungen aus und bricht mit einem Exit-Code ungleich null ab, sobald ein Schritt scheitert. Es verwendet ausschließlich die mit Xcode gelieferten Werkzeuge; Homebrew ist nicht erforderlich.

**4.5 Xcode-Projekt.** Das App-Projekt wird einmalig manuell in Xcode angelegt und versioniert. Die von Xcode voreingestellten **synchronisierten Ordner** werden beibehalten, damit neue Quelldateien allein durch Ablage im Ordner Teil des Targets werden.

**4.6 Testebenen.** Unit- und Integrationstests (Swift Testing) laufen im Paket auf dem Mac-Host ohne Simulator. UI-Tests (XCUITest) laufen im App-Projekt gegen die iOS-26-Simulator-Runtime und gehören zur Abnahme, nicht zur schnellen Prüfkette.

## 5. Begründung

Die Trennung in ein eigenes Paket erzwingt die Architekturgrenze technisch: `AusgabenDomain` kann SwiftUI gar nicht verwenden, weil das Target die Abhängigkeit nicht besitzt. In einem einzigen App-Target wäre dieselbe Grenze nur eine Vereinbarung, die im Laufe vieler delegierter Arbeitspakete zuverlässig erodiert.

Der zweite, praktisch noch wichtigere Grund ist die Rückmeldezeit: `swift test` läuft in Sekunden auf dem Mac-Host, ein Simulatorlauf dauert ein Vielfaches. Da die Fachlogik dieser App — Kalenderarithmetik, Wiederholungen, Zusammenführung — den Großteil des Risikos trägt und sehr viele parametrisierte Testfälle erfordert, entscheidet diese Differenz darüber, ob die Tests tatsächlich bei jeder Änderung ausgeführt werden. Zum Zeitpunkt der Entscheidung ist zudem gar keine Simulator-Runtime installiert; P0 und P1 können dadurch sofort beginnen.

Gegen die generierte Projektdatei (Alternative 3) sprach der Wunsch, keine zusätzliche Werkzeug-Abhängigkeit einzuführen. Der übliche Nachteil eines versionierten Xcode-Projekts — dass Agents neue Dateien nicht in das Target eintragen können — entfällt durch die synchronisierten Ordner von Xcode 16 und neuer. Bleibt als Restnachteil die Konfliktanfälligkeit der Projektdatei bei Einstellungsänderungen; die sind selten und werden bewusst vorgenommen.

## 6. Konsequenzen

- Die Prüfkette deckt Fachlogik und Persistenz ab, aber nicht die Oberfläche. UI-Regressionen werden in der Abnahme (P11) gefunden, nicht in der schnellen Schleife — das ist bewusst in Kauf genommen.
- Das Xcode-Projekt wird erst zu Beginn von P2 angelegt; bis dahin existiert bewusst kein App-Target.
- Werden die synchronisierten Ordner deaktiviert, müssen neue Dateien manuell in Xcode aufgenommen werden. Diese Einstellung ist nicht zu ändern.
- Leistungstests gegen den Referenzbestand (25.000 Ausgaben über 5 Jahre, 40 Kategorien, 300 Händler, deterministisch erzeugt) laufen im Paket. Zielwerte: gefilterte Listenabfrage unter 100 ms, Auswertungsaggregat unter 250 ms; der Kaltstart bis zur Erfassungsbereitschaft (unter 1,5 s) wird auf dem realen Gerät geprüft.
- `Package.resolved` bleibt vorerst ignoriert, weil keine externen Abhängigkeiten vorgesehen sind. Sobald eine hinzukommt, ist die Datei zu versionieren.

## 7. Spätere Änderungsmöglichkeiten

Weitere Targets (etwa ein eigenes Modul für Auswertungen) lassen sich innerhalb des Pakets ergänzen, solange die Abhängigkeitsrichtung aus 4.2 gewahrt bleibt. iPad- und Mac-Targets (P14) nutzen dasselbe Paket. Ein Wechsel zu einer generierten Projektdatei bleibt möglich und würde nur die Projektpflege betreffen.
