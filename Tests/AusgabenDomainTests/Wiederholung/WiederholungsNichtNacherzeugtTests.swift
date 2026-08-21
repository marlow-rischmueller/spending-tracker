import AusgabenDomain
import Foundation
import Testing

@Suite("WiederholungsNichtNacherzeugt")
struct WiederholungsNichtNacherzeugtTests {
    @Test("Monatliche Regel mit .nurAbHeute: liefert exakt die zwischen Startdatum und erzeugungAb fälligen Termine")
    func testNurAbHeuteLiefertUebergangeneTermine() throws {
        let startdatum = try tag(2026, 1, 1)
        let erzeugungAb = try tag(2026, 3, 1)
        let serie = try testSerie(erzeugungAb: erzeugungAb)
        let version = try testVersion(
            serieID: serie.metadaten.id, wirksamAb: startdatum, intervall: try monatlich(),
            anker: try Terminanker(tagImMonat: 1)
        )

        let nichtNacherzeugt = WiederholungsNichtNacherzeugt.ermitteln(serie: serie, versionen: [version], pausen: [])

        // Ein unabhängig gerechneter Referenzwert: dieselbe Serie mit erzeugungAb == startdatum
        // erzeugt bis knapp vor die reale erzeugungAb-Grenze exakt diese Termine – Regressionstest
        // gegen doppelte Zählung mit der realen Erzeugung.
        let referenzSerie = try testSerie(erzeugungAb: startdatum)
        let referenz = WiederholungsFaelligkeitsberechnung.faelligeTermine(
            serie: referenzSerie, versionen: [version], pausen: [], bereitsVorhanden: [],
            bis: erzeugungAb.plus(tage: -1)
        ).map(\.datum)

        #expect(nichtNacherzeugt == referenz)
        #expect(nichtNacherzeugt == [try tag(2026, 1, 1), try tag(2026, 2, 1)])
    }

    @Test("startdatum >= erzeugungAb (kein F-16-Rückstand) liefert eine leere Liste")
    func testKeinRueckstandLiefertLeereListe() throws {
        let heute = try tag(2026, 3, 1)
        let serie = try testSerie(erzeugungAb: heute)
        let version = try testVersion(
            serieID: serie.metadaten.id, wirksamAb: heute, intervall: try monatlich(),
            anker: try Terminanker(tagImMonat: 1)
        )
        let nichtNacherzeugt = WiederholungsNichtNacherzeugt.ermitteln(serie: serie, versionen: [version], pausen: [])
        #expect(nichtNacherzeugt.isEmpty)
    }

    @Test("„vergangene Termine nacherzeugen“ (erzeugungAb == startdatum) liefert eine leere Liste")
    func testVergangeneTermineNacherzeugenLiefertLeereListe() throws {
        let startdatum = try tag(2025, 1, 1)
        let serie = try testSerie(erzeugungAb: startdatum)
        let version = try testVersion(
            serieID: serie.metadaten.id, wirksamAb: startdatum, intervall: try monatlich(),
            anker: try Terminanker(tagImMonat: 1)
        )
        let nichtNacherzeugt = WiederholungsNichtNacherzeugt.ermitteln(serie: serie, versionen: [version], pausen: [])
        #expect(nichtNacherzeugt.isEmpty)
    }

    @Test("Ein Zeitplanwechsel vor erzeugungAb wird korrekt über beide Epochen berücksichtigt")
    func testZeitplanwechselVorErzeugungAb() throws {
        let startdatum = try tag(2026, 1, 1)
        let stichtag = try tag(2026, 2, 15)
        let erzeugungAb = try tag(2026, 4, 1)
        let serie = try testSerie(erzeugungAb: erzeugungAb)
        let ersteVersion = try testVersion(
            serieID: serie.metadaten.id, wirksamAb: startdatum, wirksamBis: stichtag.plus(tage: -1),
            intervall: try monatlich(), anker: try Terminanker(tagImMonat: 1)
        )
        let zweiteVersion = try testVersion(
            serieID: serie.metadaten.id, wirksamAb: stichtag,
            intervall: try Wiederholungsintervall(einheit: .monate, vielfaches: 1),
            anker: try Terminanker(tagImMonat: 15)
        )

        let nichtNacherzeugt = WiederholungsNichtNacherzeugt.ermitteln(
            serie: serie, versionen: [ersteVersion, zweiteVersion], pausen: []
        )

        // Epoche 1 (alter Zeitplan, Anker 1) bleibt bis zu ihrem wirksamBis (Stichtag minus ein Tag)
        // in eigener Kadenz fällig – 1. Januar und 1. Februar; Epoche 2 (neuer Zeitplan, Anker 15)
        // beginnt exakt am Stichtag – 15. Februar und 15. März.
        #expect(
            nichtNacherzeugt == [
                try tag(2026, 1, 1), try tag(2026, 2, 1), try tag(2026, 2, 15), try tag(2026, 3, 15),
            ]
        )
    }

    @Test("Eine Pause vor erzeugungAb unterdrückt die entsprechenden Termine auch hier")
    func testPauseVorErzeugungAbUnterdruecktTermine() throws {
        let startdatum = try tag(2026, 1, 1)
        let erzeugungAb = try tag(2026, 4, 1)
        let serie = try testSerie(erzeugungAb: erzeugungAb)
        let version = try testVersion(
            serieID: serie.metadaten.id, wirksamAb: startdatum, intervall: try monatlich(),
            anker: try Terminanker(tagImMonat: 1)
        )
        let pause = try testPause(serieID: serie.metadaten.id, von: try tag(2026, 2, 1), bis: try tag(2026, 2, 28))

        let nichtNacherzeugt = WiederholungsNichtNacherzeugt.ermitteln(
            serie: serie, versionen: [version], pausen: [pause]
        )

        #expect(nichtNacherzeugt == [try tag(2026, 1, 1), try tag(2026, 3, 1)])
    }

    @Test("Leere Versionenliste liefert eine leere Liste")
    func testLeereVersionenListe() throws {
        let serie = try testSerie(erzeugungAb: try tag(2026, 3, 1))
        let nichtNacherzeugt = WiederholungsNichtNacherzeugt.ermitteln(serie: serie, versionen: [], pausen: [])
        #expect(nichtNacherzeugt.isEmpty)
    }
}
