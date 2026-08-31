import AusgabenDomain
import Foundation
import Testing

@Suite("Auswertung")
struct AuswertungTests {
    /// Ende des Jahres, damit ein ganzer Jahreszeitraum (Januar bis Dezember) getestet werden kann,
    /// ohne gegen die Zukunftsprüfung von `Ausgabe` zu verstoßen.
    private func heute() throws -> Kalendertag { try Kalendertag(jahr: 2026, monat: 12, tag: 31) }

    private func ausgabe(
        betrag cent: Int64 = 500,
        datum: Kalendertag,
        kategorieID: UUID = UUID(),
        unterkategorieID: UUID? = nil,
        herkunft: Herkunft = .manuell
    ) throws -> Ausgabe {
        try Ausgabe(
            metadaten: try testMetadaten(),
            betrag: try Geldbetrag(cent: cent),
            datum: datum,
            heute: try heute(),
            kategorieID: kategorieID,
            unterkategorieID: unterkategorieID,
            herkunft: herkunft
        )
    }

    // MARK: - Gesamtsumme/Anzahl

    @Test("Gesamtsumme und Anzahl einer leeren Menge sind 0")
    func testLeereMenge() {
        #expect(Auswertung.gesamtsummeCent([]) == 0)
        #expect(Auswertung.anzahl([]) == 0)
    }

    @Test("Gesamtsumme und Anzahl summieren korrekt über mehrere Ausgaben")
    func testNichtleereMenge() throws {
        let tag = try heute()
        let ausgaben = [
            try ausgabe(betrag: 500, datum: tag),
            try ausgabe(betrag: 1_250, datum: tag),
            try ausgabe(betrag: 99, datum: tag),
        ]

        #expect(Auswertung.gesamtsummeCent(ausgaben) == 1_849)
        #expect(Auswertung.anzahl(ausgaben) == 3)
    }

    // MARK: - Verteilung nach Kategorie

    @Test("Verteilung nach Kategorie: Summe der Anteile entspricht der Gesamtsumme")
    func testVerteilungNachKategorieSummenkontrolle() throws {
        let tag = try heute()
        let kategorieA = UUID()
        let kategorieB = UUID()
        let ausgaben = [
            try ausgabe(betrag: 500, datum: tag, kategorieID: kategorieA),
            try ausgabe(betrag: 300, datum: tag, kategorieID: kategorieA),
            try ausgabe(betrag: 700, datum: tag, kategorieID: kategorieB),
        ]

        let verteilung = Auswertung.verteilungNachKategorie(ausgaben)

        #expect(verteilung.reduce(0) { $0 + $1.summeCent } == Auswertung.gesamtsummeCent(ausgaben))
        #expect(verteilung.first?.kategorieID == kategorieA)
        #expect(verteilung.first?.summeCent == 800)
        #expect(verteilung.last?.kategorieID == kategorieB)
        #expect(verteilung.last?.summeCent == 700)
    }

    // MARK: - Verteilung nach Unterkategorie

    @Test("Verteilung nach Unterkategorie zeigt einen eigenen Posten „ohne Unterkategorie“")
    func testVerteilungNachUnterkategorieOhnePosten() throws {
        let tag = try heute()
        let hauptkategorie = UUID()
        let andereKategorie = UUID()
        let unterkategorie = UUID()
        let ausgaben = [
            try ausgabe(betrag: 500, datum: tag, kategorieID: hauptkategorie, unterkategorieID: unterkategorie),
            try ausgabe(betrag: 200, datum: tag, kategorieID: hauptkategorie, unterkategorieID: nil),
            try ausgabe(betrag: 999, datum: tag, kategorieID: andereKategorie, unterkategorieID: nil),
        ]

        let verteilung = Auswertung.verteilungNachUnterkategorie(ausgaben, hauptkategorieID: hauptkategorie)

        #expect(verteilung.count == 2)
        #expect(verteilung.contains(Auswertung.UnterkategorieAnteil(unterkategorieID: unterkategorie, summeCent: 500)))
        #expect(verteilung.contains(Auswertung.UnterkategorieAnteil(unterkategorieID: nil, summeCent: 200)))
        // Die andere Hauptkategorie darf in dieser Verteilung nicht auftauchen.
        #expect(verteilung.reduce(0) { $0 + $1.summeCent } == 700)
    }

    // MARK: - Monatsverlauf (Zeitraum als eigenes Argument)

    @Test("Monatsverlauf enthält alle zwölf Monate eines Jahres, auch ohne jede Ausgabe")
    func testMonatsverlaufEnthaeltMonateOhneAusgaben() throws {
        let zeitraum = try Kalenderzeitraum(
            start: Kalendertag(jahr: 2026, monat: 1, tag: 1),
            ende: Kalendertag(jahr: 2026, monat: 12, tag: 31)
        )
        // Nur eine einzige Ausgabe, mitten im Jahr (Juni) – Regressionstest gegen einen aus
        // min/max der Treffer abgeleiteten, zu engen Bereich: Ohne den expliziten Zeitraum als
        // eigenes Argument gäbe es nur einen einzigen Monat (Juni) statt zwölf.
        let ausgaben = [try ausgabe(betrag: 1_000, datum: try Kalendertag(jahr: 2026, monat: 6, tag: 15))]

        let verlauf = Auswertung.monatsverlauf(ausgaben: ausgaben, zeitraum: zeitraum)

        #expect(verlauf.count == 12)
        #expect(verlauf.map(\.monat) == Array(1...12))
        #expect(verlauf.allSatisfy { $0.jahr == 2026 })
        for eintrag in verlauf where eintrag.monat != 6 {
            #expect(eintrag.summeCent == 0)
        }
        #expect(verlauf.first { $0.monat == 6 }?.summeCent == 1_000)
    }

    @Test("Monatsverlauf summiert mehrere Ausgaben desselben Monats korrekt")
    func testMonatsverlaufSummiertDenselbenMonat() throws {
        let zeitraum = try Kalenderzeitraum(
            start: Kalendertag(jahr: 2026, monat: 3, tag: 1),
            ende: Kalendertag(jahr: 2026, monat: 3, tag: 31)
        )
        let ausgaben = [
            try ausgabe(betrag: 400, datum: try Kalendertag(jahr: 2026, monat: 3, tag: 1)),
            try ausgabe(betrag: 600, datum: try Kalendertag(jahr: 2026, monat: 3, tag: 31)),
        ]

        let verlauf = Auswertung.monatsverlauf(ausgaben: ausgaben, zeitraum: zeitraum)

        #expect(verlauf.count == 1)
        #expect(verlauf.first?.summeCent == 1_000)
    }

    // MARK: - Tagesansicht (Zeitraum als eigenes Argument)

    @Test("Tagesansicht enthält alle Tage eines Monats, auch ohne jede Ausgabe")
    func testTagesansichtEnthaeltTageOhneAusgaben() throws {
        let april = try Kalenderzeitraum(
            start: Kalendertag(jahr: 2026, monat: 4, tag: 1),
            ende: Kalendertag(jahr: 2026, monat: 4, tag: 30)
        )
        let ausgaben = [try ausgabe(betrag: 250, datum: try Kalendertag(jahr: 2026, monat: 4, tag: 10))]

        let tagesansicht = Auswertung.tagesansicht(ausgaben: ausgaben, monat: april)

        #expect(tagesansicht.count == 30)
        for eintrag in tagesansicht where eintrag.tag.tag != 10 {
            #expect(eintrag.summeCent == 0)
        }
        #expect(tagesansicht.first { $0.tag.tag == 10 }?.summeCent == 250)
    }

    // MARK: - Wiederkehrend/unregelmäßig

    @Test("Wiederkehrend- und Unregelmäßig-Summe ergeben zusammen die Gesamtsumme")
    func testHerkunftAufteilungErgibtGesamtsumme() throws {
        let tag = try heute()
        let ausgaben = [
            try ausgabe(betrag: 500, datum: tag, herkunft: .manuell),
            try ausgabe(betrag: 300, datum: tag, herkunft: .wiederkehrend),
            try ausgabe(betrag: 200, datum: tag, herkunft: .wiederkehrend),
        ]

        let aufteilung = Auswertung.herkunftAufteilung(ausgaben)

        #expect(aufteilung.wiederkehrendSummeCent == 500)
        #expect(aufteilung.unregelmaessigSummeCent == 500)
        #expect(
            aufteilung.wiederkehrendSummeCent + aufteilung.unregelmaessigSummeCent
                == Auswertung.gesamtsummeCent(ausgaben)
        )
    }
}
