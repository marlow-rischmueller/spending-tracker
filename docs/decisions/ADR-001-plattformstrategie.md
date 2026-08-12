# ADR-001: Plattformstrategie

- Status: Angenommen
- Datum: 12. August 2026
- Bezug: Produktspezifikation Kapitel 1, 3, 8 und nicht-funktionale Anforderung „Plattform"

## 1. Kontext und Problem

Die App soll langfristig auf iPhone, iPad und Mac laufen und Daten privat über iCloud synchronisieren. Gleichzeitig soll die erste nutzbare Ausbaustufe schnell auf dem eigenen iPhone verfügbar sein, ohne kostenpflichtige Apple-Developer-Mitgliedschaft.

Zu entscheiden ist, welche Plattformen die erste Ausbaustufe tatsächlich unterstützt und welche minimale Betriebssystemversion gilt.

## 2. Anforderungen

- Die erste Ausbaustufe ist eine deutschsprachige, lokale iPhone-App im Hochformat.
- iPad und macOS müssen später ohne Neuentwurf des Datenmodells ergänzt werden können.
- Hell-/Dunkelmodus, Dynamic Type, hoher Kontrast und reduzierte Bewegung werden respektiert.
- Die App wird zunächst kostenlos über Xcode auf dem eigenen Gerät installiert.

## 3. Betrachtete Alternativen

1. **iPhone zuerst, iPad/macOS vorbereitet, aber aufgeschoben.**
2. **Universelle App von Beginn an** — adaptive Layouts für alle Geräteklassen sofort mitentwickeln.
3. **Plattformunabhängiges Framework** wie Flutter oder React Native.

## 4. Entscheidung

Die erste Ausbaustufe ist ausschließlich eine iPhone-App im Hochformat. iPad- und macOS-Oberflächen folgen in Paket P14, werden im Datenmodell und an den Architekturgrenzen aber von Beginn an berücksichtigt.

**Mindestversion ist iOS 26** — eine bewusste Abweichung von der in der Spezifikation genannten Version iOS 18.

## 5. Begründung

Die App hat genau eine Nutzerin bzw. einen Nutzer mit genau einem bekannten Gerät. Rückwärtskompatibilität zu iOS 18 hätte damit keinen realen Empfängerkreis, würde aber dauerhaft Kosten verursachen: eine zusätzliche Simulator-Runtime im Testlauf, Verfügbarkeitsprüfungen im Code und ein doppelter Prüfpfad für jede neuere API. Die installierte Toolchain (Xcode 26.2, Swift 6.2.3) ist ohnehin auf iOS 26 ausgerichtet.

Eine universelle App sofort mitzuentwickeln würde die Fertigstellung des tatsächlich genutzten Geräts verzögern und UI-Arbeit in Bereiche investieren, die noch keinen Nutzen stiften. Die eigentliche Erweiterbarkeitsfrage liegt nicht in der Oberfläche, sondern im Datenmodell — sie wird in ADR-004, ADR-005 und ADR-009 beantwortet.

Plattformunabhängige Frameworks widersprechen dem Produktziel einer ruhigen, klar Apple-nativen Bedienung und verschlechtern den Zugang zu SwiftData, Face ID und den systemeigenen Bedienhilfen.

## 6. Konsequenzen

- Das App-Target erhält `IPHONEOS_DEPLOYMENT_TARGET = 26.0`. Das SwiftPM-Paket mit der Fachlogik bleibt bewusst auf einem niedrigeren Plattformboden (ADR-010), damit es auf dem Mac ohne Simulator testbar bleibt.
- Für die Abnahme wird genau eine Simulator-Runtime benötigt (iOS 26).
- Verfügbarkeitsprüfungen (`if #available`) sind im MVP nicht erforderlich.
- Layoutentscheidungen dürfen keine festen Breitenannahmen treffen, damit P14 nicht auf eine vergrößerte iPhone-Oberfläche hinausläuft.
- Muss das Zielgerät später auf einer älteren iOS-Version verbleiben, ist ein Rückzug auf iOS 18 nötig; das beträfe Oberfläche und ggf. SwiftData-APIs, nicht das Datenmodell.

## 7. Spätere Änderungsmöglichkeiten

Die Erweiterung auf iPad und macOS ist vorgesehen (Paket P14) und erfordert keine Änderung dieser Entscheidung, sondern eine eigene ADR zur adaptiven Navigation. Eine Absenkung der Mindestversion bleibt möglich, solange keine iOS-26-exklusiven APIs tragende Fachfunktionen übernehmen — dieser Verzicht ist bis auf Weiteres einzuhalten.
