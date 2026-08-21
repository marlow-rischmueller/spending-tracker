import AusgabenDomain
import Foundation
import Testing

@Suite("WiederholungsVorschau")
struct WiederholungsVorschauTests {
    @Test("Liefert ausschließlich Termine nach heute")
    func testNurTermineNachHeute() throws {
        let serieID = UUID()
        let serie = try testSerie(erzeugungAb: try tag(2026, 1, 1))
        let version = try testVersion(
            serieID: serieID,
            wirksamAb: try tag(2026, 1, 1),
            intervall: try monatlich(),
            anker: try Terminanker(tagImMonat: 1)
        )
        let heute = try tag(2026, 3, 15)
        let termine = WiederholungsVorschau.kommendeTermine(
            serie: serie,
            versionen: [version],
            pausen: [],
            bereitsVorhanden: [try tag(2026, 1, 1), try tag(2026, 2, 1), try tag(2026, 3, 1)],
            heute: heute,
            horizont: try tag(2026, 6, 30)
        ).map(\.datum)
        #expect(termine == [try tag(2026, 4, 1), try tag(2026, 5, 1), try tag(2026, 6, 1)])
        #expect(termine.allSatisfy { $0 > heute })
    }

    @Test("Ein bereits explizit übersprungener künftiger Termin erscheint nicht in der Vorschau")
    func testUebersprungenerTerminFehltInVorschau() throws {
        let serieID = UUID()
        let serie = try testSerie(erzeugungAb: try tag(2026, 1, 1))
        let version = try testVersion(
            serieID: serieID,
            wirksamAb: try tag(2026, 1, 1),
            intervall: try monatlich(),
            anker: try Terminanker(tagImMonat: 1)
        )
        let heute = try tag(2026, 3, 15)
        let termine = WiederholungsVorschau.kommendeTermine(
            serie: serie,
            versionen: [version],
            pausen: [],
            bereitsVorhanden: [
                try tag(2026, 1, 1), try tag(2026, 2, 1), try tag(2026, 3, 1),
                try tag(2026, 4, 1),  // explizit übersprungen, gleich welcher Status
            ],
            heute: heute,
            horizont: try tag(2026, 5, 31)
        ).map(\.datum)
        #expect(termine == [try tag(2026, 5, 1)])
    }

    @Test("Vorschau einer gekündigten Serie liefert eine entsprechend verkürzte Liste")
    func testVorschauGekuendigterSerie() throws {
        let serieID = UUID()
        let serie = try testSerie(erzeugungAb: try tag(2026, 1, 1), beendetAm: try tag(2026, 4, 1))
        let version = try testVersion(
            serieID: serieID,
            wirksamAb: try tag(2026, 1, 1),
            intervall: try monatlich(),
            anker: try Terminanker(tagImMonat: 1)
        )
        let termine = WiederholungsVorschau.kommendeTermine(
            serie: serie,
            versionen: [version],
            pausen: [],
            bereitsVorhanden: [try tag(2026, 1, 1), try tag(2026, 2, 1)],
            heute: try tag(2026, 2, 15),
            horizont: try tag(2026, 12, 31)
        ).map(\.datum)
        #expect(termine == [try tag(2026, 3, 1)], "Termine ab beendetAm dürfen nicht mehr erscheinen.")
    }

    @Test("Vorschau einer pausierten Serie liefert eine leere Liste")
    func testVorschauPausierterSerie() throws {
        let serieID = UUID()
        let serie = try testSerie(erzeugungAb: try tag(2026, 1, 1))
        let version = try testVersion(
            serieID: serieID,
            wirksamAb: try tag(2026, 1, 1),
            intervall: try monatlich(),
            anker: try Terminanker(tagImMonat: 1)
        )
        let pause = try testPause(serieID: serieID, von: try tag(2026, 1, 1), bis: nil)
        let termine = WiederholungsVorschau.kommendeTermine(
            serie: serie,
            versionen: [version],
            pausen: [pause],
            bereitsVorhanden: [],
            heute: try tag(2026, 2, 15),
            horizont: try tag(2026, 6, 30)
        )
        #expect(termine.isEmpty)
    }
}
