import AusgabenDomain
import Foundation
import Testing

@testable import AusgabenPersistenz

/// P9.1 Schritt 7: die Verwaisten-Bereinigung der Logodateien (T-33, Matrix Abschnitt 7) und der
/// Erhalt von Deskriptor **und** Datei beim gewöhnlichen Bearbeiten eines Händlers.
///
/// Läuft gegen einen echten `SwiftDataSpeicher` **und** einen echten dateibasierten Logo-Speicher:
/// Geprüft wird jeweils der tatsächliche Datenbank- und Dateisystemzustand, nicht der Rückgabewert
/// einer einzelnen Funktion.
@Suite("Händlerlogos – Bereinigung und Erhalt")
struct HaendlerLogoBereinigungPersistenzTests {

    private func heute() throws -> Kalendertag { try Kalendertag(jahr: 2026, monat: 9, tag: 4) }

    private func neueUmgebung() throws -> (
        speicher: SwiftDataSpeicher, logos: DateibasierterHaendlerLogoSpeicher, basis: URL
    ) {
        let basis = FileManager.default.temporaryDirectory
            .appendingPathComponent("logobereinigung-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: basis, withIntermediateDirectories: true)
        return (try neuerSpeicher(), try DateibasierterHaendlerLogoSpeicher(basisverzeichnis: basis), basis)
    }

    private func bytes(_ fuellwert: UInt8, _ anzahl: Int = 1_024) -> Data {
        Data(repeating: fuellwert, count: anzahl)
    }

    private func liveURL(_ basis: URL, _ id: UUID) -> URL {
        basis
            .appendingPathComponent(DateibasierterHaendlerLogoSpeicher.liveVerzeichnisname)
            .appendingPathComponent("\(id.uuidString).jpg")
    }

    private func existiert(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }

    /// Legt einen Händler mit echtem Logo an: erst die Datei, dann der daraus abgeleitete Deskriptor.
    @discardableResult
    private func haendlerMitLogo(
        name: String,
        daten: Data,
        archiviert: Bool = false,
        speicher: SwiftDataSpeicher,
        logos: DateibasierterHaendlerLogoSpeicher
    ) async throws -> Haendler {
        let tag = try heute()
        let id = UUID()
        let deskriptor = try await logos.schreiben(haendlerID: id, daten: daten, kantenlaenge: 512)
        let repo: any HaendlerRepository = speicher
        return try await repo.speichern(
            try Haendler(
                metadaten: try testMetadaten(id: id, tag: tag),
                anzeigename: name,
                logo: deskriptor,
                archiviert: archiviert
            ),
            heute: tag
        )
    }

    // MARK: - T-33: Verwaiste Dateien

    @Test("T-33: Nur Dateien ohne Händlerzeile werden entfernt")
    func testNurVerwaisteWerdenEntfernt() async throws {
        let (speicher, logos, basis) = try neueUmgebung()
        let bekannt = try await haendlerMitLogo(
            name: "Edeka", daten: bytes(0x01), speicher: speicher, logos: logos)
        let verwaist = UUID()
        try await logos.schreiben(haendlerID: verwaist, daten: bytes(0x02), kantenlaenge: 512)

        let ergebnis = try await HaendlerLogoBereinigung().bereinigen(
            haendlerRepository: speicher, logoSpeicher: logos)

        #expect(ergebnis == .bereinigt(anzahl: 1))
        #expect(!existiert(liveURL(basis, verwaist)))
        #expect(try Data(contentsOf: liveURL(basis, bekannt.metadaten.id)) == bytes(0x01))
    }

    @Test("T-33: Ein archivierter Händler behält seine Logodatei")
    func testArchivierterHaendlerBehaeltLogo() async throws {
        let (speicher, logos, basis) = try neueUmgebung()
        let archiviert = try await haendlerMitLogo(
            name: "Alter Laden", daten: bytes(0x03), archiviert: true, speicher: speicher, logos: logos)

        let ergebnis = try await HaendlerLogoBereinigung().bereinigen(
            haendlerRepository: speicher, logoSpeicher: logos)

        #expect(ergebnis == .bereinigt(anzahl: 0))
        #expect(existiert(liveURL(basis, archiviert.metadaten.id)))
    }

    @Test("T-33: Ein Deskriptor ohne Datei wird von der Bereinigung nie angetastet")
    func testDeskriptorOhneDateiBleibtErhalten() async throws {
        let (speicher, logos, _) = try neueUmgebung()
        let haendler = try await haendlerMitLogo(
            name: "Rewe", daten: bytes(0x04), speicher: speicher, logos: logos)
        // Die Datei geht verloren – der Deskriptor ist der Anker für die Reparatur (E-9, I-10).
        try await logos.entfernen(haendlerID: haendler.metadaten.id)

        _ = try await HaendlerLogoBereinigung().bereinigen(haendlerRepository: speicher, logoSpeicher: logos)

        let repo: any HaendlerRepository = speicher
        let gelesen = try #require(await repo.finden(id: haendler.metadaten.id))
        #expect(gelesen.logo == haendler.logo)
        #expect(await logos.befund(haendlerID: haendler.metadaten.id, deskriptor: try #require(gelesen.logo)) == .fehlt)
    }

    @Test("T-33: Bereitgestellte Dateien überstehen die Bereinigung unverändert")
    func testEingehendeDateienBleibenUnberuehrt() async throws {
        let (speicher, logos, basis) = try neueUmgebung()
        let eingehendeID = UUID()
        let eingehendeDaten = bytes(0x05)
        let fehler = await logos.bereitstellen([
            BereitgestelltesLogo(
                haendlerID: eingehendeID,
                daten: eingehendeDaten,
                deskriptor: HaendlerLogo.fuer(daten: eingehendeDaten)
            )
        ])
        #expect(fehler.isEmpty)

        let ergebnis = try await HaendlerLogoBereinigung().bereinigen(
            haendlerRepository: speicher, logoSpeicher: logos)

        // Zu `eingehendeID` gibt es keine Händlerzeile – läse die Bereinigung das Arbeitsverzeichnis
        // mit, würde sie die Datei genau hier löschen und einen laufenden Import beschädigen.
        #expect(ergebnis == .bereinigt(anzahl: 0))
        let eingehendeDatei =
            basis
            .appendingPathComponent(DateibasierterHaendlerLogoSpeicher.eingehendVerzeichnisname)
            .appendingPathComponent("\(eingehendeID.uuidString).jpg")
        #expect(try Data(contentsOf: eingehendeDatei) == eingehendeDaten)
    }

    @Test("T-33: Solange ein Rückstellbestand existiert, wird gar nicht bereinigt")
    func testBereinigungSetztBeiUnvollstaendigemImportAus() async throws {
        let (speicher, logos, basis) = try neueUmgebung()
        let verwaist = UUID()
        try await logos.schreiben(haendlerID: verwaist, daten: bytes(0x06), kantenlaenge: 512)
        // Ein zurückgestellter Bestand bedeutet: Ein Import ist unvollständig geblieben, der
        // Datenbestand ist noch in Reparatur. Jetzt zu löschen wäre verfrüht.
        try await logos.liveVerzeichnisZurueckstellen()
        try await logos.schreiben(haendlerID: verwaist, daten: bytes(0x07), kantenlaenge: 512)

        let ergebnis = try await HaendlerLogoBereinigung().bereinigen(
            haendlerRepository: speicher, logoSpeicher: logos)

        #expect(ergebnis == .uebersprungen)
        #expect(existiert(liveURL(basis, verwaist)))
        let vorherigeDatei =
            basis
            .appendingPathComponent(DateibasierterHaendlerLogoSpeicher.vorherigVerzeichnisname)
            .appendingPathComponent("\(verwaist.uuidString).jpg")
        #expect(try Data(contentsOf: vorherigeDatei) == bytes(0x06))
    }

    @Test("T-33: Nach Abschluss des Imports bereinigt derselbe Aufruf wieder regulär")
    func testBereinigungLaeuftNachAbschlussWieder() async throws {
        let (speicher, logos, basis) = try neueUmgebung()
        let verwaist = UUID()
        try await logos.schreiben(haendlerID: verwaist, daten: bytes(0x08), kantenlaenge: 512)
        try await logos.liveVerzeichnisZurueckstellen()
        try await logos.schreiben(haendlerID: verwaist, daten: bytes(0x09), kantenlaenge: 512)
        try await logos.zurueckgestelltesEntfernen()

        let ergebnis = try await HaendlerLogoBereinigung().bereinigen(
            haendlerRepository: speicher, logoSpeicher: logos)

        #expect(ergebnis == .bereinigt(anzahl: 1))
        #expect(!existiert(liveURL(basis, verwaist)))
    }

    @Test("T-33: Ohne jede Logodatei ist die Bereinigung ein No-op")
    func testLeererBestand() async throws {
        let (speicher, logos, _) = try neueUmgebung()
        let ergebnis = try await HaendlerLogoBereinigung().bereinigen(
            haendlerRepository: speicher, logoSpeicher: logos)
        #expect(ergebnis == .bereinigt(anzahl: 0))
    }

    // MARK: - Erhalt beim gewöhnlichen Bearbeiten

    @Test("Namensänderung lässt Logo-Deskriptor und Logodatei unverändert")
    func testNamensaenderungBewahrtLogo() async throws {
        let (speicher, logos, basis) = try neueUmgebung()
        let daten = bytes(0x0A)
        let haendler = try await haendlerMitLogo(name: "Edeka", daten: daten, speicher: speicher, logos: logos)
        let repo: any HaendlerRepository = speicher

        let umbenannt = try await repo.speichern(
            try Haendler(
                metadaten: haendler.metadaten,
                anzeigename: "Edeka Center",
                standardKategorieID: haendler.standardKategorieID,
                symbol: nil,
                logo: haendler.logo,
                archiviert: haendler.archiviert
            ),
            heute: try heute()
        )

        #expect(umbenannt.anzeigename == "Edeka Center")
        #expect(umbenannt.logo == haendler.logo)
        #expect(try Data(contentsOf: liveURL(basis, haendler.metadaten.id)) == daten)
        let deskriptor = try #require(umbenannt.logo)
        #expect(await logos.befund(haendlerID: haendler.metadaten.id, deskriptor: deskriptor) == .gueltig)
    }

    @Test("Standardkategorie setzen lässt Logo-Deskriptor und Logodatei unverändert")
    func testStandardkategorieAenderungBewahrtLogo() async throws {
        let (speicher, logos, basis) = try neueUmgebung()
        let tag = try heute()
        let daten = bytes(0x0B)
        let haendler = try await haendlerMitLogo(name: "Rewe", daten: daten, speicher: speicher, logos: logos)

        let kategorieRepo: any KategorieRepository = speicher
        let kategorie = try await kategorieRepo.speichern(
            try Kategorie(metadaten: try testMetadaten(tag: tag), name: "Lebensmittel", sortierung: 0),
            heute: tag
        )

        let repo: any HaendlerRepository = speicher
        let mitKategorie = try await repo.speichern(
            try Haendler(
                metadaten: haendler.metadaten,
                anzeigename: haendler.anzeigename,
                standardKategorieID: kategorie.metadaten.id,
                symbol: nil,
                logo: haendler.logo,
                archiviert: haendler.archiviert
            ),
            heute: tag
        )

        #expect(mitKategorie.standardKategorieID == kategorie.metadaten.id)
        #expect(mitKategorie.logo == haendler.logo)
        #expect(try Data(contentsOf: liveURL(basis, haendler.metadaten.id)) == daten)
    }

    @Test("Ein Händler kann nie gleichzeitig Symbol und Logo tragen (I-4)")
    func testSymbolUndLogoSchliessenSichAus() async throws {
        let (speicher, logos, _) = try neueUmgebung()
        let haendler = try await haendlerMitLogo(name: "Aldi", daten: bytes(0x0C), speicher: speicher, logos: logos)

        #expect(throws: HaendlerFehler.symbolUndLogoGleichzeitig) {
            _ = try Haendler(
                metadaten: haendler.metadaten,
                anzeigename: haendler.anzeigename,
                symbol: "cart",
                logo: haendler.logo
            )
        }
    }
}
