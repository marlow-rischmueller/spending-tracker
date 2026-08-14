import Foundation
import SwiftData

/// Erzeugt `ModelContainer`-Instanzen für die aktuelle Schemaversion, verdrahtet mit
/// `AusgabenMigrationPlan` (ADR-003).
public enum AusgabenModelContainer {
    /// Fehler, wenn der produktive Speicherort nicht ermittelt werden kann.
    public enum Fehler: Error, Equatable, Sendable {
        case anwendungsUnterstuetzungsVerzeichnisNichtVerfuegbar
    }

    /// In-Memory-Container ohne Datei auf der Festplatte – für Persistenz-/Integrationstests
    /// (ADR-003 §6: „Persistenztests laufen gegen einen In-Memory-Container und benötigen keinen
    /// Simulator"). Jeder Aufruf liefert einen frischen, leeren Container.
    public static func erzeugeInMemory() throws -> ModelContainer {
        let konfiguration = ModelConfiguration(isStoredInMemoryOnly: true)
        return try ModelContainer(
            for: Schema(versionedSchema: SchemaV3.self),
            migrationPlan: AusgabenMigrationPlan.self,
            configurations: [konfiguration]
        )
    }

    /// Öffnet (und migriert bei Bedarf) einen bereits vorhandenen oder neuen Store an der gegebenen
    /// Datei-URL. Wird sowohl von der Produktivinitialisierung als auch von Migrationstests gegen
    /// eingecheckte Fixture-Stores verwendet.
    public static func erzeugeAnURL(_ url: URL) throws -> ModelContainer {
        let konfiguration = ModelConfiguration(url: url)
        return try ModelContainer(
            for: Schema(versionedSchema: SchemaV3.self),
            migrationPlan: AusgabenMigrationPlan.self,
            configurations: [konfiguration]
        )
    }

    /// Produktiver Container im `Application Support`-Verzeichnis der App, außerhalb des
    /// Sicherungsverzeichnisses aus ADR-007 (`Application Support/Sicherungen/`), damit eine
    /// vollständige Wiederherstellung (ADR-007 §4.6) nicht versehentlich die Datenbankdatei selbst
    /// berührt.
    public static func erzeugeProduktiv(dateiname: String = "Ausgaben.store") throws -> ModelContainer {
        guard
            let verzeichnis = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        else {
            throw Fehler.anwendungsUnterstuetzungsVerzeichnisNichtVerfuegbar
        }
        try FileManager.default.createDirectory(at: verzeichnis, withIntermediateDirectories: true)
        return try erzeugeAnURL(verzeichnis.appendingPathComponent(dateiname))
    }
}
