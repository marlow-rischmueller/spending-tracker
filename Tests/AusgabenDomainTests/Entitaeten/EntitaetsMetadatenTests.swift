import AusgabenDomain
import Foundation
import Testing

/// Tests für `EntitaetsMetadaten`: die Invariante `erstelltAm <= geaendertAm` sowie Codable-Roundtrip
/// und -Ablehnung eines manipulierten Datensatzes (Produktspezifikation Kapitel 5, ADR-009 §4.2).
@Suite("EntitaetsMetadaten")
struct EntitaetsMetadatenTests {

    @Test("erstelltAm gleich geaendertAm ist gültig")
    func testErstelltGleichGeaendertGueltig() throws {
        let tag = try Kalendertag(jahr: 2026, monat: 3, tag: 1)
        let metadaten = try EntitaetsMetadaten(
            id: UUID(),
            erstelltAm: tag,
            geaendertAm: tag,
            aenderungskennung: Aenderungskennung(revision: 1, geraeteID: UUID())
        )
        #expect(metadaten.erstelltAm == tag)
        #expect(metadaten.geaendertAm == tag)
    }

    @Test("geaendertAm nach erstelltAm ist gültig")
    func testGeaendertNachErstelltGueltig() throws {
        let erstellt = try Kalendertag(jahr: 2026, monat: 3, tag: 1)
        let geaendert = try Kalendertag(jahr: 2026, monat: 3, tag: 15)
        let metadaten = try EntitaetsMetadaten(
            id: UUID(),
            erstelltAm: erstellt,
            geaendertAm: geaendert,
            aenderungskennung: Aenderungskennung(revision: 2, geraeteID: UUID())
        )
        #expect(metadaten.geaendertAm == geaendert)
    }

    @Test("geaendertAm vor erstelltAm ist ungültig")
    func testGeaendertVorErstelltUngueltig() throws {
        let erstellt = try Kalendertag(jahr: 2026, monat: 3, tag: 15)
        let geaendert = try Kalendertag(jahr: 2026, monat: 3, tag: 1)
        #expect(throws: EntitaetsMetadatenFehler.self) {
            _ = try EntitaetsMetadaten(
                id: UUID(),
                erstelltAm: erstellt,
                geaendertAm: geaendert,
                aenderungskennung: Aenderungskennung(revision: 1, geraeteID: UUID())
            )
        }
    }

    @Test("aktualisiert(...) liefert eine Kopie mit neuem Änderungszeitpunkt und neuer Kennung")
    func testAktualisiertLiefertKopie() throws {
        let original = try testMetadaten(revision: 1)
        let neuesDatum = try Kalendertag(jahr: 2026, monat: 6, tag: 1)
        let neueKennung = Aenderungskennung(revision: 2, geraeteID: UUID())
        let aktualisiert = try original.aktualisiert(geaendertAm: neuesDatum, aenderungskennung: neueKennung)

        #expect(aktualisiert.id == original.id)
        #expect(aktualisiert.erstelltAm == original.erstelltAm)
        #expect(aktualisiert.geaendertAm == neuesDatum)
        #expect(aktualisiert.aenderungskennung == neueKennung)
    }

    @Test("neuAngelegt liefert erstelltAm == geaendertAm == heute mit frischer ID")
    func testNeuAngelegtLiefertPlatzhalter() throws {
        let heute = try Kalendertag(jahr: 2026, monat: 8, tag: 14)
        let erste = EntitaetsMetadaten.neuAngelegt(heute: heute)
        let zweite = EntitaetsMetadaten.neuAngelegt(heute: heute)

        #expect(erste.erstelltAm == heute)
        #expect(erste.geaendertAm == heute)
        #expect(erste.id != zweite.id)
    }

    @Test("Codable-Roundtrip liefert identische Metadaten")
    func testCodableRoundtrip() throws {
        let original = try testMetadaten(revision: 5)
        let daten = try JSONEncoder().encode(original)
        let dekodiert = try JSONDecoder().decode(EntitaetsMetadaten.self, from: daten)
        #expect(dekodiert == original)
    }

    /// Spiegelt exakt die Kodierungsform von `EntitaetsMetadaten`, um im Test gezielt einen fachlich
    /// ungültigen Rohdatensatz zu bauen (z. B. aus einer manipulierten oder fehlerhaften Importdatei),
    /// ohne handgeschriebenes JSON pflegen zu müssen.
    private struct RohMetadaten: Encodable {
        let id: UUID
        let erstelltAm: Kalendertag
        let geaendertAm: Kalendertag
        let aenderungskennung: Aenderungskennung
    }

    @Test("Codable lehnt einen manipulierten Datensatz mit geaendertAm vor erstelltAm ab")
    func testCodableLehntUngueltigenDatensatzAb() throws {
        let roh = RohMetadaten(
            id: UUID(),
            erstelltAm: try Kalendertag(jahr: 2026, monat: 3, tag: 15),
            geaendertAm: try Kalendertag(jahr: 2026, monat: 3, tag: 1),
            aenderungskennung: Aenderungskennung(revision: 1, geraeteID: UUID())
        )
        let daten = try JSONEncoder().encode(roh)
        #expect(throws: DecodingError.self) {
            _ = try JSONDecoder().decode(EntitaetsMetadaten.self, from: daten)
        }
    }
}
