# Architektur- und Technologieentscheidungen

Hier werden wesentliche technische Entscheidungen dokumentiert.

Eine Entscheidung sollte insbesondere enthalten:

1. Kontext und Problem
2. Anforderungen
3. betrachtete Alternativen
4. getroffene Entscheidung
5. Begründung
6. Konsequenzen
7. gegebenenfalls spätere Änderungsmöglichkeiten

Wesentliche Entscheidungen werden als einzelne Markdown-Dateien mit
deutschsprachigem Dateinamen dokumentiert, zum Beispiel
`ADR-001-plattformstrategie.md`.

ADRs werden erstellt, sobald eine Entscheidung konkret geprüft und getroffen
wurde; leere Vorlagen sind nicht Teil der Projektdokumentation.

## Bestehende Entscheidungen

| ADR | Gegenstand | Status |
|---|---|---|
| [ADR-001](ADR-001-plattformstrategie.md) | Plattformstrategie und Mindestversion | Angenommen |
| [ADR-002](ADR-002-ui-technologie.md) | UI-Technologie und Sprache der Oberfläche | Angenommen |
| [ADR-003](ADR-003-lokale-persistenz.md) | Lokale Persistenz und Migration | Angenommen |
| [ADR-004](ADR-004-synchronisationsstrategie.md) | Synchronisationsstrategie | Angenommen |
| [ADR-005](ADR-005-wiederkehrende-ausgaben.md) | Modell wiederkehrender Ausgaben | Angenommen |
| [ADR-006](ADR-006-geld-und-zeit.md) | Geld- und Datumsmodell | Angenommen |
| [ADR-007](ADR-007-datenhoheit-sicherung-und-wiederherstellung.md) | Datenhoheit, Sicherung und Wiederherstellung | Angenommen |
| [ADR-008](ADR-008-datenschutz-und-geraetesicherheit.md) | Datenschutz und Gerätesicherheit | Angenommen |
| [ADR-009](ADR-009-konfliktstrategie.md) | Konflikt- und Zusammenführungsstrategie | Angenommen |
| [ADR-010](ADR-010-projekt-und-modulstruktur.md) | Projekt- und Modulstruktur | Angenommen |
| [ADR-011](ADR-011-haendlerlogos.md) | Händlerlogos – Ablage, Grenzen und Fallbackkette | Angenommen |
| [ADR-012](ADR-012-lokale-signing-konfiguration.md) | Lokale Signing-Konfiguration | Angenommen |

Die Befunde, aus denen diese Entscheidungen hervorgegangen sind, sind im
[Spezifikations-Review](../02_spezifikations_review_und_praezisierungen.md)
dokumentiert.

Die Dokumentation soll verhindern, dass wichtige Entscheidungen später ohne Kenntnis ihrer ursprünglichen Gründe erneut getroffen oder unbeabsichtigt rückgängig gemacht werden.
