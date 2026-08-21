import AusgabenDomain
import Foundation
import Testing

@Suite("Terminanker – Ableitung aus einem Datum")
struct TerminankerAbleitungTests {
    @Test("Kein Anker für .tage")
    func testTage() throws {
        #expect(Terminanker.abgeleitet(aus: try tag(2026, 3, 15), einheit: .tage) == nil)
    }

    @Test("Wochentag-Anker für .wochen")
    func testWochen() throws {
        let datum = try tag(2026, 3, 16)
        #expect(Terminanker.abgeleitet(aus: datum, einheit: .wochen) == .wochentag(datum.wochentag()))
    }

    @Test("Tag-im-Monat-Anker für .monate")
    func testMonate() throws {
        let datum = try tag(2026, 3, 31)
        #expect(Terminanker.abgeleitet(aus: datum, einheit: .monate) == .tagImMonat(31))
    }

    @Test("Monat-und-Tag-Anker für .jahre")
    func testJahre() throws {
        let datum = try tag(2026, 2, 29 - 1)  // 28.02.2026 (kein Schaltjahr)
        #expect(Terminanker.abgeleitet(aus: datum, einheit: .jahre) == .monatUndTag(monat: 2, tag: 28))
    }
}
