import AusgabenDomain
import Foundation
import Testing

@Suite("WiederholungsRegelAenderung")
struct WiederholungsRegelAenderungTests {
    private func vorlage(betragCent: Int64 = 999) throws -> WiederholungsVorlage {
        WiederholungsVorlage(betrag: try Geldbetrag(cent: betragCent), kategorieID: UUID())
    }

    private func offeneVersion(serieID: UUID, wirksamAb: Kalendertag) throws -> WiederholungsRegelVersion {
        try testVersion(
            serieID: serieID,
            wirksamAb: wirksamAb,
            intervall: try monatlich(),
            anker: try Terminanker(tagImMonat: 1)
        )
    }

    @Test("Inhaltsänderung übernimmt intervall/anker exakt von der Vorgängerversion")
    func testInhaltsaenderungUebernimmtZeitplan() throws {
        let version = try offeneVersion(serieID: UUID(), wirksamAb: try tag(2026, 1, 1))
        let geplant = try WiederholungsRegelAenderungPlanung.geplant(
            offeneVersion: version,
            stichtag: try tag(2026, 4, 1),
            neuerZeitplan: nil
        )
        #expect(geplant.neueIntervall == version.intervall)
        #expect(geplant.neuerAnker == version.anker)
    }

    @Test("Zeitplanänderung ignoriert die Vorgänger-Kadenz vollständig, auch bei nil-Anker")
    func testZeitplanaenderungIgnoriertVorgaengerkadenz() throws {
        let version = try offeneVersion(serieID: UUID(), wirksamAb: try tag(2026, 1, 1))
        let neuesIntervall = try Wiederholungsintervall(einheit: .tage, vielfaches: 3)
        let geplant = try WiederholungsRegelAenderungPlanung.geplant(
            offeneVersion: version,
            stichtag: try tag(2026, 4, 1),
            neuerZeitplan: (intervall: neuesIntervall, anker: nil)
        )
        #expect(geplant.neueIntervall == neuesIntervall)
        #expect(
            geplant.neuerAnker == nil,
            "Ein legitimer nil-Anker (.tage) darf nicht auf den Vorgänger-Anker zurückfallen.")
    }

    @Test("stichtag <= aktuelle wirksamAb wird abgelehnt")
    func testStichtagNichtNachVersionsbeginn() throws {
        let version = try offeneVersion(serieID: UUID(), wirksamAb: try tag(2026, 3, 1))
        #expect(throws: WiederholungsRegelAenderungFehler.stichtagNichtNachVersionsbeginn) {
            _ = try WiederholungsRegelAenderungPlanung.geplant(
                offeneVersion: version,
                stichtag: try tag(2026, 3, 1),
                neuerZeitplan: nil
            )
        }
    }

    @Test("Vorgängerversion erhält exakt stichtag.plus(tage: -1) als wirksamBis")
    func testGeschlosseneVersionErhaeltVortagAlsEnde() throws {
        let version = try offeneVersion(serieID: UUID(), wirksamAb: try tag(2026, 1, 1))
        let geplant = try WiederholungsRegelAenderungPlanung.geplant(
            offeneVersion: version,
            stichtag: try tag(2026, 4, 15),
            neuerZeitplan: nil
        )
        #expect(geplant.geschlosseneWirksamBis == (try tag(2026, 4, 14)))
    }

    @Test("Gegen den Fake: erfolgreiche Änderung schließt die alte und legt eine neue offene Version an")
    func testAenderungUeberFake() async throws {
        let fake = WiederholungsSpeicherFake()
        let heute = try tag(2026, 1, 1)
        let anlage: any WiederholungsRegelAnlage = fake
        let (serie, _) = try await anlage.anlegen(
            name: nil,
            startdatum: heute,
            intervall: try monatlich(),
            anker: nil,
            vorlage: try vorlage(),
            nacherzeugungsWahl: nil,
            heute: heute
        )
        let aenderung: any WiederholungsRegelAenderung = fake
        let (geschlossen, neu) = try await aenderung.aendern(
            serieID: serie.metadaten.id,
            stichtag: try tag(2026, 4, 1),
            neueVorlage: try vorlage(betragCent: 2000),
            neuerZeitplan: nil,
            heute: heute
        )
        #expect(geschlossen.wirksamBis == (try tag(2026, 3, 31)))
        #expect(neu.wirksamAb == (try tag(2026, 4, 1)))
        #expect(neu.wirksamBis == nil)
        #expect(neu.vorlage.betrag.cent == 2000)

        let versionRepository: any WiederholungsRegelVersionRepository = fake
        let alleVersionen = try await versionRepository.versionen(serieID: serie.metadaten.id)
        #expect(alleVersionen.count == 2)
    }

    @Test("Gegen den Fake: Änderung an einer unbekannten Serie wird abgelehnt")
    func testAenderungAnUnbekannterSerieWirdAbgelehnt() async throws {
        let fake = WiederholungsSpeicherFake()
        let aenderung: any WiederholungsRegelAenderung = fake
        await #expect(throws: WiederholungsRegelAenderungFehler.serieOderOffeneVersionNichtGefunden) {
            _ = try await aenderung.aendern(
                serieID: UUID(),
                stichtag: try tag(2026, 4, 1),
                neueVorlage: try vorlage(),
                neuerZeitplan: nil,
                heute: try tag(2026, 1, 1)
            )
        }
    }
}
