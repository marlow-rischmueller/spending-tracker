import AusgabenDomain
import Foundation
import Testing

@Suite("WiederholungsVorkommnis")
struct WiederholungsVorkommnisTests {
    @Test("status .erzeugt ohne ausgabeID wird abgelehnt")
    func testErzeugtOhneAusgabeIDAbgelehnt() throws {
        #expect(throws: WiederholungsVorkommnisFehler.ausgabeBezugInkonsistent) {
            _ = try WiederholungsVorkommnis(
                metadaten: try testMetadaten(),
                serieID: UUID(),
                faelligkeitsdatum: try tag(2026, 1, 1),
                status: .erzeugt,
                erzeugendeVersionID: UUID(),
                ausgabeID: nil
            )
        }
    }

    @Test("status .uebersprungen mit ausgabeID wird abgelehnt")
    func testUebersprungenMitAusgabeIDAbgelehnt() throws {
        #expect(throws: WiederholungsVorkommnisFehler.ausgabeBezugInkonsistent) {
            _ = try WiederholungsVorkommnis(
                metadaten: try testMetadaten(),
                serieID: UUID(),
                faelligkeitsdatum: try tag(2026, 1, 1),
                status: .uebersprungen,
                erzeugendeVersionID: UUID(),
                ausgabeID: UUID()
            )
        }
    }

    @Test("istAusnahme ist standardmäßig false")
    func testIstAusnahmeVorgabewert() throws {
        let vorkommnis = try WiederholungsVorkommnis(
            metadaten: try testMetadaten(),
            serieID: UUID(),
            faelligkeitsdatum: try tag(2026, 1, 1),
            status: .uebersprungen,
            erzeugendeVersionID: UUID(),
            ausgabeID: nil
        )
        #expect(!vorkommnis.istAusnahme)
    }

    @Test("alsAusnahmeMarkiert setzt ausschließlich istAusnahme")
    func testAlsAusnahmeMarkiert() throws {
        let vorkommnis = try WiederholungsVorkommnis(
            metadaten: try testMetadaten(),
            serieID: UUID(),
            faelligkeitsdatum: try tag(2026, 1, 1),
            status: .erzeugt,
            erzeugendeVersionID: UUID(),
            ausgabeID: UUID()
        )
        let markiert = vorkommnis.alsAusnahmeMarkiert()
        #expect(markiert.istAusnahme)
        #expect(markiert.status == vorkommnis.status)
        #expect(markiert.ausgabeID == vorkommnis.ausgabeID)
    }

    @Test("Codable-Roundtrip")
    func testCodableRoundtrip() throws {
        let vorkommnis = try WiederholungsVorkommnis(
            metadaten: try testMetadaten(),
            serieID: UUID(),
            faelligkeitsdatum: try tag(2026, 1, 1),
            status: .erzeugt,
            erzeugendeVersionID: UUID(),
            ausgabeID: UUID(),
            istAusnahme: true
        )
        let kodiert = try JSONEncoder().encode(vorkommnis)
        let dekodiert = try JSONDecoder().decode(WiederholungsVorkommnis.self, from: kodiert)
        #expect(dekodiert == vorkommnis)
    }

    @Test("Ein Datensatz ohne istAusnahme-Feld (Bestandsdaten) wird als false gelesen statt abgelehnt")
    func testFehlendesIstAusnahmeFeldWirdAlsFalseGelesen() throws {
        struct Rohdaten: Encodable {
            let metadaten: EntitaetsMetadaten
            let serieID: UUID
            let faelligkeitsdatum: Kalendertag
            let status: WiederholungsVorkommnisStatus
            let erzeugendeVersionID: UUID
            let ausgabeID: UUID?
        }
        let rohdaten = Rohdaten(
            metadaten: try testMetadaten(),
            serieID: UUID(),
            faelligkeitsdatum: try tag(2026, 1, 1),
            status: .uebersprungen,
            erzeugendeVersionID: UUID(),
            ausgabeID: nil
        )
        let kodiert = try JSONEncoder().encode(rohdaten)
        let dekodiert = try JSONDecoder().decode(WiederholungsVorkommnis.self, from: kodiert)
        #expect(!dekodiert.istAusnahme)
    }
}
