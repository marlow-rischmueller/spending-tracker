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

    // MARK: - Determinismus bei Summengleichstand (Opus-Review-Befund I-7/T-6, P9)

    /// Drei Kategorien mit exakt derselben Summe: Ohne einen expliziten Tie-Break hinge die Reihenfolge
    /// von der (randomisierten, prozessabhängigen) Iterationsreihenfolge des internen
    /// `[UUID: Int64]`-Dictionaries ab. Zwei unterschiedliche Einfügereihenfolgen derselben drei
    /// Ausgaben müssen dennoch identisch – nach `kategorieID.uuidString` aufsteigend – sortiert sein.
    @Test("Verteilung nach Kategorie ist bei Summengleichstand nach kategorieID.uuidString sortiert")
    func testVerteilungNachKategorieDeterministischBeiGleichstand() throws {
        let tag = try heute()
        let kategorien = [UUID(), UUID(), UUID()]
        let erwarteteReihenfolge = kategorien.sorted { $0.uuidString < $1.uuidString }

        let vorwaerts = try kategorien.map { try ausgabe(betrag: 500, datum: tag, kategorieID: $0) }
        let rueckwaerts = try kategorien.reversed().map { try ausgabe(betrag: 500, datum: tag, kategorieID: $0) }

        #expect(Auswertung.verteilungNachKategorie(vorwaerts).map(\.kategorieID) == erwarteteReihenfolge)
        #expect(Auswertung.verteilungNachKategorie(rueckwaerts).map(\.kategorieID) == erwarteteReihenfolge)
    }

    /// Analog für die Unterkategorie-Verteilung, einschließlich des Postens „ohne Unterkategorie“
    /// (`nil`), der als leerer String vor jeder echten UUID einsortiert wird.
    @Test("Verteilung nach Unterkategorie ist bei Summengleichstand nach unterkategorieID?.uuidString sortiert")
    func testVerteilungNachUnterkategorieDeterministischBeiGleichstand() throws {
        let tag = try heute()
        let hauptkategorie = UUID()
        let unterkategorien: [UUID?] = [UUID(), UUID(), nil]
        let erwarteteReihenfolge = unterkategorien.sorted { ($0?.uuidString ?? "") < ($1?.uuidString ?? "") }

        let vorwaerts = try unterkategorien.map {
            try ausgabe(betrag: 500, datum: tag, kategorieID: hauptkategorie, unterkategorieID: $0)
        }
        let rueckwaerts = try unterkategorien.reversed().map {
            try ausgabe(betrag: 500, datum: tag, kategorieID: hauptkategorie, unterkategorieID: $0)
        }

        #expect(
            Auswertung.verteilungNachUnterkategorie(vorwaerts, hauptkategorieID: hauptkategorie)
                .map(\.unterkategorieID) == erwarteteReihenfolge)
        #expect(
            Auswertung.verteilungNachUnterkategorie(rueckwaerts, hauptkategorieID: hauptkategorie)
                .map(\.unterkategorieID) == erwarteteReihenfolge)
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

    /// T-7 (Opus-Review-Befund, P9): Ein Zeitraum, dessen Start/Ende nicht auf Monatsgrenzen liegt –
    /// wie ihn `letzte365Tage`, `yearToDate` oder ein mehrmonatiger `benutzerdefiniert`-Zeitraum in der
    /// Praxis liefern – muss trotzdem exakt die berührten Kalendermonate liefern und dabei Ausgaben
    /// außerhalb des tatsächlichen Zeitraums (auch wenn sie im selben Kalendermonat liegen) ausklammern.
    @Test("Monatsverlauf bei Teilmonaten an den Zeitraumrändern zählt nur Tage innerhalb des Zeitraums")
    func testMonatsverlaufBeiTeilmonatenAnDenZeitraumraendern() throws {
        let zeitraum = try Kalenderzeitraum(
            start: Kalendertag(jahr: 2026, monat: 2, tag: 15),
            ende: Kalendertag(jahr: 2026, monat: 4, tag: 10)
        )
        let ausgaben = [
            // Vor dem Zeitraumstart, aber im selben Kalendermonat wie `zeitraum.start` – darf nicht mitzählen.
            try ausgabe(betrag: 111, datum: try Kalendertag(jahr: 2026, monat: 2, tag: 10)),
            // Innerhalb des Zeitraums, im (teilweisen) Startmonat.
            try ausgabe(betrag: 200, datum: try Kalendertag(jahr: 2026, monat: 2, tag: 20)),
            // Voller mittlerer Monat.
            try ausgabe(betrag: 300, datum: try Kalendertag(jahr: 2026, monat: 3, tag: 15)),
            // Innerhalb des Zeitraums, im (teilweisen) Endmonat.
            try ausgabe(betrag: 400, datum: try Kalendertag(jahr: 2026, monat: 4, tag: 5)),
            // Nach dem Zeitraumende, aber im selben Kalendermonat wie `zeitraum.ende` – darf nicht mitzählen.
            try ausgabe(betrag: 444, datum: try Kalendertag(jahr: 2026, monat: 4, tag: 20)),
        ]

        let verlauf = Auswertung.monatsverlauf(ausgaben: ausgaben, zeitraum: zeitraum)

        #expect(verlauf.map(\.monat) == [2, 3, 4])
        #expect(verlauf.first { $0.monat == 2 }?.summeCent == 200)
        #expect(verlauf.first { $0.monat == 3 }?.summeCent == 300)
        #expect(verlauf.first { $0.monat == 4 }?.summeCent == 400)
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

    /// T-7 (Opus-Review-Befund, P9): Analog zum Monatsverlauf-Randfall oben, hier für die Tagesansicht
    /// – ein an den Rändern nicht auf Kalendertag-1/Monatsende ausgerichteter Bereich (in der Praxis
    /// über `AuswertungenInhaltAnsicht.tagesansichtDaten` zwar nur bei einem vollen Einzelmonat
    /// erreichbar, die reine Funktion selbst kennt diese Einschränkung aber nicht) darf nur die Tage
    /// innerhalb der übergebenen Grenzen liefern.
    @Test("Tagesansicht bei einem Teilmonat an den Zeitraumrändern liefert nur die Tage dazwischen")
    func testTagesansichtBeiTeilmonatAnDenZeitraumraendern() throws {
        let teilmonat = try Kalenderzeitraum(
            start: Kalendertag(jahr: 2026, monat: 6, tag: 10),
            ende: Kalendertag(jahr: 2026, monat: 6, tag: 20)
        )
        let ausgaben = [
            try ausgabe(betrag: 111, datum: try Kalendertag(jahr: 2026, monat: 6, tag: 9)),
            try ausgabe(betrag: 222, datum: try Kalendertag(jahr: 2026, monat: 6, tag: 10)),
            try ausgabe(betrag: 333, datum: try Kalendertag(jahr: 2026, monat: 6, tag: 20)),
            try ausgabe(betrag: 444, datum: try Kalendertag(jahr: 2026, monat: 6, tag: 21)),
        ]

        let tagesansicht = Auswertung.tagesansicht(ausgaben: ausgaben, monat: teilmonat)

        #expect(tagesansicht.count == 11)
        #expect(tagesansicht.map(\.tag.tag) == Array(10...20))
        #expect(tagesansicht.first { $0.tag.tag == 10 }?.summeCent == 222)
        #expect(tagesansicht.first { $0.tag.tag == 20 }?.summeCent == 333)
    }

    // MARK: - Leerzustand von Kategorie-/Unterkategorie-Verteilung (Opus-Review-Befund T-8, P9)

    @Test("Verteilung nach Kategorie einer leeren Menge ist leer")
    func testVerteilungNachKategorieLeereMenge() {
        #expect(Auswertung.verteilungNachKategorie([]).isEmpty)
    }

    @Test("Verteilung nach Unterkategorie einer leeren Menge ist leer")
    func testVerteilungNachUnterkategorieLeereMenge() {
        #expect(Auswertung.verteilungNachUnterkategorie([], hauptkategorieID: UUID()).isEmpty)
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
