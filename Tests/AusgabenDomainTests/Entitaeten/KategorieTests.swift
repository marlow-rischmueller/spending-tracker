import AusgabenDomain
import Foundation
import Testing

/// Tests für `Kategorie`: Namensvalidierung sowie die Invariante, dass die Systemkategorie
/// „Sonstiges“ nicht archiviert werden kann (F-07), unabhängig vom Entstehungsweg.
@Suite("Kategorie")
struct KategorieTests {

    @Test("Eine Kategorie mit gültigem Namen wird erzeugt")
    func testGueltigeKategorie() throws {
        let kategorie = try Kategorie(metadaten: testMetadaten(), name: "Lebensmittel", sortierung: 0)
        #expect(kategorie.name == "Lebensmittel")
        #expect(kategorie.archiviert == false)
        #expect(kategorie.istSystemkategorie == false)
    }

    @Test("Ein leerer Name ist ungültig", arguments: ["", "   ", "\n"])
    func testLeererNameUngueltig(name: String) throws {
        #expect(throws: KategorieFehler.self) {
            _ = try Kategorie(metadaten: try testMetadaten(), name: name, sortierung: 0)
        }
    }

    @Test("Eine bereits archivierte Systemkategorie ist bei der Erzeugung ungültig")
    func testArchivierteSystemkategorieBeiErzeugungUngueltig() throws {
        #expect(throws: KategorieFehler.self) {
            _ = try Kategorie(
                metadaten: try testMetadaten(),
                name: "Sonstiges",
                sortierung: 0,
                istSystemkategorie: true,
                archiviert: true
            )
        }
    }

    @Test("archivieren() schlägt für die Systemkategorie fehl")
    func testArchivierenSystemkategorieSchlaegtFehl() throws {
        let sonstiges = try Kategorie(
            metadaten: testMetadaten(),
            name: "Sonstiges",
            sortierung: 0,
            istSystemkategorie: true
        )
        #expect(throws: KategorieFehler.self) {
            _ = try sonstiges.archivieren()
        }
    }

    @Test("archivieren() setzt archiviert bei einer normalen Kategorie")
    func testArchivierenNormaleKategorie() throws {
        let kategorie = try Kategorie(metadaten: testMetadaten(), name: "Freizeit", sortierung: 0)
        let archiviert = try kategorie.archivieren()
        #expect(archiviert.archiviert == true)
        #expect(archiviert.name == kategorie.name)
    }

    @Test("entarchivieren() hebt die Archivierung wieder auf")
    func testEntarchivieren() throws {
        let kategorie = try Kategorie(metadaten: testMetadaten(), name: "Freizeit", sortierung: 0)
        let archiviert = try kategorie.archivieren()
        let entarchiviert = archiviert.entarchivieren()
        #expect(entarchiviert.archiviert == false)
    }

    @Test("Die Systemkategorie kann umbenannt werden")
    func testSystemkategorieUmbenennbar() throws {
        let sonstiges = try Kategorie(
            metadaten: testMetadaten(),
            name: "Sonstiges",
            sortierung: 0,
            istSystemkategorie: true
        )
        let umbenannt = try Kategorie(
            metadaten: sonstiges.metadaten,
            name: "Verschiedenes",
            sortierung: sonstiges.sortierung,
            istSystemkategorie: sonstiges.istSystemkategorie
        )
        #expect(umbenannt.name == "Verschiedenes")
        #expect(umbenannt.istSystemkategorie == true)
        #expect(umbenannt.archiviert == false)
    }

    @Test("Codable-Roundtrip liefert eine identische Kategorie")
    func testCodableRoundtrip() throws {
        let original = try Kategorie(
            metadaten: try testMetadaten(revision: 2),
            name: "Wohnen",
            symbol: "house",
            farbe: "#4A90D9",
            sortierung: 3,
            istSystemkategorie: false,
            archiviert: false
        )
        let daten = try JSONEncoder().encode(original)
        let dekodiert = try JSONDecoder().decode(Kategorie.self, from: daten)
        #expect(dekodiert == original)
    }

    /// Spiegelt die Kodierungsform von `Kategorie`, um gezielt einen fachlich ungültigen Rohdatensatz
    /// (archivierte Systemkategorie) zu bauen, wie er etwa aus einer manipulierten Importdatei
    /// stammen könnte.
    private struct RohKategorie: Encodable {
        let metadaten: EntitaetsMetadaten
        let name: String
        let symbol: String?
        let farbe: String?
        let sortierung: Int
        let istSystemkategorie: Bool
        let archiviert: Bool
    }

    @Test("mitMetadaten ersetzt ausschließlich die Metadaten")
    func testMitMetadatenErsetztNurMetadaten() throws {
        let original = try Kategorie(metadaten: try testMetadaten(revision: 1), name: "Lebensmittel", sortierung: 0)
        let neueMetadaten = try testMetadaten(revision: 5)
        let ersetzt = original.mitMetadaten(neueMetadaten)
        #expect(ersetzt.metadaten == neueMetadaten)
        #expect(ersetzt.name == original.name)
        #expect(ersetzt.sortierung == original.sortierung)
    }

    @Test("Codable lehnt eine archivierte Systemkategorie aus einem manipulierten Datensatz ab")
    func testCodableLehntArchivierteSystemkategorieAb() throws {
        let roh = RohKategorie(
            metadaten: try testMetadaten(),
            name: "Sonstiges",
            symbol: nil,
            farbe: nil,
            sortierung: 0,
            istSystemkategorie: true,
            archiviert: true
        )
        let daten = try JSONEncoder().encode(roh)
        #expect(throws: DecodingError.self) {
            _ = try JSONDecoder().decode(Kategorie.self, from: daten)
        }
    }
}
