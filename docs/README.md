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

Weitere Dokumentationsbereiche werden bei Bedarf ergänzt.

Voraussichtlich kommen nach der Projektgrundlage insbesondere `testing/` für
die Teststrategie sowie weitere Dateien unter `architecture/` hinzu. Sie werden
erst angelegt, wenn ihr Inhalt durch eine konkrete Entscheidung oder
Implementierung bestimmt ist.

## Grundregel

Die Dokumentation muss die tatsächliche Implementierung widerspiegeln.

Wenn sich die Architektur oder ein wesentlicher technischer Sachverhalt ändert, muss die entsprechende Dokumentation im selben Arbeitspaket aktualisiert werden.
