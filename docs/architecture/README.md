# Architektur

Dieses Verzeichnis dokumentiert die technische Architektur des Projekts.

Die tragenden Architekturentscheidungen sind unter
[`../decisions/`](../decisions/README.md) als ADR-001 bis ADR-010 festgehalten.
Die Dateien in diesem Verzeichnis beschreiben die daraus folgende
Implementierung und werden mit ihr angelegt.

Die erste Ausbaustufe ist eine lokale iPhone-App. iPad, macOS und private
iCloud-Synchronisation werden von Beginn an im Datenmodell und an den
Architekturgrenzen berücksichtigt, aber erst später umgesetzt. Ein eigenes
Backend, eine Website als Funktionsvoraussetzung, externe Dienste und
KI-Komponenten sind im aktuellen Produktumfang bewusst nicht vorgesehen.

## Grundsätze

- Die Architektur soll modular und wartbar sein.
- Verantwortlichkeiten sollen klar getrennt sein.
- Plattformabhängige Implementierungen sollen nur dort eingesetzt werden, wo sie sinnvoll sind.
- Entscheidungen sollen nachvollziehbar dokumentiert werden.
- Architekturänderungen müssen in der Dokumentation aktualisiert werden.

## Vorhandene Inhalte

- [Systemübersicht](systemuebersicht.md)
- [Projektstruktur](projektstruktur.md)
- [Repository-Verträge](repository-vertraege.md)
- [Persistenzschema und Migration](persistenz-schema.md) (seit P3)

## Geplante Inhalte

- App-Architektur
- Datenmigration (Fortsetzung) und Sicherung/Wiederherstellung (P6)
- Synchronisation (erst bei späterer CloudKit-Einführung)
- Plattformintegration für iPad und macOS (später)
- Datenschutz
- Deployment
