# Projektdokumentation

Dieses Verzeichnis enthält das technische Nachschlagewerk des Projekts.

Die Dokumentation soll die aktuelle Implementierung verständlich machen und wichtige technische Entscheidungen nachvollziehbar halten.

## Einstieg

Die verbindliche fachliche Arbeitsgrundlage ist die
[Produktspezifikation und der Entwicklungsplan](01_produktspezifikation_und_entwicklungsplan.md).

Sie definiert Produktvision, MVP-Grenzen, Anforderungen, Datenmodell,
Datenschutz, Teststrategie und die abhängigkeitsorientierte Roadmap. Bei
Widersprüchen zwischen einer späteren Implementierung und dieser Grundlage ist
die Abweichung vorab zu entscheiden und zu dokumentieren.

Ergänzend dazu hält das
[Spezifikations-Review](02_spezifikations_review_und_praezisierungen.md) die vor
Beginn der Implementierung geprüften Mehrdeutigkeiten, die beschlossenen
Präzisierungen und die bewussten Abweichungen fest. Wer eine Anforderung
umsetzt, liest beide Dokumente.

## Bereiche

### `architecture/`

Beschreibung der technischen Architektur.

Hier werden unter anderem dokumentiert:

- Systemarchitektur
- Komponenten
- Datenmodell
- Persistenz
- Datenmigration und Sicherung/Wiederherstellung
- Synchronisation (erst bei späterer CloudKit-Einführung)
- Plattformintegration für iPad und macOS (später)
- Datenschutz

### `decisions/`

Dokumentation wesentlicher Architektur- und Technologieentscheidungen.

Entscheidungen sollen nicht nur das Ergebnis, sondern auch die Gründe und verworfene Alternativen dokumentieren.

Die erste Reihe ist vor Beginn der Implementierung beschlossen:

| ADR | Gegenstand |
|---|---|
| [ADR-001](decisions/ADR-001-plattformstrategie.md) | Plattformstrategie und Mindestversion |
| [ADR-002](decisions/ADR-002-ui-technologie.md) | UI-Technologie und Sprache der Oberfläche |
| [ADR-003](decisions/ADR-003-lokale-persistenz.md) | Lokale Persistenz und Migration |
| [ADR-004](decisions/ADR-004-synchronisationsstrategie.md) | Synchronisationsstrategie |
| [ADR-005](decisions/ADR-005-wiederkehrende-ausgaben.md) | Modell wiederkehrender Ausgaben |
| [ADR-006](decisions/ADR-006-geld-und-zeit.md) | Geld- und Datumsmodell |
| [ADR-007](decisions/ADR-007-datenhoheit-sicherung-und-wiederherstellung.md) | Datenhoheit, Sicherung und Wiederherstellung |
| [ADR-008](decisions/ADR-008-datenschutz-und-geraetesicherheit.md) | Datenschutz und Gerätesicherheit |
| [ADR-009](decisions/ADR-009-konfliktstrategie.md) | Konflikt- und Zusammenführungsstrategie |
| [ADR-010](decisions/ADR-010-projekt-und-modulstruktur.md) | Projekt- und Modulstruktur |

### `reviews/`

Berichte der nach `CLAUDE.md` §8 verpflichtenden unabhängigen Opus-Reviews für riskante oder
schwer reversible Pakete: Auftrag, geprüfter Stand, Erstbefund, vorgenommene Nachbesserungen,
Ergebnis der Nachprüfung und finales Urteil. Vom Hauptagenten angelegt, nicht von Opus selbst.

Weitere Dokumentationsbereiche werden bei Bedarf ergänzt.

Voraussichtlich kommen mit der Projektgrundlage `testing/` für die Teststrategie
sowie weitere Dateien unter `architecture/` hinzu. Sie werden erst angelegt,
wenn ihr Inhalt durch eine konkrete Entscheidung oder Implementierung bestimmt
ist.

## Grundregel

Die Dokumentation muss die tatsächliche Implementierung widerspiegeln.

Wenn sich die Architektur oder ein wesentlicher technischer Sachverhalt ändert, muss die entsprechende Dokumentation im selben Arbeitspaket aktualisiert werden.
