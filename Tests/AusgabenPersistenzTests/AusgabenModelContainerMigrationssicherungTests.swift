import Foundation
import Testing

@testable import AusgabenPersistenz

/// Tests für die Migrationssicherung vor dem Öffnen des produktiven Containers (P6, ADR-003 §4,
/// Abschnitt 2.2 der P6-Akzeptanzmatrix). Nutzt den testbaren Kern
/// `erzeugeProduktiv(anwendungsUnterstuetzungsVerzeichnis:dateiname:)` mit einem temporären
/// Basisverzeichnis statt `Application Support`.
@Suite("AusgabenModelContainer – Migrationssicherung")
struct AusgabenModelContainerMigrationssicherungTests {
    private func neuesVerzeichnis() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }

    @Test("Der allererste Start ohne vorhandene Store-Datei erzeugt keine Kopie und keinen Fehler")
    func testErsterStartOhneStoreDateiErzeugtKeineKopieUndKeinenFehler() throws {
        let verzeichnis = neuesVerzeichnis()
        _ = try AusgabenModelContainer.erzeugeProduktiv(
            anwendungsUnterstuetzungsVerzeichnis: verzeichnis, dateiname: "Ausgaben.store"
        )
        let zielURL = AusgabenModelContainer.migrationssicherungsURL(anwendungsUnterstuetzungsVerzeichnis: verzeichnis)
        #expect(!FileManager.default.fileExists(atPath: zielURL.path))
    }

    @Test("Ein zweiter Start mit vorhandener Store-Datei erzeugt vor dem Öffnen eine Kopie")
    func testZweiterStartErzeugtKopieVorDemOeffnen() throws {
        let verzeichnis = neuesVerzeichnis()
        let dateiname = "Ausgaben.store"

        // Erster Start legt die Store-Datei an.
        _ = try AusgabenModelContainer.erzeugeProduktiv(
            anwendungsUnterstuetzungsVerzeichnis: verzeichnis, dateiname: dateiname)

        // Zweiter Start findet die Store-Datei bereits vor.
        _ = try AusgabenModelContainer.erzeugeProduktiv(
            anwendungsUnterstuetzungsVerzeichnis: verzeichnis, dateiname: dateiname)

        let zielURL = AusgabenModelContainer.migrationssicherungsURL(anwendungsUnterstuetzungsVerzeichnis: verzeichnis)
        #expect(FileManager.default.fileExists(atPath: zielURL.path))
    }

    @Test("Wiederholte Starts überschreiben dieselbe Zieldatei, statt zu akkumulieren")
    func testWiederholteStartsUeberschreibenDieselbeDatei() throws {
        let verzeichnis = neuesVerzeichnis()
        let dateiname = "Ausgaben.store"

        for _ in 0..<4 {
            _ = try AusgabenModelContainer.erzeugeProduktiv(
                anwendungsUnterstuetzungsVerzeichnis: verzeichnis, dateiname: dateiname
            )
        }

        // `vor-oeffnen.store` plus – falls die Quelle sie zum Zeitpunkt der Kopie trägt – ihre
        // `-wal`/`-shm`-Nebendateien: alle drei sind je für sich selbst überschreibend. Entscheidend
        // ist nicht die genaue Anzahl, sondern dass vier Starts nicht zu vier Kopien akkumulieren.
        let migrationsVerzeichnis = verzeichnis.appendingPathComponent("Migrationssicherung")
        let inhalt = try FileManager.default.contentsOfDirectory(atPath: migrationsVerzeichnis.path)
        #expect(inhalt.count <= 3, "Vier Starts dürfen nicht zu vier akkumulierten Kopien führen.")
        #expect(Set(inhalt).isSubset(of: ["vor-oeffnen.store", "vor-oeffnen.store-wal", "vor-oeffnen.store-shm"]))
    }

    @Test("Die Kopie enthält den Stand unmittelbar vor dem letzten Öffnen")
    func testKopieEnthaeltInhaltVorDemLetztenOeffnen() throws {
        let verzeichnis = neuesVerzeichnis()
        let dateiname = "Ausgaben.store"
        let storeURL = verzeichnis.appendingPathComponent(dateiname)

        _ = try AusgabenModelContainer.erzeugeProduktiv(
            anwendungsUnterstuetzungsVerzeichnis: verzeichnis, dateiname: dateiname)
        let inhaltNachErstemStart = try Data(contentsOf: storeURL)

        _ = try AusgabenModelContainer.erzeugeProduktiv(
            anwendungsUnterstuetzungsVerzeichnis: verzeichnis, dateiname: dateiname)

        let zielURL = AusgabenModelContainer.migrationssicherungsURL(anwendungsUnterstuetzungsVerzeichnis: verzeichnis)
        let kopie = try Data(contentsOf: zielURL)
        #expect(kopie == inhaltNachErstemStart)
    }

    @Test("Ein Kopierfehler blockiert nicht das Öffnen des produktiven Containers")
    func testKopierfehlerBlockiertNichtDenContainerStart() throws {
        let verzeichnis = neuesVerzeichnis()
        let dateiname = "Ausgaben.store"

        // Erster Start: legt die Store-Datei an, aber noch keine Migrationssicherung (erster Start
        // ohne vorhandene Store-Datei). Zweiter Start: findet die Store-Datei vor und legt das
        // `Migrationssicherung`-Verzeichnis tatsächlich an.
        _ = try AusgabenModelContainer.erzeugeProduktiv(
            anwendungsUnterstuetzungsVerzeichnis: verzeichnis, dateiname: dateiname)
        _ = try AusgabenModelContainer.erzeugeProduktiv(
            anwendungsUnterstuetzungsVerzeichnis: verzeichnis, dateiname: dateiname)

        // Erzwingt einen Kopierfehler beim dritten Start: Das Zielverzeichnis wird durch eine
        // gleichnamige reguläre Datei ersetzt, sodass `createDirectory` fehlschlägt
        // (`sichereVorOeffnenBestEffort` fängt jeden Fehler ab).
        let migrationsVerzeichnisPfad = verzeichnis.appendingPathComponent("Migrationssicherung")
        try FileManager.default.removeItem(at: migrationsVerzeichnisPfad)
        try Data().write(to: migrationsVerzeichnisPfad)

        // Darf keinen Fehler werfen, obwohl die Sicherung selbst fehlschlägt.
        _ = try AusgabenModelContainer.erzeugeProduktiv(
            anwendungsUnterstuetzungsVerzeichnis: verzeichnis, dateiname: dateiname)
    }
}
