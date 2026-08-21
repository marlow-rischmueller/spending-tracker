import AusgabenDomain
import Foundation
import Testing

@Suite("WiederholungsRegelVersion")
struct WiederholungsRegelVersionTests {
    @Test("wirksamBis vor wirksamAb wird abgelehnt")
    func testZeitraumUngueltig() throws {
        #expect(throws: WiederholungsRegelVersionFehler.zeitraumUngueltig) {
            _ = try testVersion(
                serieID: UUID(),
                wirksamAb: try tag(2026, 3, 1),
                wirksamBis: try tag(2026, 2, 28),
                intervall: try monatlich(),
                anker: try Terminanker(tagImMonat: 1)
            )
        }
    }

    @Test("Ein Anker bei .tage wird abgelehnt")
    func testAnkerBeiTageAbgelehnt() throws {
        #expect(throws: WiederholungsRegelVersionFehler.ankerPasstNichtZurEinheit) {
            _ = try testVersion(
                serieID: UUID(),
                wirksamAb: try tag(2026, 3, 1),
                intervall: try Wiederholungsintervall(einheit: .tage, vielfaches: 1),
                anker: try Terminanker(tagImMonat: 1)
            )
        }
    }

    @Test("Ein fehlender Anker bei .monate wird abgelehnt")
    func testFehlenderAnkerBeiMonateAbgelehnt() throws {
        #expect(throws: WiederholungsRegelVersionFehler.ankerPasstNichtZurEinheit) {
            _ = try testVersion(
                serieID: UUID(),
                wirksamAb: try tag(2026, 3, 1),
                intervall: try monatlich(),
                anker: nil
            )
        }
    }

    @Test("Ein Wochentag-Anker bei .jahre wird abgelehnt")
    func testFalscherAnkerTypAbgelehnt() throws {
        #expect(throws: WiederholungsRegelVersionFehler.ankerPasstNichtZurEinheit) {
            _ = try testVersion(
                serieID: UUID(),
                wirksamAb: try tag(2026, 3, 1),
                intervall: try Wiederholungsintervall(einheit: .jahre, vielfaches: 1),
                anker: try Terminanker(wochentag: 1)
            )
        }
    }

    @Test("mitMetadaten tauscht ausschließlich die Metadaten aus")
    func testMitMetadaten() throws {
        let version = try testVersion(
            serieID: UUID(),
            wirksamAb: try tag(2026, 1, 1),
            intervall: try monatlich(),
            anker: try Terminanker(tagImMonat: 1)
        )
        let neueMetadaten = try testMetadaten(revision: 3)
        let aktualisiert = version.mitMetadaten(neueMetadaten)
        #expect(aktualisiert.metadaten == neueMetadaten)
        #expect(aktualisiert.vorlage == version.vorlage)
    }

    @Test("Codable-Roundtrip, auch mit gesetztem wirksamBis und Anker")
    func testCodableRoundtrip() throws {
        let version = try testVersion(
            serieID: UUID(),
            wirksamAb: try tag(2026, 1, 1),
            wirksamBis: try tag(2026, 6, 30),
            intervall: try Wiederholungsintervall(einheit: .jahre, vielfaches: 1),
            anker: try Terminanker(monat: 3, tag: 15)
        )
        let kodiert = try JSONEncoder().encode(version)
        let dekodiert = try JSONDecoder().decode(WiederholungsRegelVersion.self, from: kodiert)
        #expect(dekodiert == version)
    }

    @Test("Codable lehnt einen manipulierten Datensatz mit wirksamBis vor wirksamAb ab")
    func testCodableLehntUngueltigenDatensatzAb() throws {
        struct Rohdaten: Encodable {
            let metadaten: EntitaetsMetadaten
            let serieID: UUID
            let wirksamAb: Kalendertag
            let wirksamBis: Kalendertag?
            let intervall: Wiederholungsintervall
            let anker: Terminanker?
            let vorlage: WiederholungsVorlage
        }
        let rohdaten = Rohdaten(
            metadaten: try testMetadaten(),
            serieID: UUID(),
            wirksamAb: try tag(2026, 3, 1),
            wirksamBis: try tag(2026, 2, 1),
            intervall: try monatlich(),
            anker: try Terminanker(tagImMonat: 1),
            vorlage: WiederholungsVorlage(betrag: try Geldbetrag(cent: 500), kategorieID: UUID())
        )
        let kodiert = try JSONEncoder().encode(rohdaten)
        #expect(throws: (any Error).self) {
            _ = try JSONDecoder().decode(WiederholungsRegelVersion.self, from: kodiert)
        }
    }
}
