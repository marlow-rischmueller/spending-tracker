import AusgabenDomain
import Foundation
import Testing

@Suite("WiederholungsSerie")
struct WiederholungsSerieTests {
    @Test("Name ist optional, beendetAm ist standardmäßig nil")
    func testVorgabewerte() throws {
        let serie = try testSerie(erzeugungAb: try tag(2026, 1, 1))
        #expect(serie.name == nil)
        #expect(serie.beendetAm == nil)
    }

    @Test("mitMetadaten tauscht ausschließlich die Metadaten aus")
    func testMitMetadaten() throws {
        let serie = try testSerie(erzeugungAb: try tag(2026, 1, 1), name: "Miete")
        let neueMetadaten = try testMetadaten(revision: 2)
        let aktualisiert = serie.mitMetadaten(neueMetadaten)
        #expect(aktualisiert.metadaten == neueMetadaten)
        #expect(aktualisiert.name == serie.name)
        #expect(aktualisiert.erzeugungAb == serie.erzeugungAb)
    }

    @Test("Codable-Roundtrip, auch mit gesetztem beendetAm")
    func testCodableRoundtrip() throws {
        let serie = try testSerie(erzeugungAb: try tag(2026, 1, 1), beendetAm: try tag(2026, 6, 1), name: "Abo")
        let kodiert = try JSONEncoder().encode(serie)
        let dekodiert = try JSONDecoder().decode(WiederholungsSerie.self, from: kodiert)
        #expect(dekodiert == serie)
    }
}
