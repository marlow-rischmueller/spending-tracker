import AusgabenDomain
import Foundation
import Testing

@Suite("Wiederholungspause")
struct WiederholungspauseTests {
    @Test("bis vor von wird abgelehnt")
    func testZeitraumUngueltig() throws {
        #expect(throws: WiederholungspauseFehler.zeitraumUngueltig) {
            _ = try testPause(serieID: UUID(), von: try tag(2026, 3, 1), bis: try tag(2026, 2, 1))
        }
    }

    @Test("fortgesetzt(ab:) setzt bis auf den Vortag des Fortsetzungsdatums")
    func testFortgesetzt() throws {
        let pause = try testPause(serieID: UUID(), von: try tag(2026, 1, 1), bis: nil)
        let fortgesetzt = pause.fortgesetzt(ab: try tag(2026, 4, 1))
        #expect(fortgesetzt.bis == (try tag(2026, 3, 31)))
        #expect(fortgesetzt.von == pause.von)
    }

    @Test("Mehrere Pausen im Zeitverlauf derselben Serie sind unabhängig darstellbar")
    func testMehrerePausenUnabhaengig() throws {
        let serieID = UUID()
        let erste = try testPause(serieID: serieID, von: try tag(2026, 1, 1), bis: try tag(2026, 1, 31))
        let zweite = try testPause(serieID: serieID, von: try tag(2026, 6, 1), bis: nil)
        #expect(erste.serieID == zweite.serieID)
        #expect(erste.von != zweite.von)
        #expect(erste.bis != zweite.bis)
    }

    @Test("Codable-Roundtrip, auch mit offenem bis")
    func testCodableRoundtrip() throws {
        let pause = try testPause(serieID: UUID(), von: try tag(2026, 1, 1), bis: nil)
        let kodiert = try JSONEncoder().encode(pause)
        let dekodiert = try JSONDecoder().decode(Wiederholungspause.self, from: kodiert)
        #expect(dekodiert == pause)
    }
}
