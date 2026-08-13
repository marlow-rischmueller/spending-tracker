# Systemübersicht

Stand: Paket P1a. Diese Seite beschreibt die Schichten, wie sie **heute** tatsächlich existieren –
keine Ausblicke ohne Grundlage in einer angenommenen ADR. Der geplante weitere Ausbau steht in
[`projektstruktur.md`](projektstruktur.md) unter „Nächste Schritte".

## Vorhandene Schichten

```
┌──────────────────────────────────────────────────────────┐
│  AusgabenDomain (Sources/AusgabenDomain/)                 │
│                                                            │
│  Basistypen/                                              │
│   ├─ Geldbetrag              ganzzahlige Cent, EUR        │
│   ├─ Kalendertag             lokales Datum, ohne Uhrzeit  │
│   ├─ Kalenderzeitraum        Start/Ende, eingeschlossen   │
│   ├─ Auswertungszeitraumart  F-18-Zeitraumarten           │
│   ├─ Auswertungszeitraum     Auflösung + Vorperiode (K11) │
│   ├─ Wiederholungsintervall  Einheit + Vielfaches         │
│   ├─ Terminanker             Wochentag/Tag/Monat+Tag      │
│   ├─ Uhr / SystemUhr / TestUhr                            │
│   └─ KalenderProvider / SystemKalenderProvider            │
│                                                            │
│  AusgabenDomainInfo            Infrastrukturnachweis (P0) │
└──────────────────────────────────────────────────────────┘
```

Es gibt aktuell **ein einziges** Paket-Target, `AusgabenDomain`, plus dessen Test-Target
`AusgabenDomainTests`. Weder eine Persistenzschicht (`AusgabenPersistenz`, ab P3) noch ein
App-Target (`Ausgaben`, ab P2) existieren bisher – siehe ADR-010.

## Abhängigkeitsrichtung

`AusgabenDomain` hängt von nichts außer der Swift-Standardbibliothek und `Foundation` ab. Die
beiden einzigen SwiftUI/SwiftData-fähigen Schichten aus der Zielarchitektur (App-Target,
`AusgabenPersistenz`) existieren noch nicht; es gibt also aktuell nichts, das von
`AusgabenDomain` abhängen könnte, außer den Tests. Diese Richtung – Fachdomäne ohne
Außenabhängigkeiten, alles andere hängt von ihr ab, nie umgekehrt – ist durch ADR-010 §4.2
festgelegt und wird ab P3/P2 sichtbar, sobald es weitere Targets gibt.

`Foundation` wird ausschließlich für `Decimal`/`Decimal.FormatStyle` (Geldformatierung),
`Calendar`/`TimeZone`/`Date` (an den beiden dokumentierten Grenzübergängen in `Kalendertag` sowie
in `KalenderProvider`/`SystemUhr`) und `LocalizedError` verwendet – nie für `SwiftUI` oder
`SwiftData`, die `AusgabenDomain` technisch gar nicht importieren kann, weil das Target diese
Abhängigkeit nicht besitzt (ADR-010 §5).

## Die Rolle der Basistypen (P1a)

Die Basistypen sind bewusst die unterste, abhängigkeitsfreie Schicht der Fachdomäne. Sie treffen
keine Entscheidungen über Ausgaben, Kategorien, Regeln oder Persistenz – sie stellen ausschließlich
die beiden Wertearten bereit, an denen eine Finanz-App laut ADR-006 am leichtesten unbemerkt falsch
wird: Geld und Zeit.

Zwei Eigenschaften machen sie zur Grundlage für alles Weitere:

- **Deterministische Testbarkeit.** Jede Kalenderoperation (Monatsende, Schaltjahr, Terminanker)
  ist eine reine Funktion auf `Kalendertag`-Werten, ohne `Date()` oder `Calendar.current`. Die
  Wiederholungslogik in P7 (Serien, Regelversionen, Erzeugung) und die Auswertungen in P9
  (Kennzahlen, Diagramme, Vergleichszeiträume) bauen direkt auf `Kalendertag`,
  `Wiederholungsintervall`/`Terminanker` und `Auswertungszeitraum` auf, statt eigene
  Kalenderarithmetik mitzubringen.
- **Injizierte Zeitabhängigkeit.** `Uhr` und `KalenderProvider` sind die einzigen legitimen
  Berührungspunkte mit der echten Systemzeit. Jede spätere Schicht, die wissen muss, was „heute"
  ist, bekommt eine `Uhr` injiziert, statt selbst auf `Date()` zuzugreifen (K13).

Ausdrücklich **nicht** Teil dieser Schicht (siehe P1a-Auftrag, Abschnitt „Nicht-Ziele"): die
Domänenentitäten aus P1b (`Ausgabe`, `Kategorie`, `Unterkategorie`, `Händler`, `Zahlungsquelle`,
Änderungskennung), Repository-Protokolle, sowie alles rund um Serien, Regelversionen, Vorkommnisse,
Pausen und Kündigungen aus ADR-005 – `Wiederholungsintervall` kennt ausschließlich Kalenderarithmetik
und weiß nichts von Regeln.

## Prüfkette

Siehe [`projektstruktur.md`](projektstruktur.md) für die vollständige Beschreibung von
`scripts/pruefen.sh`. Kurzfassung: Formatprüfung, Build im Swift-6-Modus mit
Warnungen-als-Fehler, Tests (Swift Testing), Architekturprüfung (kein `Date()`/`Calendar.current`
in `Sources/`).
