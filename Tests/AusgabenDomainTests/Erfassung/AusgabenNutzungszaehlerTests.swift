import AusgabenDomain
import Foundation
import Testing

@Suite("AusgabenNutzungszaehler")
struct AusgabenNutzungszaehlerTests {
    private func kategorieID() -> UUID { UUID() }

    private func ausgabe(kategorieID: UUID, heute: Kalendertag) throws -> Ausgabe {
        try Ausgabe(
            metadaten: .neuAngelegt(heute: heute),
            betrag: Geldbetrag(cent: 100),
            datum: heute,
            heute: heute,
            kategorieID: kategorieID
        )
    }

    @Test("Zählt Treffer je Kategorie-ID korrekt")
    func testZaehltJeKategorie() throws {
        let heute = try Kalendertag(jahr: 2026, monat: 8, tag: 14)
        let a = kategorieID()
        let b = kategorieID()

        let ausgaben = [
            try ausgabe(kategorieID: a, heute: heute),
            try ausgabe(kategorieID: a, heute: heute),
            try ausgabe(kategorieID: b, heute: heute),
        ]

        let zaehlung = AusgabenNutzungszaehler.zaehleKategorieNutzung(ausgaben)
        #expect(zaehlung[a] == 2)
        #expect(zaehlung[b] == 1)
    }

    @Test("Eine leere Ausgabenliste liefert eine leere Zählung")
    func testLeereListe() {
        let zaehlung = AusgabenNutzungszaehler.zaehleKategorieNutzung([])
        #expect(zaehlung.isEmpty)
    }

    @Test("Eine nicht referenzierte Kategorie-ID taucht nicht im Ergebnis auf")
    func testNichtReferenzierteKategorieFehltImErgebnis() throws {
        let heute = try Kalendertag(jahr: 2026, monat: 8, tag: 14)
        let referenziert = kategorieID()
        let nichtReferenziert = kategorieID()

        let zaehlung = AusgabenNutzungszaehler.zaehleKategorieNutzung([
            try ausgabe(kategorieID: referenziert, heute: heute)
        ])
        #expect(zaehlung[nichtReferenziert] == nil)
    }
}
