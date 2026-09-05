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
        haendlerID: UUID? = nil,
        herkunft: Herkunft = .manuell
    ) throws -> Ausgabe {
        try Ausgabe(
            metadaten: try testMetadaten(),
            betrag: try Geldbetrag(cent: cent),
            datum: datum,
            heute: try heute(),
            kategorieID: kategorieID,
            unterkategorieID: unterkategorieID,
            haendlerID: haendlerID,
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

    /// P9.1 Schritt 10, Stopp-D-Nachbesserung: gezielter Regressionstest für die Umstellung auf einen
    /// Gruppierungsdurchlauf – der Dictionary-Schlüssel muss Jahr **und** Monat tragen. Ein Zeitraum
    /// über eine Jahresgrenze hinweg enthält zweimal „Monat 1“ (Januar 2025 und Januar 2026); ein nach
    /// Monat allein gruppierender Fehler würde beide Summen fälschlich zusammenfassen.
    @Test("Monatsverlauf über eine Jahresgrenze hinweg unterscheidet denselben Monat verschiedener Jahre")
    func testMonatsverlaufUnterscheidetGleichenMonatVerschiedenerJahre() throws {
        let zeitraum = try Kalenderzeitraum(
            start: Kalendertag(jahr: 2025, monat: 1, tag: 1),
            ende: Kalendertag(jahr: 2026, monat: 1, tag: 31)
        )
        let ausgaben = [
            try ausgabe(betrag: 500, datum: try Kalendertag(jahr: 2025, monat: 1, tag: 15)),
            try ausgabe(betrag: 300, datum: try Kalendertag(jahr: 2026, monat: 1, tag: 15)),
        ]

        let verlauf = Auswertung.monatsverlauf(ausgaben: ausgaben, zeitraum: zeitraum)

        #expect(verlauf.count == 13)
        #expect(verlauf.map(\.jahr) == [2025, 2025, 2025, 2025, 2025, 2025, 2025, 2025, 2025, 2025, 2025, 2025, 2026])
        #expect(verlauf.first?.jahr == 2025 && verlauf.first?.monat == 1)
        #expect(verlauf.first?.summeCent == 500)
        #expect(verlauf.last?.jahr == 2026 && verlauf.last?.monat == 1)
        #expect(verlauf.last?.summeCent == 300)
    }

    /// Schaltjahrgrenze: Februar 2024 hat 29 Tage; eine Ausgabe am 29.02. muss dem Februar-Eintrag
    /// zugeordnet werden, nicht verworfen oder in den März verschoben werden.
    @Test("Monatsverlauf zählt eine Ausgabe am 29. Februar eines Schaltjahres dem Februar zu")
    func testMonatsverlaufSchaltjahrFebruarZaehltKorrekt() throws {
        let jahr2024 = try Kalenderzeitraum(
            start: Kalendertag(jahr: 2024, monat: 1, tag: 1),
            ende: Kalendertag(jahr: 2024, monat: 12, tag: 31)
        )
        let ausgaben = [try ausgabe(betrag: 250, datum: try Kalendertag(jahr: 2024, monat: 2, tag: 29))]

        let verlauf = Auswertung.monatsverlauf(ausgaben: ausgaben, zeitraum: jahr2024)

        #expect(verlauf.count == 12)
        #expect(verlauf.first { $0.monat == 2 }?.summeCent == 250)
        for eintrag in verlauf where eintrag.monat != 2 {
            #expect(eintrag.summeCent == 0)
        }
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

    /// Schaltjahrgrenze: Februar 2024 muss mit allen 29 Tagen erscheinen (nicht 28), und eine Ausgabe
    /// am 29.02. muss exakt diesem letzten Tag zugeordnet werden.
    @Test("Tagesansicht enthält im Februar eines Schaltjahres alle 29 Tage, inklusive des 29.")
    func testTagesansichtSchaltjahrEnthaeltNeunundzwanzigTage() throws {
        let februar2024 = try Kalenderzeitraum(
            start: Kalendertag(jahr: 2024, monat: 2, tag: 1),
            ende: Kalendertag(jahr: 2024, monat: 2, tag: 29)
        )
        let ausgaben = [try ausgabe(betrag: 250, datum: try Kalendertag(jahr: 2024, monat: 2, tag: 29))]

        let tagesansicht = Auswertung.tagesansicht(ausgaben: ausgaben, monat: februar2024)

        #expect(tagesansicht.count == 29)
        #expect(tagesansicht.map(\.tag.tag) == Array(1...29))
        #expect(tagesansicht.last?.summeCent == 250)
        for eintrag in tagesansicht where eintrag.tag.tag != 29 {
            #expect(eintrag.summeCent == 0)
        }
    }

    /// Unveränderte Cent-Summen (Stopp-D-Nachbesserung): mehrere Ausgaben desselben Tages müssen
    /// weiterhin korrekt aufsummiert werden, nicht nur die jeweils letzte gezählt oder überschrieben.
    @Test("Tagesansicht summiert mehrere Ausgaben desselben Tages korrekt")
    func testTagesansichtSummiertMehrereAusgabenDesselbenTages() throws {
        let april = try Kalenderzeitraum(
            start: Kalendertag(jahr: 2026, monat: 4, tag: 1),
            ende: Kalendertag(jahr: 2026, monat: 4, tag: 30)
        )
        let ausgaben = [
            try ausgabe(betrag: 100, datum: try Kalendertag(jahr: 2026, monat: 4, tag: 5)),
            try ausgabe(betrag: 250, datum: try Kalendertag(jahr: 2026, monat: 4, tag: 5)),
            try ausgabe(betrag: 999, datum: try Kalendertag(jahr: 2026, monat: 4, tag: 6)),
        ]

        let tagesansicht = Auswertung.tagesansicht(ausgaben: ausgaben, monat: april)

        #expect(tagesansicht.first { $0.tag.tag == 5 }?.summeCent == 350)
        #expect(tagesansicht.first { $0.tag.tag == 6 }?.summeCent == 999)
        #expect(tagesansicht.reduce(0) { $0 + $1.summeCent } == 1_349)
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

    // MARK: - Verteilung nach Händler (P9.1 Schritt 10, S-9)

    /// T-09: eine leere Menge liefert eine leere Verteilung, keine Sonderbehandlung nötig.
    @Test("Verteilung nach Händler einer leeren Menge ist leer")
    func testVerteilungNachHaendlerLeereMenge() {
        #expect(Auswertung.verteilungNachHaendler([]).isEmpty)
    }

    /// T-10: „Ohne Händler“ (`haendlerID == nil`) erscheint als eigener Posten und bleibt auch dann
    /// erhalten, wenn zusätzlich echte Händler mit größeren Summen vorhanden sind.
    @Test("„Ohne Händler“ erscheint als eigener Posten und verschwindet nie")
    func testVerteilungNachHaendlerOhnePostenBleibtErhalten() throws {
        let tag = try heute()
        let haendlerA = UUID()
        let ausgaben = [
            try ausgabe(betrag: 5_000, datum: tag, haendlerID: haendlerA),
            try ausgabe(betrag: 300, datum: tag, haendlerID: nil),
            try ausgabe(betrag: 200, datum: tag, haendlerID: nil),
        ]

        let verteilung = Auswertung.verteilungNachHaendler(ausgaben)

        #expect(verteilung.contains(Auswertung.HaendlerAnteil(haendlerID: nil, summeCent: 500)))
        #expect(verteilung.contains(Auswertung.HaendlerAnteil(haendlerID: haendlerA, summeCent: 5_000)))
        #expect(verteilung.reduce(0) { $0 + $1.summeCent } == Auswertung.gesamtsummeCent(ausgaben))
    }

    @Test("Verteilung nach Händler: Summe der Anteile entspricht der Gesamtsumme")
    func testVerteilungNachHaendlerSummenkontrolle() throws {
        let tag = try heute()
        let haendlerA = UUID()
        let haendlerB = UUID()
        let ausgaben = [
            try ausgabe(betrag: 500, datum: tag, haendlerID: haendlerA),
            try ausgabe(betrag: 300, datum: tag, haendlerID: haendlerA),
            try ausgabe(betrag: 700, datum: tag, haendlerID: haendlerB),
        ]

        let verteilung = Auswertung.verteilungNachHaendler(ausgaben)

        #expect(verteilung.reduce(0) { $0 + $1.summeCent } == Auswertung.gesamtsummeCent(ausgaben))
        #expect(verteilung.first?.haendlerID == haendlerA)
        #expect(verteilung.first?.summeCent == 800)
        #expect(verteilung.last?.haendlerID == haendlerB)
        #expect(verteilung.last?.summeCent == 700)
    }

    /// Analog zur bestehenden Kategorie-/Unterkategorie-Determinismusprüfung: Bei Summengleichstand
    /// ist die Reihenfolge unabhängig von der Dictionary-Iterationsreihenfolge, `nil` sortiert vor
    /// jeder echten UUID.
    @Test("Verteilung nach Händler ist bei Summengleichstand nach haendlerID?.uuidString sortiert")
    func testVerteilungNachHaendlerDeterministischBeiGleichstand() throws {
        let tag = try heute()
        let haendler: [UUID?] = [UUID(), UUID(), nil]
        let erwarteteReihenfolge = haendler.sorted { ($0?.uuidString ?? "") < ($1?.uuidString ?? "") }

        let vorwaerts = try haendler.map { try ausgabe(betrag: 500, datum: tag, haendlerID: $0) }
        let rueckwaerts = try haendler.reversed().map { try ausgabe(betrag: 500, datum: tag, haendlerID: $0) }

        #expect(Auswertung.verteilungNachHaendler(vorwaerts).map(\.haendlerID) == erwarteteReihenfolge)
        #expect(Auswertung.verteilungNachHaendler(rueckwaerts).map(\.haendlerID) == erwarteteReihenfolge)
    }

    // MARK: - Top-N mit Sammelposten „Weitere“ (P9.1 Schritt 10, T-26, T-27)

    private func haendlerAnteile(_ summen: [Int64]) -> [Auswertung.HaendlerAnteil] {
        summen.map { Auswertung.HaendlerAnteil(haendlerID: UUID(), summeCent: $0) }
    }

    /// T-26: `n` größer als die Anzahl der Posten – alle bleiben Einzelposten, kein „Weitere“.
    @Test("topNMitRest: n größer als die Anzahl liefert nur Einzelposten")
    func testTopNMitRestNGroesserAlsAnzahl() {
        let anteile = haendlerAnteile([500, 300, 100])
        let ergebnis = Auswertung.topNMitRest(anteile, n: 8, summeCent: \.summeCent)

        #expect(ergebnis.count == 3)
        #expect(
            ergebnis.allSatisfy {
                if case .einzelposten = $0 { return true }
                return false
            })
    }

    /// T-26: `n` gleich der Anzahl – ebenfalls alle Einzelposten, kein „Weitere“, obwohl beim
    /// naiven Aufteilen an der Grenze ein leerer Rest entstünde.
    @Test("topNMitRest: n gleich der Anzahl liefert nur Einzelposten, kein leeres „Weitere“")
    func testTopNMitRestNGleichAnzahl() {
        let anteile = haendlerAnteile([500, 300, 100])
        let ergebnis = Auswertung.topNMitRest(anteile, n: 3, summeCent: \.summeCent)

        #expect(ergebnis.count == 3)
        #expect(
            ergebnis.allSatisfy {
                if case .einzelposten = $0 { return true }
                return false
            })
    }

    /// T-26: `n == 0` bei nichtleerer Eingabe fasst alles in einem „Weitere“-Posten zusammen.
    @Test("topNMitRest: n == 0 fasst die gesamte nichtleere Eingabe in „Weitere“ zusammen")
    func testTopNMitRestNGleichNull() {
        let anteile = haendlerAnteile([500, 300, 100])
        let ergebnis = Auswertung.topNMitRest(anteile, n: 0, summeCent: \.summeCent)

        #expect(ergebnis.count == 1)
        guard case .weitere(let summeCent, let anzahl) = ergebnis[0] else {
            Issue.record("Erwartet: genau ein `.weitere`-Posten")
            return
        }
        #expect(summeCent == 900)
        #expect(anzahl == 3)
    }

    /// T-26: `n == 0` bei leerer Eingabe liefert `[]`, kein „Weitere“ ohne zusammengefassten Inhalt.
    @Test("topNMitRest: n == 0 bei leerer Eingabe liefert eine leere Liste")
    func testTopNMitRestNGleichNullBeiLeererEingabe() {
        let ergebnis = Auswertung.topNMitRest(
            [Auswertung.HaendlerAnteil](), n: 0, summeCent: \.summeCent)
        #expect(ergebnis.isEmpty)
    }

    /// T-26: Gleichstand an der Schnittstelle n/n+1 – die vorgelagerte Sortierung von
    /// `verteilungNachHaendler` hat das bereits deterministisch aufgelöst; `topNMitRest` selbst
    /// schneidet nur an fester Position, ohne den Gleichstand erneut zu bewerten.
    @Test("topNMitRest: Gleichstand an der Top-N-Grenze folgt der vorgelagerten deterministischen Sortierung")
    func testTopNMitRestGleichstandAnDerGrenze() throws {
        let tag = try heute()
        // Vier Händler mit identischer Summe: bei n == 2 liegt die Grenze mitten im Gleichstand.
        let haendler = (0..<4).map { _ in UUID() }
        let ausgaben = try haendler.map { try ausgabe(betrag: 500, datum: tag, haendlerID: $0) }
        let verteilung = Auswertung.verteilungNachHaendler(ausgaben)
        let erwarteteTopIDs = Array(verteilung.prefix(2).map(\.haendlerID))

        let ergebnis = Auswertung.topNMitRest(verteilung, n: 2, summeCent: \.summeCent)

        let tatsaechlicheTopIDs = ergebnis.compactMap { posten -> UUID?? in
            if case .einzelposten(let anteil) = posten { return anteil.haendlerID }
            return nil
        }
        #expect(tatsaechlicheTopIDs.map { $0 } == erwarteteTopIDs.map { $0 })
        guard case .weitere(let summeCent, let anzahl) = ergebnis.last else {
            Issue.record("Erwartet: ein abschließender `.weitere`-Posten")
            return
        }
        #expect(anzahl == 2)
        #expect(summeCent == 1_000)
    }

    /// T-27: Zufallsmengen mit festem Seed – die Summe aller Posten (Einzelposten + „Weitere“) ist per
    /// Konstruktion exakt die Gesamtsumme, unabhängig von `n`.
    @Test("topNMitRest: Summe aller Posten inkl. „Weitere“ entspricht stets der Gesamtsumme (fester Seed)")
    func testTopNMitRestSummenkontrolleMitFestemSeed() {
        var zufall = SplitMix64(seed: 7)
        let anteile = (0..<20).map { _ in
            Auswertung.HaendlerAnteil(haendlerID: UUID(), summeCent: Int64(1 + zufall.next() % 10_000))
        }
        let gesamtsumme = anteile.reduce(Int64(0)) { $0 + $1.summeCent }

        for n in [0, 1, 8, 19, 20, 21] {
            let ergebnis = Auswertung.topNMitRest(anteile, n: n, summeCent: \.summeCent)
            let summeAllerPosten = ergebnis.reduce(Int64(0)) { summe, posten in
                switch posten {
                case .einzelposten(let anteil): return summe + anteil.summeCent
                case .weitere(let summeCent, _): return summe + summeCent
                }
            }
            #expect(summeAllerPosten == gesamtsumme, "n=\(n)")
        }
    }
}

/// Deterministischer, seedbarer Pseudozufallsgenerator für T-27 – dieselbe einfache SplitMix64-Form
/// wie in `Sources/AusgabenTestunterstuetzung/ReferenzbestandGenerator.swift`, hier lokal dupliziert,
/// weil `AuswertungTests` (Domäne, keine Persistenz) nicht von `AusgabenTestunterstuetzung` abhängt.
private struct SplitMix64 {
    private var zustand: UInt64

    init(seed: UInt64) { zustand = seed }

    mutating func next() -> UInt64 {
        zustand &+= 0x9E37_79B9_7F4A_7C15
        var ergebnis = zustand
        ergebnis = (ergebnis ^ (ergebnis >> 30)) &* 0xBF58_476D_1CE4_E5B9
        ergebnis = (ergebnis ^ (ergebnis >> 27)) &* 0x94D0_49BB_1331_11EB
        return ergebnis ^ (ergebnis >> 31)
    }
}
