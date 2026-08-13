import AusgabenDomain
import Foundation
import Testing

/// Tests für `Zahlungsquelle`: Namensvalidierung, Archivierung und Codable-Roundtrip (F-08 – rein
/// organisatorisch, keine Kontodaten).
@Suite("Zahlungsquelle")
struct ZahlungsquelleTests {

    @Test("Eine Zahlungsquelle mit gültigem Namen wird erzeugt")
    func testGueltigeZahlungsquelle() throws {
        let zahlungsquelle = try Zahlungsquelle(metadaten: testMetadaten(), name: "Girokonto", sortierung: 0)
        #expect(zahlungsquelle.name == "Girokonto")
        #expect(zahlungsquelle.archiviert == false)
    }

    @Test("Ein leerer Name ist ungültig", arguments: ["", "   "])
    func testLeererNameUngueltig(name: String) throws {
        #expect(throws: ZahlungsquelleFehler.self) {
            _ = try Zahlungsquelle(metadaten: try testMetadaten(), name: name, sortierung: 0)
        }
    }

    @Test("archivieren() und entarchivieren() setzen den Archivierungsstatus")
    func testArchivierenUndEntarchivieren() throws {
        let zahlungsquelle = try Zahlungsquelle(metadaten: testMetadaten(), name: "Bargeld", sortierung: 0)
        let archiviert = zahlungsquelle.archivieren()
        #expect(archiviert.archiviert == true)
        let entarchiviert = archiviert.entarchivieren()
        #expect(entarchiviert.archiviert == false)
    }

    @Test("mitMetadaten ersetzt ausschließlich die Metadaten")
    func testMitMetadatenErsetztNurMetadaten() throws {
        let original = try Zahlungsquelle(metadaten: try testMetadaten(revision: 1), name: "Girokonto", sortierung: 0)
        let neueMetadaten = try testMetadaten(revision: 5)
        let ersetzt = original.mitMetadaten(neueMetadaten)
        #expect(ersetzt.metadaten == neueMetadaten)
        #expect(ersetzt.name == original.name)
    }

    @Test("Codable-Roundtrip liefert eine identische Zahlungsquelle")
    func testCodableRoundtrip() throws {
        let original = try Zahlungsquelle(
            metadaten: try testMetadaten(revision: 7),
            name: "Kreditkarte",
            symbol: "creditcard",
            sortierung: 2,
            archiviert: false
        )
        let daten = try JSONEncoder().encode(original)
        let dekodiert = try JSONDecoder().decode(Zahlungsquelle.self, from: daten)
        #expect(dekodiert == original)
    }
}
