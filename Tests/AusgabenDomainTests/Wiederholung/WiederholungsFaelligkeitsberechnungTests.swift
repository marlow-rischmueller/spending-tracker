import AusgabenDomain
import Foundation
import Testing

@Suite("WiederholungsFaelligkeitsberechnung")
struct WiederholungsFaelligkeitsberechnungTests {
    @Test("Monatsanker 31 über 24 Folgemonate liefert die Monatsende-Regel korrekt, auch im Schaltjahr")
    func testMonatsanker31UeberVieleFolgemonate() throws {
        let serieID = UUID()
        let serie = try testSerie(erzeugungAb: try tag(2024, 1, 31))
        let anker = try Terminanker(tagImMonat: 31)
        let version = try testVersion(
            serieID: serieID,
            wirksamAb: try tag(2024, 1, 31),
            intervall: try monatlich(),
            anker: anker
        )
        let termine = WiederholungsFaelligkeitsberechnung.faelligeTermine(
            serie: serie,
            versionen: [version],
            pausen: [],
            bereitsVorhanden: [],
            bis: try tag(2026, 1, 31)
        )
        let daten = termine.map(\.datum)
        #expect(daten.contains(try tag(2024, 1, 31)))
        #expect(daten.contains(try tag(2024, 2, 29)), "2024 ist ein Schaltjahr – 29. Februar.")
        #expect(daten.contains(try tag(2024, 3, 31)), "Der Anker 31 muss nach dem kurzen Februar erhalten bleiben.")
        #expect(daten.contains(try tag(2024, 4, 30)))
        #expect(daten.contains(try tag(2025, 2, 28)), "2025 ist kein Schaltjahr.")
        #expect(daten.contains(try tag(2025, 3, 31)))
        #expect(daten.count == 25, "Von 31.01.2024 bis einschließlich 31.01.2026 sind das 25 monatliche Termine.")
    }

    @Test("Eine reine Inhaltsänderung verändert kein einziges Fälligkeitsdatum (Regressionstest gegen K3)")
    func testReineInhaltsaenderungAendertKeinFaelligkeitsdatum() throws {
        let serieID = UUID()
        let anker = try Terminanker(tagImMonat: 15)
        let intervall = try monatlich()
        let alteVersion = try testVersion(
            serieID: serieID,
            wirksamAb: try tag(2026, 1, 15),
            wirksamBis: try tag(2026, 3, 14),
            intervall: intervall,
            anker: anker,
            betragCent: 1000
        )
        let neueVersion = try testVersion(
            serieID: serieID,
            wirksamAb: try tag(2026, 3, 15),
            intervall: intervall,
            anker: anker,
            betragCent: 2000
        )
        let serie = try testSerie(erzeugungAb: try tag(2026, 1, 15))
        let termineMitAenderung = WiederholungsFaelligkeitsberechnung.faelligeTermine(
            serie: serie,
            versionen: [alteVersion, neueVersion],
            pausen: [],
            bereitsVorhanden: [],
            bis: try tag(2026, 6, 30)
        ).map(\.datum)
        let termineOhneAenderung = WiederholungsFaelligkeitsberechnung.faelligeTermine(
            serie: serie,
            versionen: [
                try testVersion(
                    serieID: serieID,
                    wirksamAb: try tag(2026, 1, 15),
                    intervall: intervall,
                    anker: anker,
                    betragCent: 1000
                )
            ],
            pausen: [],
            bereitsVorhanden: [],
            bis: try tag(2026, 6, 30)
        ).map(\.datum)
        #expect(termineMitAenderung == termineOhneAenderung)
        #expect(
            termineMitAenderung == [
                try tag(2026, 1, 15), try tag(2026, 2, 15), try tag(2026, 3, 15),
                try tag(2026, 4, 15), try tag(2026, 5, 15), try tag(2026, 6, 15),
            ])
    }

    @Test("Intervallwechsel monatlich -> vierteljährlich ab Stichtag mit Anker aus Stichtag")
    func testIntervallwechselMitAnkerAusStichtag() throws {
        let serieID = UUID()
        let alterAnker = try Terminanker(tagImMonat: 1)
        let alteVersion = try testVersion(
            serieID: serieID,
            wirksamAb: try tag(2026, 1, 1),
            wirksamBis: try tag(2026, 3, 14),
            intervall: try monatlich(),
            anker: alterAnker
        )
        let neuerAnker = try Terminanker(tagImMonat: 15)
        let neueVersion = try testVersion(
            serieID: serieID,
            wirksamAb: try tag(2026, 3, 15),
            intervall: try monatlich(vielfaches: 3),
            anker: neuerAnker
        )
        let serie = try testSerie(erzeugungAb: try tag(2026, 1, 1))
        let termine = WiederholungsFaelligkeitsberechnung.faelligeTermine(
            serie: serie,
            versionen: [alteVersion, neueVersion],
            pausen: [],
            bereitsVorhanden: [try tag(2026, 1, 1), try tag(2026, 2, 1), try tag(2026, 3, 1)],
            bis: try tag(2026, 9, 30)
        ).map(\.datum)
        #expect(termine == [try tag(2026, 3, 15), try tag(2026, 6, 15), try tag(2026, 9, 15)])
    }

    @Test("Ankerwechsel vom 1. auf den 15. mit Stichtag 20. März -> erste neue Fälligkeit 15. April")
    func testAnkerwechselMitStichtagNachAltemAnker() throws {
        let serieID = UUID()
        let alteVersion = try testVersion(
            serieID: serieID,
            wirksamAb: try tag(2026, 1, 1),
            wirksamBis: try tag(2026, 3, 19),
            intervall: try monatlich(),
            anker: try Terminanker(tagImMonat: 1)
        )
        let neueVersion = try testVersion(
            serieID: serieID,
            wirksamAb: try tag(2026, 3, 20),
            intervall: try monatlich(),
            anker: try Terminanker(tagImMonat: 15)
        )
        let serie = try testSerie(erzeugungAb: try tag(2026, 1, 1))
        let termine = WiederholungsFaelligkeitsberechnung.faelligeTermine(
            serie: serie,
            versionen: [alteVersion, neueVersion],
            pausen: [],
            bereitsVorhanden: [try tag(2026, 1, 1), try tag(2026, 2, 1), try tag(2026, 3, 1)],
            bis: try tag(2026, 5, 31)
        ).map(\.datum)
        #expect(termine == [try tag(2026, 4, 15), try tag(2026, 5, 15)])
    }

    @Test("Stichtag fällt auf ein bereits materialisiertes Vorkommnis -> keine zweite Anlage")
    func testStichtagBereitsMaterialisiert() throws {
        let serieID = UUID()
        let version = try testVersion(
            serieID: serieID,
            wirksamAb: try tag(2026, 1, 1),
            intervall: try monatlich(),
            anker: try Terminanker(tagImMonat: 1)
        )
        let serie = try testSerie(erzeugungAb: try tag(2026, 1, 1))
        let termine = WiederholungsFaelligkeitsberechnung.faelligeTermine(
            serie: serie,
            versionen: [version],
            pausen: [],
            bereitsVorhanden: [try tag(2026, 1, 1)],
            bis: try tag(2026, 2, 1)
        ).map(\.datum)
        #expect(termine == [try tag(2026, 2, 1)])
    }

    @Test("erzeugungAb bleibt Untergrenze, auch bei einem rückwirkenden Stichtag davor")
    func testErzeugungAbBleibtUntergrenze() throws {
        let serieID = UUID()
        let version = try testVersion(
            serieID: serieID,
            wirksamAb: try tag(2026, 1, 1),
            intervall: try monatlich(),
            anker: try Terminanker(tagImMonat: 1)
        )
        let serie = try testSerie(erzeugungAb: try tag(2026, 3, 1))
        let termine = WiederholungsFaelligkeitsberechnung.faelligeTermine(
            serie: serie,
            versionen: [version],
            pausen: [],
            bereitsVorhanden: [],
            bis: try tag(2026, 4, 1)
        ).map(\.datum)
        #expect(termine == [try tag(2026, 3, 1), try tag(2026, 4, 1)])
    }

    @Test(
        "Ein Termin innerhalb einer offenen Pause wird nie geliefert, auch nicht nach Fortsetzen auf ein späteres Datum"
    )
    func testTerminInOffenerPauseNieGeliefert() throws {
        let serieID = UUID()
        let version = try testVersion(
            serieID: serieID,
            wirksamAb: try tag(2026, 1, 1),
            intervall: try monatlich(),
            anker: try Terminanker(tagImMonat: 1)
        )
        let serie = try testSerie(erzeugungAb: try tag(2026, 1, 1))
        let offenePause = try testPause(serieID: serieID, von: try tag(2026, 2, 1), bis: nil)
        let mitOffenerPause = WiederholungsFaelligkeitsberechnung.faelligeTermine(
            serie: serie, versionen: [version], pausen: [offenePause], bereitsVorhanden: [], bis: try tag(2026, 5, 1)
        ).map(\.datum)
        #expect(mitOffenerPause == [try tag(2026, 1, 1)])

        let fortgesetztePause = offenePause.fortgesetzt(ab: try tag(2026, 4, 1))
        let nachFortsetzen = WiederholungsFaelligkeitsberechnung.faelligeTermine(
            serie: serie,
            versionen: [version],
            pausen: [fortgesetztePause],
            bereitsVorhanden: [try tag(2026, 1, 1)],
            bis: try tag(2026, 5, 1)
        ).map(\.datum)
        #expect(
            nachFortsetzen == [try tag(2026, 4, 1), try tag(2026, 5, 1)],
            "Die pausierten Termine 2/3 werden auch nach dem Fortsetzen nie rückwirkend erzeugt."
        )
    }

    @Test("Termin exakt auf beendetAm ausgeschlossen, Vortag eingeschlossen")
    func testBeendetAmGrenzfall() throws {
        let serieID = UUID()
        let version = try testVersion(
            serieID: serieID,
            wirksamAb: try tag(2026, 1, 1),
            intervall: try monatlich(),
            anker: try Terminanker(tagImMonat: 1)
        )
        let serie = try testSerie(erzeugungAb: try tag(2026, 1, 1), beendetAm: try tag(2026, 3, 1))
        let termine = WiederholungsFaelligkeitsberechnung.faelligeTermine(
            serie: serie, versionen: [version], pausen: [], bereitsVorhanden: [], bis: try tag(2026, 5, 1)
        ).map(\.datum)
        #expect(termine == [try tag(2026, 1, 1), try tag(2026, 2, 1)])
    }

    @Test("Zwei aufeinanderfolgende Zeitplanwechsel überlappen sich nie und lassen keine Lücke")
    func testZweiAufeinanderfolgendeZeitplanwechsel() throws {
        let serieID = UUID()
        let v1 = try testVersion(
            serieID: serieID,
            wirksamAb: try tag(2026, 1, 1),
            wirksamBis: try tag(2026, 1, 31),
            intervall: try Wiederholungsintervall(einheit: .tage, vielfaches: 1),
            anker: nil
        )
        let v2 = try testVersion(
            serieID: serieID,
            wirksamAb: try tag(2026, 2, 1),
            wirksamBis: try tag(2026, 2, 28),
            intervall: try monatlich(),
            anker: try Terminanker(tagImMonat: 1)
        )
        let v3 = try testVersion(
            serieID: serieID,
            wirksamAb: try tag(2026, 3, 1),
            intervall: try Wiederholungsintervall(einheit: .wochen, vielfaches: 1),
            anker: try Terminanker(wochentag: try tag(2026, 3, 1).wochentag())
        )
        #expect(v1.wirksamBis?.plus(tage: 1) == v2.wirksamAb)
        #expect(v2.wirksamBis?.plus(tage: 1) == v3.wirksamAb)

        let serie = try testSerie(erzeugungAb: try tag(2026, 1, 1))
        let termine = WiederholungsFaelligkeitsberechnung.faelligeTermine(
            serie: serie, versionen: [v1, v2, v3], pausen: [], bereitsVorhanden: [], bis: try tag(2026, 3, 15)
        ).map(\.datum)
        #expect(termine.contains(try tag(2026, 2, 1)))
        #expect(termine.contains(try tag(2026, 3, 1)))
        let obergrenze = try tag(2026, 3, 15)
        #expect(termine.allSatisfy { $0 <= obergrenze })
    }

    @Test("Leere Versionenliste liefert kein Ergebnis")
    func testLeereVersionenliste() throws {
        let serie = try testSerie(erzeugungAb: try tag(2026, 1, 1))
        let termine = WiederholungsFaelligkeitsberechnung.faelligeTermine(
            serie: serie, versionen: [], pausen: [], bereitsVorhanden: [], bis: try tag(2026, 12, 31)
        )
        #expect(termine.isEmpty)
    }
}
