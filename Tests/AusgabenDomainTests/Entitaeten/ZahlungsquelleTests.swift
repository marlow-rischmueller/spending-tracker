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

    // MARK: - P9.1: Standardmarkierung (E-10)

    @Test("istStandard ist ohne Angabe false")
    func testIstStandardVorgabewert() throws {
        let zahlungsquelle = try Zahlungsquelle(metadaten: testMetadaten(), name: "Girokonto", sortierung: 0)
        #expect(!zahlungsquelle.istStandard)
    }

    /// Die Auflösung des Falls „archivierte Standardquelle" gehört laut E-10/I-6 in **eine**
    /// Transaktion gemeinsam mit der Umsetzung auf eine andere Quelle – `archivieren()` darf die
    /// Markierung deshalb nicht still löschen.
    @Test("archivieren() lässt die Standardmarkierung unverändert")
    func testArchivierenBehaeltStandardmarkierung() throws {
        let zahlungsquelle = try Zahlungsquelle(
            metadaten: testMetadaten(),
            name: "Bargeld",
            sortierung: 0,
            istStandard: true
        )
        #expect(zahlungsquelle.archivieren().istStandard)
        #expect(zahlungsquelle.archivieren().entarchivieren().istStandard)
    }

    @Test("mitMetadaten behält die Standardmarkierung")
    func testMitMetadatenBehaeltStandardmarkierung() throws {
        let original = try Zahlungsquelle(
            metadaten: try testMetadaten(revision: 1),
            name: "Girokonto",
            sortierung: 0,
            istStandard: true
        )
        #expect(original.mitMetadaten(try testMetadaten(revision: 5)).istStandard)
    }

    @Test("Codable-Roundtrip erhält die Standardmarkierung")
    func testCodableRoundtripMitStandardmarkierung() throws {
        let original = try Zahlungsquelle(
            metadaten: try testMetadaten(revision: 4),
            name: "Girokonto",
            symbol: "creditcard",
            sortierung: 2,
            istStandard: true
        )
        let daten = try JSONEncoder().encode(original)
        #expect(try JSONDecoder().decode(Zahlungsquelle.self, from: daten) == original)
    }

    /// Rückwärtskompatibilität (E-10, T-22): Eine Sicherungsdatei der Formatversion 1 kennt
    /// `istStandard` nicht und muss weiterhin vollständig lesbar sein – mit `false` als Ergebnis.
    @Test("Ein Zahlungsquellen-JSON ohne istStandard bleibt lesbar (Formatversion 1)")
    func testDecodeOhneIstStandard() throws {
        let metadaten = try testMetadaten(revision: 3)
        let alt = """
            {
              "metadaten": \(String(data: try JSONEncoder().encode(metadaten), encoding: .utf8)!),
              "name": "Girokonto",
              "sortierung": 0,
              "archiviert": false
            }
            """
        let dekodiert = try JSONDecoder().decode(Zahlungsquelle.self, from: Data(alt.utf8))
        #expect(dekodiert.name == "Girokonto")
        #expect(!dekodiert.istStandard)
    }
}
