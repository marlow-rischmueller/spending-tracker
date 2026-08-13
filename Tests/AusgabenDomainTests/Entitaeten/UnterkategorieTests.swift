import AusgabenDomain
import Foundation
import Testing

/// Tests für `Unterkategorie`: Namensvalidierung, Archivierung und Codable-Roundtrip. Die
/// Unveränderlichkeit von `elternKategorieID` (Kleinere Präzisierungen: keine Verschiebbarkeit in
/// eine andere Hauptkategorie) ist strukturell durch das Fehlen einer entsprechenden Methode
/// sichergestellt und braucht daher keinen eigenen Testfall.
@Suite("Unterkategorie")
struct UnterkategorieTests {

    @Test("Eine Unterkategorie mit gültigem Namen wird erzeugt")
    func testGueltigeUnterkategorie() throws {
        let elternID = UUID()
        let unterkategorie = try Unterkategorie(
            metadaten: testMetadaten(),
            elternKategorieID: elternID,
            name: "Café",
            sortierung: 0
        )
        #expect(unterkategorie.name == "Café")
        #expect(unterkategorie.elternKategorieID == elternID)
        #expect(unterkategorie.archiviert == false)
    }

    @Test("Ein leerer Name ist ungültig", arguments: ["", "   "])
    func testLeererNameUngueltig(name: String) throws {
        #expect(throws: UnterkategorieFehler.self) {
            _ = try Unterkategorie(
                metadaten: try testMetadaten(),
                elternKategorieID: UUID(),
                name: name,
                sortierung: 0
            )
        }
    }

    @Test("archivieren() und entarchivieren() setzen den Archivierungsstatus")
    func testArchivierenUndEntarchivieren() throws {
        let unterkategorie = try Unterkategorie(
            metadaten: testMetadaten(),
            elternKategorieID: UUID(),
            name: "Restaurant",
            sortierung: 0
        )
        let archiviert = unterkategorie.archivieren()
        #expect(archiviert.archiviert == true)
        let entarchiviert = archiviert.entarchivieren()
        #expect(entarchiviert.archiviert == false)
    }

    @Test("mitMetadaten ersetzt ausschließlich die Metadaten")
    func testMitMetadatenErsetztNurMetadaten() throws {
        let original = try Unterkategorie(
            metadaten: try testMetadaten(revision: 1),
            elternKategorieID: UUID(),
            name: "Café",
            sortierung: 0
        )
        let neueMetadaten = try testMetadaten(revision: 5)
        let ersetzt = original.mitMetadaten(neueMetadaten)
        #expect(ersetzt.metadaten == neueMetadaten)
        #expect(ersetzt.name == original.name)
        #expect(ersetzt.elternKategorieID == original.elternKategorieID)
    }

    @Test("Codable-Roundtrip liefert eine identische Unterkategorie")
    func testCodableRoundtrip() throws {
        let original = try Unterkategorie(
            metadaten: try testMetadaten(revision: 4),
            elternKategorieID: UUID(),
            name: "Café",
            symbol: "cup.and.saucer",
            farbe: nil,
            sortierung: 1,
            archiviert: true
        )
        let daten = try JSONEncoder().encode(original)
        let dekodiert = try JSONDecoder().decode(Unterkategorie.self, from: daten)
        #expect(dekodiert == original)
    }
}
