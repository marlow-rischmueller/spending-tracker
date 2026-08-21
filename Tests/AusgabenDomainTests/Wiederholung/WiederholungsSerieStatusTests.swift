import AusgabenDomain
import Foundation
import Testing

@Suite("WiederholungsSerieStatus")
struct WiederholungsSerieStatusTests {
    @Test("Aktiv ohne jede Pause/Kündigung")
    func testAktivOhnePauseUndKuendigung() throws {
        let serie = try testSerie(erzeugungAb: try tag(2026, 1, 1))
        let status = WiederholungsSerieStatus.ermitteln(serie: serie, pausen: [], heute: try tag(2026, 3, 1))
        #expect(status == .aktiv)
    }

    @Test("Pausiert bei offener Pause (bis == nil), deren von <= heute")
    func testPausiertBeiOffenerPause() throws {
        let serie = try testSerie(erzeugungAb: try tag(2026, 1, 1))
        let pause = try testPause(serieID: serie.metadaten.id, von: try tag(2026, 2, 1), bis: nil)
        let status = WiederholungsSerieStatus.ermitteln(serie: serie, pausen: [pause], heute: try tag(2026, 3, 1))
        #expect(status == .pausiert)
    }

    @Test("Pausiert, wenn heute exakt auf der von-Grenze der Pause liegt")
    func testPausiertAnDerVonGrenze() throws {
        let serie = try testSerie(erzeugungAb: try tag(2026, 1, 1))
        let heute = try tag(2026, 2, 1)
        let pause = try testPause(serieID: serie.metadaten.id, von: heute, bis: try tag(2026, 2, 28))
        let status = WiederholungsSerieStatus.ermitteln(serie: serie, pausen: [pause], heute: heute)
        #expect(status == .pausiert)
    }

    @Test("Pausiert, wenn heute exakt auf der bis-Grenze der Pause liegt")
    func testPausiertAnDerBisGrenze() throws {
        let serie = try testSerie(erzeugungAb: try tag(2026, 1, 1))
        let bis = try tag(2026, 2, 28)
        let pause = try testPause(serieID: serie.metadaten.id, von: try tag(2026, 2, 1), bis: bis)
        let status = WiederholungsSerieStatus.ermitteln(serie: serie, pausen: [pause], heute: bis)
        #expect(status == .pausiert)
    }

    @Test("Nicht mehr pausiert am Tag nach dem bis-Datum")
    func testNichtMehrPausiertNachBis() throws {
        let serie = try testSerie(erzeugungAb: try tag(2026, 1, 1))
        let pause = try testPause(serieID: serie.metadaten.id, von: try tag(2026, 2, 1), bis: try tag(2026, 2, 28))
        let status = WiederholungsSerieStatus.ermitteln(serie: serie, pausen: [pause], heute: try tag(2026, 3, 1))
        #expect(status == .aktiv)
    }

    @Test("Gekündigt hat Vorrang vor einer gleichzeitig aktiven Pause")
    func testGekuendigtHatVorrangVorPause() throws {
        let heute = try tag(2026, 3, 1)
        let serie = try testSerie(erzeugungAb: try tag(2026, 1, 1), beendetAm: heute)
        let pause = try testPause(serieID: serie.metadaten.id, von: try tag(2026, 2, 1), bis: nil)
        let status = WiederholungsSerieStatus.ermitteln(serie: serie, pausen: [pause], heute: heute)
        #expect(status == .gekuendigt)
    }

    @Test("Gekündigt auch ohne jede Pause")
    func testGekuendigtOhnePause() throws {
        let serie = try testSerie(erzeugungAb: try tag(2026, 1, 1), beendetAm: try tag(2026, 6, 1))
        let status = WiederholungsSerieStatus.ermitteln(serie: serie, pausen: [], heute: try tag(2026, 3, 1))
        #expect(status == .gekuendigt)
    }

    @Test("Mehrere historische, nicht mehr greifende Pausen ergeben aktiv")
    func testMehrereHistorischePausenErgebenAktiv() throws {
        let serie = try testSerie(erzeugungAb: try tag(2026, 1, 1))
        let erstePause = try testPause(serieID: serie.metadaten.id, von: try tag(2026, 1, 5), bis: try tag(2026, 1, 31))
        let zweitePause = try testPause(
            serieID: serie.metadaten.id, von: try tag(2026, 2, 5), bis: try tag(2026, 2, 20))
        let status = WiederholungsSerieStatus.ermitteln(
            serie: serie, pausen: [erstePause, zweitePause], heute: try tag(2026, 3, 1)
        )
        #expect(status == .aktiv)
    }
}
