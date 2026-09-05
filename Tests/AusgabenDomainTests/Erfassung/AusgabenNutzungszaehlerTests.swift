import AusgabenDomain
import Foundation
import Testing

@Suite("AusgabenNutzungszaehler")
struct AusgabenNutzungszaehlerTests {
    private func kategorieID() -> UUID { UUID() }

    private func ausgabe(kategorieID: UUID, heute: Kalendertag, haendlerID: UUID? = nil) throws -> Ausgabe {
        try Ausgabe(
            metadaten: .neuAngelegt(heute: heute),
            betrag: Geldbetrag(cent: 100),
            datum: heute,
            heute: heute,
            kategorieID: kategorieID,
            haendlerID: haendlerID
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

    // MARK: - zaehleHaendlerNutzung (T-07)

    @Test("Zählt Treffer je Händler-ID korrekt")
    func testZaehltJeHaendler() throws {
        let heute = try Kalendertag(jahr: 2026, monat: 8, tag: 14)
        let a = kategorieID()
        let haendlerA = UUID()
        let haendlerB = UUID()

        let ausgaben = [
            try ausgabe(kategorieID: a, heute: heute, haendlerID: haendlerA),
            try ausgabe(kategorieID: a, heute: heute, haendlerID: haendlerA),
            try ausgabe(kategorieID: a, heute: heute, haendlerID: haendlerB),
        ]

        let zaehlung = AusgabenNutzungszaehler.zaehleHaendlerNutzung(ausgaben)
        #expect(zaehlung[haendlerA] == 2)
        #expect(zaehlung[haendlerB] == 1)
    }

    @Test("T-07: Ausgaben ohne Händler zählen für keinen Händler mit")
    func testAusgabenOhneHaendlerZaehlenNirgends() throws {
        let heute = try Kalendertag(jahr: 2026, monat: 8, tag: 14)
        let a = kategorieID()
        let haendlerA = UUID()

        let ausgaben = [
            try ausgabe(kategorieID: a, heute: heute, haendlerID: nil),
            try ausgabe(kategorieID: a, heute: heute, haendlerID: nil),
            try ausgabe(kategorieID: a, heute: heute, haendlerID: haendlerA),
        ]

        let zaehlung = AusgabenNutzungszaehler.zaehleHaendlerNutzung(ausgaben)
        #expect(zaehlung.count == 1, "Ausgaben ohne Händler dürfen keinen Eintrag erzeugen, auch nicht unter `nil`.")
        #expect(zaehlung[haendlerA] == 1)
    }

    @Test("Eine leere Ausgabenliste liefert eine leere Händlerzählung")
    func testLeereListeHaendler() {
        #expect(AusgabenNutzungszaehler.zaehleHaendlerNutzung([]).isEmpty)
    }
}
