import Testing

@testable import Ausgaben

/// `Vergleichswert` ist UI-adjacente Formatierungslogik (kein `AusgabenDomain`-Aggregat), gehört
/// deshalb analog `Ladekoordinator` in `AusgabenTests`. Deckt insbesondere P9-Akzeptanzmatrix
/// Invariante 11: keine Division durch null bzw. kein irreführender 100-%/∞-Wert bei einer
/// Vorperiode ohne Ausgaben.
@MainActor
@Suite("Vergleichswert")
struct VergleichswertTests {
    @Test("Eine Vorperiode ohne Ausgaben (Summe 0) liefert keinen Prozentwert")
    func testVorperiodeOhneAusgabenLiefertKeineVergleichsdaten() {
        let ergebnis = Vergleichswert.berechnen(aktuellCent: 10_000, vorperiodeCent: 0)
        #expect(ergebnis == .keineVergleichsdaten)
    }

    @Test("Eine Verdopplung gegenüber der Vorperiode ergibt +100 %")
    func testVerdopplungErgibtHundertProzentSteigerung() {
        let ergebnis = Vergleichswert.berechnen(aktuellCent: 10_000, vorperiodeCent: 5_000)
        #expect(ergebnis == .veraenderung(anteil: 1.0))
    }

    @Test("Eine Halbierung gegenüber der Vorperiode ergibt -50 %")
    func testHalbierungErgibtFuenfzigProzentRueckgang() {
        let ergebnis = Vergleichswert.berechnen(aktuellCent: 2_500, vorperiodeCent: 5_000)
        #expect(ergebnis == .veraenderung(anteil: -0.5))
    }

    @Test("Ein unveränderter Betrag ergibt 0 %, kein „keine Vergleichsdaten“")
    func testUnveraenderterBetragErgibtNullProzent() {
        let ergebnis = Vergleichswert.berechnen(aktuellCent: 5_000, vorperiodeCent: 5_000)
        #expect(ergebnis == .veraenderung(anteil: 0.0))
    }

    @Test("Eine leere aktuelle Periode gegenüber einer nichtleeren Vorperiode ergibt -100 %")
    func testLeereAktuellePeriodeErgibtHundertProzentRueckgang() {
        let ergebnis = Vergleichswert.berechnen(aktuellCent: 0, vorperiodeCent: 5_000)
        #expect(ergebnis == .veraenderung(anteil: -1.0))
    }

    @Test("Die formatierte Anzeige einer Steigerung enthält Vorzeichen, Wert und Prozentzeichen")
    func testFormatierteAnzeigeEinerSteigerung() {
        let ergebnis = Vergleichswert.veraenderung(anteil: 1.0)
        let text = ergebnis.formatiertFuerAnzeige
        #expect(text.contains("100"))
        #expect(text.contains("%"))
        #expect(text.contains("+"))
    }

    @Test("Die formatierte Anzeige ohne Vergleichsdaten zeigt den deutschen Hinweistext")
    func testFormatierteAnzeigeOhneVergleichsdaten() {
        #expect(Vergleichswert.keineVergleichsdaten.formatiertFuerAnzeige == "Keine Vergleichsdaten")
    }
}
