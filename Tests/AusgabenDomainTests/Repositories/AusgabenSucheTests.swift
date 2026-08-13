import AusgabenDomain
import Testing

/// Tests für `AusgabenSuche.validiertesLimit(_:)`: reine Umsetzung des `limit`-Vertrags aus
/// `AusgabeRepository.suchen(...)`.
@Suite("AusgabenSuche")
struct AusgabenSucheTests {

    @Test("nil ist ein gültiges (unbegrenztes) limit")
    func testNilIstGueltig() throws {
        let ergebnis = try AusgabenSuche.validiertesLimit(nil)
        #expect(ergebnis == nil)
    }

    @Test("0 ist ein gültiges limit")
    func testNullIstGueltig() throws {
        let ergebnis = try AusgabenSuche.validiertesLimit(0)
        #expect(ergebnis == 0)
    }

    @Test("Ein positives limit bleibt unverändert")
    func testPositivesLimitBleibtUnveraendert() throws {
        let ergebnis = try AusgabenSuche.validiertesLimit(5)
        #expect(ergebnis == 5)
    }

    @Test("Ein negatives limit wirft ungueltigesLimit mit dem übergebenen Wert")
    func testNegativesLimitWirftFehler() {
        #expect(throws: AusgabenSuchfehler.ungueltigesLimit(-1)) {
            _ = try AusgabenSuche.validiertesLimit(-1)
        }
    }

    @Test("Ein stark negatives limit wirft ebenfalls ungueltigesLimit")
    func testStarkNegativesLimitWirftFehler() {
        #expect(throws: AusgabenSuchfehler.ungueltigesLimit(-100)) {
            _ = try AusgabenSuche.validiertesLimit(-100)
        }
    }
}
