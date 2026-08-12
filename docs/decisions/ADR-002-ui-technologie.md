# ADR-002: UI-Technologie und Sprache der Oberfläche

- Status: Angenommen
- Datum: 12. August 2026
- Bezug: Produktspezifikation Kapitel 4, 8 und nicht-funktionale Anforderungen „Bedienung" und „Plattform"

## 1. Kontext und Problem

Die Oberfläche soll minimalistisch, ruhig und klar Apple-nativ wirken. Die Schnellerfassung ist die wichtigste Interaktion und darf durch nichts ausgebremst werden. Ausgeliefert wird ausschließlich Deutsch, ohne die spätere Lokalisierbarkeit zu verbauen.

## 2. Anforderungen

- Native Apple-Designsprache, Systemschrift, SF Symbols, systemkonforme Bedienelemente.
- Dynamic Type, VoiceOver, hoher Kontrast und reduzierte Bewegung werden respektiert.
- Farbe darf Bedeutung nie allein tragen.
- Fachlogik ist von der Oberfläche getrennt und ohne UI testbar.
- Deutsch als einzige ausgelieferte Sprache, Lokalisierbarkeit bleibt gewahrt.

## 3. Betrachtete Alternativen

1. **SwiftUI** als alleinige Oberflächentechnologie.
2. **UIKit** oder eine Mischform aus UIKit und SwiftUI.
3. **Deutsche Texte direkt im Code** statt über einen Lokalisierungskatalog.

## 4. Entscheidung

Die Oberfläche wird vollständig in SwiftUI umgesetzt. UIKit wird nur dort eingebunden, wo SwiftUI nachweislich keine tragfähige Lösung bietet; ein solcher Fall ist zu begründen und zu dokumentieren.

Alle benutzersichtbaren Texte liegen in einem String-Katalog (`Localizable.xcstrings`) mit Deutsch als einziger gepflegter Sprache. Kein benutzersichtbarer Text wird als literaler String in einer View hinterlegt.

## 5. Begründung

SwiftUI liefert Dynamic Type, Dunkelmodus, VoiceOver-Grundverhalten und „reduzierte Bewegung" weitgehend ohne Zusatzaufwand — genau die nicht-funktionalen Anforderungen, die sonst dauerhaft manuell gepflegt werden müssten. Für eine formularlastige App dieses Umfangs gibt es keine Funktion, die UIKit erzwingen würde.

Der String-Katalog kostet zum jetzigen Zeitpunkt fast nichts, während das nachträgliche Herausziehen hunderter literaler Texte aus fertigen Views teuer und fehleranfällig ist. Er macht außerdem sichtbar, ob Fehlermeldungen tatsächlich durchgängig deutsch und handlungsorientiert formuliert sind.

## 6. Konsequenzen

- Views bleiben zustandsarm; Fachlogik und Formatierung liegen im SwiftPM-Paket (ADR-010) und sind ohne Simulator testbar.
- Für jede informationstragende Farbe existiert eine zweite Codierung (Symbol, Text oder Position). Das ist Bestandteil der Accessibility-Prüfung in Paket P11.
- Interaktive Elemente erhalten aussagekräftige VoiceOver-Bezeichnungen; Beträge werden für VoiceOver als Geldwert und nicht als Ziffernfolge ausgegeben.
- UI-Tests benötigen die iOS-Simulator-Runtime und laufen deshalb nicht in der schnellen Paket-Prüfkette, sondern in der Abnahme.

## 7. Spätere Änderungsmöglichkeiten

Eine zweite Sprache lässt sich durch Ergänzung des Katalogs aufnehmen, ohne Views zu ändern. Adaptive iPad-/Mac-Layouts (P14) bauen auf denselben Views auf; ein Wechsel der Oberflächentechnologie ist nicht vorgesehen und würde eine neue ADR erfordern.
