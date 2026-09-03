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
            for: Schema(versionedSchema: SchemaV6.self),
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
            for: Schema(versionedSchema: SchemaV6.self),
            migrationPlan: AusgabenMigrationPlan.self,
            configurations: [konfiguration]
        )
    }

    /// Produktiver Container im `Application Support`-Verzeichnis der App, außerhalb des
    /// Sicherungsverzeichnisses aus ADR-007 (`Application Support/Sicherungen/`), damit eine
    /// vollständige Wiederherstellung (ADR-007 §4.6) nicht versehentlich die Datenbankdatei selbst
    /// berührt.
    ///
    /// Kopiert vor dem Öffnen die vorhandene Store-Datei als Migrationssicherung (P6, ADR-003 §4) –
    /// siehe `sichereVorOeffnenBestEffort(storeURL:anwendungsUnterstuetzungsVerzeichnis:)`.
    public static func erzeugeProduktiv(dateiname: String = "Ausgaben.store") throws -> ModelContainer {
        guard
            let verzeichnis = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        else {
            throw Fehler.anwendungsUnterstuetzungsVerzeichnisNichtVerfuegbar
        }
        return try erzeugeProduktiv(anwendungsUnterstuetzungsVerzeichnis: verzeichnis, dateiname: dateiname)
    }

    /// Testbarer Kern von `erzeugeProduktiv(dateiname:)` mit injizierbarem Basisverzeichnis (Tests
    /// verwenden ein temporäres Verzeichnis statt `Application Support`). Gilt ausschließlich für
    /// diesen Pfad; `erzeugeInMemory()`/`erzeugeAnURL(_:)` bleiben unverändert (Tests kontrollieren
    /// ihre Store-Datei bereits direkt).
    static func erzeugeProduktiv(
        anwendungsUnterstuetzungsVerzeichnis verzeichnis: URL,
        dateiname: String
    ) throws -> ModelContainer {
        try FileManager.default.createDirectory(at: verzeichnis, withIntermediateDirectories: true)
        let storeURL = verzeichnis.appendingPathComponent(dateiname)
        sichereVorOeffnenBestEffort(storeURL: storeURL, anwendungsUnterstuetzungsVerzeichnis: verzeichnis)
        return try erzeugeAnURL(storeURL)
    }

    /// Zielpfad der Migrationssicherung – eine einzelne, sich selbst überschreibende Datei, öffentlich
    /// benannt für `AusgabenModelContainerMigrationssicherungTests`.
    static func migrationssicherungsURL(anwendungsUnterstuetzungsVerzeichnis verzeichnis: URL) -> URL {
        verzeichnis.appendingPathComponent("Migrationssicherung").appendingPathComponent("vor-oeffnen.store")
    }

    /// Kopiert die vorhandene Store-Datei (inkl. `-wal`/`-shm`, falls vorhanden) 1:1 in die einzelne,
    /// sich selbst überschreibende Datei `migrationssicherungsURL(...)`, **bevor** der produktive
    /// Container geöffnet wird (P6, ADR-003 §4, Entscheidung 2 der P6-Akzeptanzmatrix).
    ///
    /// Ein roher Datei-Kopiervorgang statt eines JSON-Exports, weil ein JSON-Export voraussetzen
    /// würde, den *noch nicht migrierten* Bestand über typisierte Repositories zu lesen – dieselbe
    /// Schema-Erkennung, die eine Migration überhaupt erst auslöst, müsste dafür dupliziert werden.
    /// Überschreibend statt aufbewahrend, weil der Zweck ausschließlich ist, den Zustand unmittelbar
    /// vor *diesem* Öffnen-Vorgang wiederherstellen zu können. Unbedingt (nicht nur „wenn eine
    /// Migration tatsächlich ansteht"), weil ein zuverlässiges Erkennen ohne eigene Kenntnis des
    /// SwiftData-internen Speicherformats nicht möglich ist.
    ///
    /// **Best-Effort:** Jeder Fehler wird verschluckt – ein voller Datenträger darf das Öffnen des
    /// produktiven Containers nicht verhindern (das wäre das schwerere Problem als eine ausbleibende
    /// Migrationssicherung). Beim allerersten Start (noch keine Store-Datei) entsteht weder eine Kopie
    /// noch ein Fehler.
    static func sichereVorOeffnenBestEffort(storeURL: URL, anwendungsUnterstuetzungsVerzeichnis verzeichnis: URL) {
        guard FileManager.default.fileExists(atPath: storeURL.path) else { return }
        do {
            let zielURL = migrationssicherungsURL(anwendungsUnterstuetzungsVerzeichnis: verzeichnis)
            try FileManager.default.createDirectory(
                at: zielURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try ersetze(zielURL, mitInhaltVon: storeURL)
            for endung in ["-wal", "-shm"] {
                let quelle = URL(fileURLWithPath: storeURL.path + endung)
                guard FileManager.default.fileExists(atPath: quelle.path) else { continue }
                try? ersetze(URL(fileURLWithPath: zielURL.path + endung), mitInhaltVon: quelle)
            }
        } catch {
            // Best-Effort – siehe Dokumentation oben.
        }
    }

    private static func ersetze(_ ziel: URL, mitInhaltVon quelle: URL) throws {
        if FileManager.default.fileExists(atPath: ziel.path) {
            try FileManager.default.removeItem(at: ziel)
        }
        try FileManager.default.copyItem(at: quelle, to: ziel)
    }
}
