import AusgabenDomain
import Foundation
import Testing

@Suite("WiederholungsErzeugung")
struct WiederholungsErzeugungTests {
    private func vorlage(betragCent: Int64 = 999, kategorieID: UUID = UUID()) throws -> WiederholungsVorlage {
        WiederholungsVorlage(betrag: try Geldbetrag(cent: betragCent), kategorieID: kategorieID)
    }

    @Test("Ein Lauf erzeugt für mehrere fällige Serien alle fehlenden Termine; unbeteiligte Serien tragen nichts bei")
    func testMehrereSerienGleichzeitig() async throws {
        let fake = WiederholungsSpeicherFake()
        let heute = try tag(2026, 3, 15)
        let anlage: any WiederholungsRegelAnlage = fake

        let (serieA, _) = try await anlage.anlegen(
            name: "A",
            startdatum: try tag(2026, 1, 1),
            intervall: try monatlich(),
            anker: nil,
            vorlage: try vorlage(betragCent: 100),
            nacherzeugungsWahl: .vergangeneTermineNacherzeugen,
            heute: heute
        )
        let (serieB, _) = try await anlage.anlegen(
            name: "B (pausiert)",
            startdatum: try tag(2026, 1, 1),
            intervall: try monatlich(),
            anker: nil,
            vorlage: try vorlage(betragCent: 200),
            nacherzeugungsWahl: .vergangeneTermineNacherzeugen,
            heute: heute
        )
        let pauseRepository: any WiederholungspauseRepository = fake
        _ = try await pauseRepository.speichern(
            try Wiederholungspause(
                metadaten: .neuAngelegt(heute: heute),
                serieID: serieB.metadaten.id,
                von: try tag(2026, 1, 1),
                bis: nil
            ),
            heute: heute
        )
        let (serieC, _) = try await anlage.anlegen(
            name: "C (Zukunft, noch nichts fällig)",
            startdatum: try tag(2027, 1, 1),
            intervall: try monatlich(),
            anker: nil,
            vorlage: try vorlage(betragCent: 300),
            nacherzeugungsWahl: nil,
            heute: heute
        )

        let erzeugung: any WiederholungsErzeugung = fake
        let ergebnis = try await erzeugung.vollstaendigenLaufDurchfuehren(heute: heute)

        #expect(ergebnis.neueAusgabenJeSerie[serieA.metadaten.id]?.count == 3)
        #expect(
            ergebnis.neueAusgabenJeSerie[serieB.metadaten.id] == nil, "Pausierte Serie trägt nichts zum Ergebnis bei.")
        #expect(
            ergebnis.neueAusgabenJeSerie[serieC.metadaten.id] == nil, "Serie ohne fällige Termine trägt nichts bei.")

        // Invariante 11: jede erzeugte Ausgabe trägt herkunft == .wiederkehrend und ein Datum <= heute.
        let alleNeuenAusgaben = ergebnis.neueAusgabenJeSerie.values.flatMap { $0 }
        #expect(!alleNeuenAusgaben.isEmpty)
        #expect(alleNeuenAusgaben.allSatisfy { $0.herkunft == .wiederkehrend })
        #expect(alleNeuenAusgaben.allSatisfy { $0.datum <= heute })
    }

    @Test("Ein doppelter/überlappender Lauf erzeugt keine weiteren Datensätze")
    func testDoppelterLaufIstIdempotent() async throws {
        let fake = WiederholungsSpeicherFake()
        let heute = try tag(2026, 3, 15)
        let anlage: any WiederholungsRegelAnlage = fake
        _ = try await anlage.anlegen(
            name: nil,
            startdatum: try tag(2026, 1, 1),
            intervall: try monatlich(),
            anker: nil,
            vorlage: try vorlage(),
            nacherzeugungsWahl: .vergangeneTermineNacherzeugen,
            heute: heute
        )
        let erzeugung: any WiederholungsErzeugung = fake
        let erster = try await erzeugung.vollstaendigenLaufDurchfuehren(heute: heute)
        let zweiter = try await erzeugung.vollstaendigenLaufDurchfuehren(heute: heute)
        let erzeugteAnzahl = erster.neueAusgabenJeSerie.values.reduce(0) { $0 + $1.count }
        #expect(erzeugteAnzahl == 3)
        #expect(zweiter.neueAusgabenJeSerie.isEmpty)
        let alleVorkommnisse = await fake.alleVorkommnisse()
        #expect(alleVorkommnisse.count == 3)
    }

    @Test("Nacherzeugung nach vorheriger Ablehnung: .nurAbHeute erzeugt nie die zuvor abgelehnten Termine")
    func testNurAbHeuteErzeugtNieVergangeneTermine() async throws {
        let fake = WiederholungsSpeicherFake()
        let anlageHeute = try tag(2026, 3, 1)
        let anlage: any WiederholungsRegelAnlage = fake
        let (serie, _) = try await anlage.anlegen(
            name: nil,
            startdatum: try tag(2026, 1, 1),
            intervall: try monatlich(),
            anker: nil,
            vorlage: try vorlage(),
            nacherzeugungsWahl: .nurAbHeute,
            heute: anlageHeute
        )
        #expect(serie.erzeugungAb == anlageHeute)

        let erzeugung: any WiederholungsErzeugung = fake
        let spaeteresHeute = try tag(2026, 5, 1)
        let ergebnis = try await erzeugung.vollstaendigenLaufDurchfuehren(heute: spaeteresHeute)
        let datenDieserSerie = ergebnis.neueAusgabenJeSerie[serie.metadaten.id]?.map(\.datum).sorted() ?? []
        #expect(datenDieserSerie == [try tag(2026, 3, 1), try tag(2026, 4, 1), try tag(2026, 5, 1)])
        #expect(!datenDieserSerie.contains(try tag(2026, 1, 1)))
        #expect(!datenDieserSerie.contains(try tag(2026, 2, 1)))
    }

    @Test("Eine bearbeitete Einzelausnahme gefolgt von einer Regeländerung zum selben Stichtag bleiben getrennt")
    func testAusnahmeUndRegelaenderungBleibenGetrennt() async throws {
        let fake = WiederholungsSpeicherFake()
        let heute = try tag(2026, 3, 1)
        let anlage: any WiederholungsRegelAnlage = fake
        let (serie, _) = try await anlage.anlegen(
            name: nil,
            startdatum: try tag(2026, 1, 1),
            intervall: try monatlich(),
            anker: nil,
            vorlage: try vorlage(),
            nacherzeugungsWahl: .vergangeneTermineNacherzeugen,
            heute: heute
        )
        let erzeugung: any WiederholungsErzeugung = fake
        _ = try await erzeugung.vollstaendigenLaufDurchfuehren(heute: heute)

        let vorkommnisRepository: any WiederholungsVorkommnisRepository = fake
        let vorkommnisse = try await vorkommnisRepository.vorkommnisse(serieID: serie.metadaten.id)
        let maerzVorkommnis = try #require(vorkommnisse.first { $0.faelligkeitsdatum == (try tag(2026, 3, 1)) })
        let ausgabeID = try #require(maerzVorkommnis.ausgabeID)

        let ausnahmeBearbeitung: any WiederholungsAusnahmeBearbeitung = fake
        let bestehendeAusgabe = try #require(await fake.alleAusgaben().first { $0.metadaten.id == ausgabeID })
        let bearbeiteteAusgabe = try Ausgabe(
            metadaten: bestehendeAusgabe.metadaten,
            betrag: try Geldbetrag(cent: 12345),
            datum: bestehendeAusgabe.datum,
            heute: heute,
            kategorieID: bestehendeAusgabe.kategorieID,
            herkunft: .wiederkehrend
        )
        let (_, aktualisiertesVorkommnis) = try await ausnahmeBearbeitung.bearbeiten(
            ausgabe: bearbeiteteAusgabe,
            vorkommnisID: maerzVorkommnis.metadaten.id,
            heute: heute
        )
        #expect(aktualisiertesVorkommnis.istAusnahme)

        let aenderung: any WiederholungsRegelAenderung = fake
        _ = try await aenderung.aendern(
            serieID: serie.metadaten.id,
            stichtag: try tag(2026, 4, 1),
            neueVorlage: try vorlage(betragCent: 500),
            neuerZeitplan: nil,
            heute: heute
        )

        let vorkommnisseNachAenderung = try await vorkommnisRepository.vorkommnisse(serieID: serie.metadaten.id)
        let weiterhinAusnahme = try #require(
            vorkommnisseNachAenderung.first { $0.metadaten.id == maerzVorkommnis.metadaten.id }
        )
        #expect(
            weiterhinAusnahme.istAusnahme,
            "Die Ausnahme-Markierung besteht unabhängig von der späteren Regeländerung fort.")
    }
}
