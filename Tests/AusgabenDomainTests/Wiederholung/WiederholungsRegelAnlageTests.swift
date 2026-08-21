import AusgabenDomain
import Foundation
import Testing

@Suite("WiederholungsRegelAnlage")
struct WiederholungsRegelAnlageTests {
    private func vorlage() throws -> WiederholungsVorlage {
        WiederholungsVorlage(betrag: try Geldbetrag(cent: 999), kategorieID: UUID())
    }

    @Test("startdatum == heute benötigt keine Wahl")
    func testStartdatumGleichHeute() throws {
        let heute = try tag(2026, 3, 1)
        let geplant = try WiederholungsRegelAnlagePlanung.geplant(
            startdatum: heute,
            intervall: try monatlich(),
            anker: nil,
            nacherzeugungsWahl: nil,
            heute: heute
        )
        #expect(geplant.erzeugungAb == heute)
    }

    @Test("startdatum < heute ohne Wahl wirft nacherzeugungswahlErforderlich, kein Schreibvorgang")
    func testVergangenesStartdatumOhneWahlWirft() throws {
        let heute = try tag(2026, 3, 1)
        #expect(throws: WiederholungsRegelAnlageFehler.nacherzeugungswahlErforderlich) {
            _ = try WiederholungsRegelAnlagePlanung.geplant(
                startdatum: try tag(2026, 1, 1),
                intervall: try monatlich(),
                anker: nil,
                nacherzeugungsWahl: nil,
                heute: heute
            )
        }
    }

    @Test(".nurAbHeute setzt erzeugungAb = heute")
    func testNurAbHeute() throws {
        let heute = try tag(2026, 3, 1)
        let geplant = try WiederholungsRegelAnlagePlanung.geplant(
            startdatum: try tag(2026, 1, 1),
            intervall: try monatlich(),
            anker: nil,
            nacherzeugungsWahl: .nurAbHeute,
            heute: heute
        )
        #expect(geplant.erzeugungAb == heute)
    }

    @Test(".vergangeneTermineNacherzeugen setzt erzeugungAb = startdatum")
    func testVergangeneTermineNacherzeugen() throws {
        let startdatum = try tag(2026, 1, 1)
        let geplant = try WiederholungsRegelAnlagePlanung.geplant(
            startdatum: startdatum,
            intervall: try monatlich(),
            anker: nil,
            nacherzeugungsWahl: .vergangeneTermineNacherzeugen,
            heute: try tag(2026, 3, 1)
        )
        #expect(geplant.erzeugungAb == startdatum)
    }

    @Test("startdatum > heute benötigt keine Wahl und erzeugungAb = startdatum")
    func testZukuenftigesStartdatum() throws {
        let startdatum = try tag(2026, 12, 1)
        let geplant = try WiederholungsRegelAnlagePlanung.geplant(
            startdatum: startdatum,
            intervall: try monatlich(),
            anker: nil,
            nacherzeugungsWahl: nil,
            heute: try tag(2026, 3, 1)
        )
        #expect(geplant.erzeugungAb == startdatum)
    }

    @Test("Anker wird korrekt aus startdatum abgeleitet für jede der vier Einheiten")
    func testAnkerAbleitungJeEinheit() throws {
        let startdatum = try tag(2026, 3, 15)
        for einheit in [Wiederholungseinheit.tage, .wochen, .monate, .jahre] {
            let geplant = try WiederholungsRegelAnlagePlanung.geplant(
                startdatum: startdatum,
                intervall: try Wiederholungsintervall(einheit: einheit, vielfaches: 1),
                anker: nil,
                nacherzeugungsWahl: nil,
                heute: startdatum
            )
            #expect(geplant.anker == Terminanker.abgeleitet(aus: startdatum, einheit: einheit))
        }
    }

    @Test("Ein explizit übergebener Anker wird nicht überschrieben")
    func testExpliziterAnkerBleibtErhalten() throws {
        let startdatum = try tag(2026, 3, 15)
        let expliziterAnker = try Terminanker(tagImMonat: 20)
        let geplant = try WiederholungsRegelAnlagePlanung.geplant(
            startdatum: startdatum,
            intervall: try monatlich(),
            anker: expliziterAnker,
            nacherzeugungsWahl: nil,
            heute: startdatum
        )
        #expect(geplant.anker == expliziterAnker)
    }

    @Test("Gegen den Fake: erfolgreiche Anlage legt Serie und erste Version gemeinsam an")
    func testAnlageUeberFake() async throws {
        let fake = WiederholungsSpeicherFake()
        let heute = try tag(2026, 3, 1)
        let anlage: any WiederholungsRegelAnlage = fake
        let (serie, version) = try await anlage.anlegen(
            name: "Miete",
            startdatum: heute,
            intervall: try monatlich(),
            anker: nil,
            vorlage: try vorlage(),
            nacherzeugungsWahl: nil,
            heute: heute
        )
        #expect(version.serieID == serie.metadaten.id)
        let serieRepository: any WiederholungsSerieRepository = fake
        #expect(try await serieRepository.finden(id: serie.metadaten.id) == serie)
    }

    @Test("Gegen den Fake: fehlende Wahl bei vergangenem Startdatum hinterlässt keinen Schreibvorgang")
    func testFehlgeschlageneAnlageHinterlaesstNichts() async throws {
        let fake = WiederholungsSpeicherFake()
        let heute = try tag(2026, 3, 1)
        let anlage: any WiederholungsRegelAnlage = fake
        await #expect(throws: WiederholungsRegelAnlageFehler.nacherzeugungswahlErforderlich) {
            _ = try await anlage.anlegen(
                name: nil,
                startdatum: try tag(2026, 1, 1),
                intervall: try monatlich(),
                anker: nil,
                vorlage: try vorlage(),
                nacherzeugungsWahl: nil,
                heute: heute
            )
        }
        let serieRepository: any WiederholungsSerieRepository = fake
        #expect(try await serieRepository.alle().isEmpty)
    }
}
