import AusgabenDomain
import Foundation
import Testing

/// Vertragstests für `AusgabeRepository`, ausgeführt gegen den Test-Doppelgänger `SpeicherFake`.
@Suite("AusgabeRepository – Vertrag")
struct AusgabeRepositoryVertragsTests {

    private func heute() throws -> Kalendertag {
        try Kalendertag(jahr: 2026, monat: 8, tag: 13)
    }

    private func ausgabe(
        betrag cent: Int64 = 500,
        datum: Kalendertag,
        heute: Kalendertag,
        kategorieID: UUID = UUID(),
        unterkategorieID: UUID? = nil,
        haendlerID: UUID? = nil,
        zahlungsquelleID: UUID? = nil,
        notiz: String? = nil,
        herkunft: Herkunft = .manuell,
        geloeschtAm: Kalendertag? = nil
    ) throws -> Ausgabe {
        try Ausgabe(
            metadaten: try testMetadaten(),
            betrag: try Geldbetrag(cent: cent),
            datum: datum,
            heute: heute,
            kategorieID: kategorieID,
            unterkategorieID: unterkategorieID,
            haendlerID: haendlerID,
            zahlungsquelleID: zahlungsquelleID,
            notiz: notiz,
            herkunft: herkunft,
            geloeschtAm: geloeschtAm
        )
    }

    // MARK: - Speichern und Metadatenvergabe

    @Test("speichern vergibt bei Neuanlage Revision 1, bei Aktualisierung eine höhere Revision")
    func testSpeichernVergibtRevisionen() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        let angelegt = try await speicher.speichern(ausgabe(datum: tag, heute: tag), heute: tag)
        #expect(angelegt.metadaten.aenderungskennung.revision == 1)

        let geaendert = try Ausgabe(
            metadaten: angelegt.metadaten,
            betrag: try Geldbetrag(cent: 999),
            datum: angelegt.datum,
            heute: tag,
            kategorieID: angelegt.kategorieID
        )
        let aktualisiert = try await speicher.speichern(geaendert, heute: tag)
        #expect(aktualisiert.metadaten.aenderungskennung.revision == 2)
        #expect(aktualisiert.betrag.cent == 999)
    }

    // MARK: - Filter

    @Test("suchen filtert nach Zeitraum")
    func testSuchenFiltertNachZeitraum() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        let imJanuar = try ausgabe(datum: try Kalendertag(jahr: 2026, monat: 1, tag: 15), heute: tag)
        let imAugust = try ausgabe(datum: tag, heute: tag)
        _ = try await speicher.speichern(imJanuar, heute: tag)
        _ = try await speicher.speichern(imAugust, heute: tag)

        let zeitraum = try Kalenderzeitraum(
            start: try Kalendertag(jahr: 2026, monat: 8, tag: 1),
            ende: try Kalendertag(jahr: 2026, monat: 8, tag: 31)
        )
        let treffer = try await speicher.suchen(AusgabenFilter(zeitraum: zeitraum))
        #expect(treffer.map(\.metadaten.id) == [imAugust.metadaten.id])
    }

    @Test("suchen filtert nach Kategorie")
    func testSuchenFiltertNachKategorie() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        let gesuchteKategorie = UUID()
        let treffer1 = try ausgabe(datum: tag, heute: tag, kategorieID: gesuchteKategorie)
        let treffer2 = try ausgabe(datum: tag, heute: tag)
        _ = try await speicher.speichern(treffer1, heute: tag)
        _ = try await speicher.speichern(treffer2, heute: tag)

        let ergebnis = try await speicher.suchen(AusgabenFilter(kategorieID: gesuchteKategorie))
        #expect(ergebnis.map(\.metadaten.id) == [treffer1.metadaten.id])
    }

    @Test("suchen filtert nach Herkunft")
    func testSuchenFiltertNachHerkunft() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        let manuell = try ausgabe(datum: tag, heute: tag, herkunft: .manuell)
        let wiederkehrend = try ausgabe(datum: tag, heute: tag, herkunft: .wiederkehrend)
        _ = try await speicher.speichern(manuell, heute: tag)
        _ = try await speicher.speichern(wiederkehrend, heute: tag)

        let ergebnis = try await speicher.suchen(AusgabenFilter(herkunft: .wiederkehrend))
        #expect(ergebnis.map(\.metadaten.id) == [wiederkehrend.metadaten.id])
    }

    @Test("suchen mit Volltext findet Treffer in der Notiz")
    func testSuchenFindetTrefferInNotiz() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        let treffer = try ausgabe(datum: tag, heute: tag, notiz: "Wocheneinkauf im Supermarkt")
        let keinTreffer = try ausgabe(datum: tag, heute: tag, notiz: "Tanken")
        _ = try await speicher.speichern(treffer, heute: tag)
        _ = try await speicher.speichern(keinTreffer, heute: tag)

        let ergebnis = try await speicher.suchen(AusgabenFilter(volltext: "supermarkt"))
        #expect(ergebnis.map(\.metadaten.id) == [treffer.metadaten.id])
    }

    @Test("suchen mit Volltext findet Treffer im Händlernamen")
    func testSuchenFindetTrefferImHaendlernamen() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        let haendler = try await speicher.speichern(
            Haendler(metadaten: try testMetadaten(), anzeigename: "Edeka Müller"),
            heute: tag
        )
        let treffer = try ausgabe(datum: tag, heute: tag, haendlerID: haendler.metadaten.id)
        let keinTreffer = try ausgabe(datum: tag, heute: tag)
        _ = try await speicher.speichern(treffer, heute: tag)
        _ = try await speicher.speichern(keinTreffer, heute: tag)

        let ergebnis = try await speicher.suchen(AusgabenFilter(volltext: "edeka"))
        #expect(ergebnis.map(\.metadaten.id) == [treffer.metadaten.id])
    }

    @Test("suchen mit ausschließlich Leerzeichen als Volltext liefert dasselbe Ergebnis wie ohne Volltextfilter")
    func testSuchenMitNurLeerzeichenVolltextLiefertUngefiltert() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        let erste = try ausgabe(datum: tag, heute: tag, notiz: "Wocheneinkauf")
        let zweite = try ausgabe(datum: tag, heute: tag, notiz: "Tanken")
        _ = try await speicher.speichern(erste, heute: tag)
        _ = try await speicher.speichern(zweite, heute: tag)

        let ohneFilter = try await speicher.suchen(AusgabenFilter(), sortierung: .datumAbsteigend)
        let mitWhitespace = try await speicher.suchen(
            AusgabenFilter(volltext: "   "), sortierung: .datumAbsteigend)
        #expect(mitWhitespace.map(\.metadaten.id) == ohneFilter.map(\.metadaten.id))
    }

    // MARK: - Papierkorb

    @Test("suchen blendet Papierkorb-Einträge standardmäßig aus")
    func testSuchenBlendetPapierkorbStandardmaessigAus() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        let aktiv = try ausgabe(datum: tag, heute: tag)
        let imPapierkorb = try ausgabe(datum: tag, heute: tag, geloeschtAm: tag)
        _ = try await speicher.speichern(aktiv, heute: tag)
        _ = try await speicher.speichern(imPapierkorb, heute: tag)

        let ergebnis = try await speicher.suchen(AusgabenFilter())
        #expect(ergebnis.map(\.metadaten.id) == [aktiv.metadaten.id])
    }

    @Test("suchen mit nurPapierkorb liefert ausschließlich gelöschte Ausgaben")
    func testSuchenMitNurPapierkorbLiefertNurGeloeschte() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        let aktiv = try ausgabe(datum: tag, heute: tag)
        let imPapierkorb = try ausgabe(datum: tag, heute: tag, geloeschtAm: tag)
        _ = try await speicher.speichern(aktiv, heute: tag)
        _ = try await speicher.speichern(imPapierkorb, heute: tag)

        let ergebnis = try await speicher.suchen(AusgabenFilter(nurPapierkorb: true))
        #expect(ergebnis.map(\.metadaten.id) == [imPapierkorb.metadaten.id])
    }

    // MARK: - Sortierung und Limit

    @Test("suchen sortiert nach Datum absteigend")
    func testSuchenSortiertNachDatumAbsteigend() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        let frueh = try ausgabe(datum: try Kalendertag(jahr: 2026, monat: 1, tag: 1), heute: tag)
        let spaet = try ausgabe(datum: tag, heute: tag)
        _ = try await speicher.speichern(frueh, heute: tag)
        _ = try await speicher.speichern(spaet, heute: tag)

        let ergebnis = try await speicher.suchen(AusgabenFilter(), sortierung: .datumAbsteigend)
        #expect(ergebnis.map(\.metadaten.id) == [spaet.metadaten.id, frueh.metadaten.id])
    }

    @Test("suchen sortiert nach Betrag aufsteigend")
    func testSuchenSortiertNachBetragAufsteigend() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        let teuer = try ausgabe(betrag: 9_999, datum: tag, heute: tag)
        let guenstig = try ausgabe(betrag: 100, datum: tag, heute: tag)
        _ = try await speicher.speichern(teuer, heute: tag)
        _ = try await speicher.speichern(guenstig, heute: tag)

        let ergebnis = try await speicher.suchen(AusgabenFilter(), sortierung: .betragAufsteigend)
        #expect(ergebnis.map(\.metadaten.id) == [guenstig.metadaten.id, teuer.metadaten.id])
    }

    @Test("suchen respektiert limit")
    func testSuchenRespektiertLimit() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        for _ in 0..<5 {
            _ = try await speicher.speichern(ausgabe(datum: tag, heute: tag), heute: tag)
        }
        let ergebnis = try await speicher.suchen(AusgabenFilter(), sortierung: .datumAbsteigend, limit: 2)
        #expect(ergebnis.count == 2)
    }

    @Test("suchen mit negativem limit wirft ungueltigesLimit")
    func testSuchenMitNegativemLimitWirftFehler() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        _ = try await speicher.speichern(ausgabe(datum: tag, heute: tag), heute: tag)

        await #expect(throws: AusgabenSuchfehler.ungueltigesLimit(-1)) {
            try await speicher.suchen(AusgabenFilter(), sortierung: .datumAbsteigend, limit: -1)
        }
    }

    @Test("suchen mit limit 0 liefert ein leeres Ergebnis statt eines Fehlers")
    func testSuchenMitLimitNullLiefertLeeresErgebnis() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        _ = try await speicher.speichern(ausgabe(datum: tag, heute: tag), heute: tag)

        let ergebnis = try await speicher.suchen(AusgabenFilter(), sortierung: .datumAbsteigend, limit: 0)
        #expect(ergebnis.isEmpty)
    }

    // MARK: - Stabile Sekundärsortierung bei Gleichstand

    @Test("Gleichstand bei Datum wird sekundär stabil nach UUID aufsteigend sortiert")
    func testGleichstandBeiDatumSortiertNachUUID() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        let a = try ausgabe(datum: tag, heute: tag)
        let b = try ausgabe(datum: tag, heute: tag)
        // Bewusst in umgekehrter UUID-Reihenfolge gespeichert, damit ein Test, der zufällig die
        // Einfügereihenfolge widerspiegelt, nicht fälschlich grün wird.
        let erwarteteReihenfolge = [a, b].sorted { $0.metadaten.id.uuidString < $1.metadaten.id.uuidString }
        for ausgabe in erwarteteReihenfolge.reversed() {
            _ = try await speicher.speichern(ausgabe, heute: tag)
        }

        let absteigend = try await speicher.suchen(AusgabenFilter(), sortierung: .datumAbsteigend)
        #expect(absteigend.map(\.metadaten.id) == erwarteteReihenfolge.map(\.metadaten.id))

        let aufsteigend = try await speicher.suchen(AusgabenFilter(), sortierung: .datumAufsteigend)
        #expect(aufsteigend.map(\.metadaten.id) == erwarteteReihenfolge.map(\.metadaten.id))
    }

    @Test("Gleichstand bei Betrag wird sekundär stabil nach UUID aufsteigend sortiert")
    func testGleichstandBeiBetragSortiertNachUUID() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        let a = try ausgabe(betrag: 500, datum: tag, heute: tag)
        let b = try ausgabe(betrag: 500, datum: tag, heute: tag)
        let erwarteteReihenfolge = [a, b].sorted { $0.metadaten.id.uuidString < $1.metadaten.id.uuidString }
        for ausgabe in erwarteteReihenfolge.reversed() {
            _ = try await speicher.speichern(ausgabe, heute: tag)
        }

        let aufsteigend = try await speicher.suchen(AusgabenFilter(), sortierung: .betragAufsteigend)
        #expect(aufsteigend.map(\.metadaten.id) == erwarteteReihenfolge.map(\.metadaten.id))

        let absteigend = try await speicher.suchen(AusgabenFilter(), sortierung: .betragAbsteigend)
        #expect(absteigend.map(\.metadaten.id) == erwarteteReihenfolge.map(\.metadaten.id))
    }

    @Test("limit liefert bei Gleichständen über wiederholte Aufrufe dieselbe begrenzte Menge")
    func testLimitMitGleichstaendenIstDeterministisch() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        var gespeichert: [Ausgabe] = []
        for _ in 0..<5 {
            gespeichert.append(try await speicher.speichern(ausgabe(datum: tag, heute: tag), heute: tag))
        }
        let erwarteteKopfmenge =
            gespeichert
            .sorted { $0.metadaten.id.uuidString < $1.metadaten.id.uuidString }
            .prefix(3)
            .map(\.metadaten.id)

        let ersterAufruf = try await speicher.suchen(AusgabenFilter(), sortierung: .datumAbsteigend, limit: 3)
        let zweiterAufruf = try await speicher.suchen(AusgabenFilter(), sortierung: .datumAbsteigend, limit: 3)

        #expect(ersterAufruf.map(\.metadaten.id) == Array(erwarteteKopfmenge))
        #expect(zweiterAufruf.map(\.metadaten.id) == Array(erwarteteKopfmenge))
    }

    // MARK: - Existenzprüfung (F-20, Opus-Review-Befund N-1/I-1, P9-Nachbesserung Runde 2)

    @Test("gibtEsAktiveAusgabe liefert false für einen völlig leeren Bestand")
    func testGibtEsAktiveAusgabeBeiLeeremBestand() async throws {
        let speicher = SpeicherFake()
        #expect(try await speicher.gibtEsAktiveAusgabe() == false)
    }

    @Test(
        "gibtEsAktiveAusgabe liefert true, sobald mindestens eine aktive Ausgabe existiert, auch außerhalb jedes Filters"
    )
    func testGibtEsAktiveAusgabeBeiAktiverAusgabe() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        _ = try await speicher.speichern(
            ausgabe(datum: try Kalendertag(jahr: 2020, monat: 1, tag: 1), heute: tag), heute: tag)

        #expect(try await speicher.gibtEsAktiveAusgabe() == true)
    }

    @Test("gibtEsAktiveAusgabe ignoriert Papierkorb-Einträge – ein Bestand ausschließlich im Papierkorb liefert false")
    func testGibtEsAktiveAusgabeIgnoriertPapierkorb() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        _ = try await speicher.speichern(ausgabe(datum: tag, heute: tag, geloeschtAm: tag), heute: tag)

        #expect(try await speicher.gibtEsAktiveAusgabe() == false)
    }

    // MARK: - ausgabenOhneReihenfolge (Schritt-11-K14-Gegenmaßnahme, D-1 bis D-7)
    //
    // Dieselbe vollständige Filtersemantik wie `suchen(...)` (alle acht `AusgabenFilter`-Felder), aber
    // ohne zugesicherte Reihenfolge – geprüft als ID-Menge, nie als Reihenfolge.

    @Test("D-1: ausgabenOhneReihenfolge filtert nach Zeitraum")
    func testOhneReihenfolgeFiltertNachZeitraum() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        let imJanuar = try ausgabe(datum: try Kalendertag(jahr: 2026, monat: 1, tag: 15), heute: tag)
        let imAugust = try ausgabe(datum: tag, heute: tag)
        _ = try await speicher.speichern(imJanuar, heute: tag)
        _ = try await speicher.speichern(imAugust, heute: tag)

        let zeitraum = try Kalenderzeitraum(
            start: try Kalendertag(jahr: 2026, monat: 8, tag: 1),
            ende: try Kalendertag(jahr: 2026, monat: 8, tag: 31)
        )
        let treffer = try await speicher.ausgabenOhneReihenfolge(AusgabenFilter(zeitraum: zeitraum))
        #expect(Set(treffer.map(\.metadaten.id)) == [imAugust.metadaten.id])
    }

    @Test("D-1: ausgabenOhneReihenfolge filtert nach Kategorie")
    func testOhneReihenfolgeFiltertNachKategorie() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        let gesuchteKategorie = UUID()
        let treffer1 = try ausgabe(datum: tag, heute: tag, kategorieID: gesuchteKategorie)
        let keinTreffer = try ausgabe(datum: tag, heute: tag)
        _ = try await speicher.speichern(treffer1, heute: tag)
        _ = try await speicher.speichern(keinTreffer, heute: tag)

        let ergebnis = try await speicher.ausgabenOhneReihenfolge(AusgabenFilter(kategorieID: gesuchteKategorie))
        #expect(Set(ergebnis.map(\.metadaten.id)) == [treffer1.metadaten.id])
    }

    @Test("D-1: ausgabenOhneReihenfolge filtert nach Unterkategorie")
    func testOhneReihenfolgeFiltertNachUnterkategorie() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        let gesuchteUnterkategorie = UUID()
        let treffer = try ausgabe(datum: tag, heute: tag, unterkategorieID: gesuchteUnterkategorie)
        let keinTreffer = try ausgabe(datum: tag, heute: tag)
        _ = try await speicher.speichern(treffer, heute: tag)
        _ = try await speicher.speichern(keinTreffer, heute: tag)

        let ergebnis = try await speicher.ausgabenOhneReihenfolge(
            AusgabenFilter(unterkategorieID: gesuchteUnterkategorie))
        #expect(Set(ergebnis.map(\.metadaten.id)) == [treffer.metadaten.id])
    }

    @Test("D-1: ausgabenOhneReihenfolge filtert nach Händler")
    func testOhneReihenfolgeFiltertNachHaendler() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        let gesuchterHaendler = UUID()
        let treffer = try ausgabe(datum: tag, heute: tag, haendlerID: gesuchterHaendler)
        let keinTreffer = try ausgabe(datum: tag, heute: tag)
        _ = try await speicher.speichern(treffer, heute: tag)
        _ = try await speicher.speichern(keinTreffer, heute: tag)

        let ergebnis = try await speicher.ausgabenOhneReihenfolge(AusgabenFilter(haendlerID: gesuchterHaendler))
        #expect(Set(ergebnis.map(\.metadaten.id)) == [treffer.metadaten.id])
    }

    @Test("D-1: ausgabenOhneReihenfolge filtert nach Zahlungsquelle")
    func testOhneReihenfolgeFiltertNachZahlungsquelle() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        let gesuchteZahlungsquelle = UUID()
        let treffer = try ausgabe(datum: tag, heute: tag, zahlungsquelleID: gesuchteZahlungsquelle)
        let keinTreffer = try ausgabe(datum: tag, heute: tag)
        _ = try await speicher.speichern(treffer, heute: tag)
        _ = try await speicher.speichern(keinTreffer, heute: tag)

        let ergebnis = try await speicher.ausgabenOhneReihenfolge(
            AusgabenFilter(zahlungsquelleID: gesuchteZahlungsquelle))
        #expect(Set(ergebnis.map(\.metadaten.id)) == [treffer.metadaten.id])
    }

    @Test("D-1: ausgabenOhneReihenfolge filtert nach Herkunft")
    func testOhneReihenfolgeFiltertNachHerkunft() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        let manuell = try ausgabe(datum: tag, heute: tag, herkunft: .manuell)
        let wiederkehrend = try ausgabe(datum: tag, heute: tag, herkunft: .wiederkehrend)
        _ = try await speicher.speichern(manuell, heute: tag)
        _ = try await speicher.speichern(wiederkehrend, heute: tag)

        let ergebnis = try await speicher.ausgabenOhneReihenfolge(AusgabenFilter(herkunft: .wiederkehrend))
        #expect(Set(ergebnis.map(\.metadaten.id)) == [wiederkehrend.metadaten.id])
    }

    @Test("D-1: ausgabenOhneReihenfolge findet Volltext-Treffer in Notiz und Händlername")
    func testOhneReihenfolgeFiltertNachVolltext() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        let haendler = try await speicher.speichern(
            Haendler(metadaten: try testMetadaten(), anzeigename: "Edeka Müller"),
            heute: tag
        )
        let perNotiz = try ausgabe(datum: tag, heute: tag, notiz: "Wocheneinkauf im Supermarkt")
        let perHaendler = try ausgabe(datum: tag, heute: tag, haendlerID: haendler.metadaten.id)
        let keinTreffer = try ausgabe(datum: tag, heute: tag, notiz: "Tanken")
        _ = try await speicher.speichern(perNotiz, heute: tag)
        _ = try await speicher.speichern(perHaendler, heute: tag)
        _ = try await speicher.speichern(keinTreffer, heute: tag)

        let notizTreffer = try await speicher.ausgabenOhneReihenfolge(AusgabenFilter(volltext: "supermarkt"))
        #expect(Set(notizTreffer.map(\.metadaten.id)) == [perNotiz.metadaten.id])

        let haendlerTreffer = try await speicher.ausgabenOhneReihenfolge(AusgabenFilter(volltext: "edeka"))
        #expect(Set(haendlerTreffer.map(\.metadaten.id)) == [perHaendler.metadaten.id])
    }

    @Test("D-2: ausgabenOhneReihenfolge kombiniert mehrere Filterfelder")
    func testOhneReihenfolgeKombiniertMehrereFilterfelder() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        let gesuchteKategorie = UUID()
        let gesuchterHaendler = UUID()
        let treffer = try ausgabe(
            datum: tag, heute: tag, kategorieID: gesuchteKategorie, haendlerID: gesuchterHaendler)
        let nurKategorie = try ausgabe(datum: tag, heute: tag, kategorieID: gesuchteKategorie)
        let nurHaendler = try ausgabe(datum: tag, heute: tag, haendlerID: gesuchterHaendler)
        _ = try await speicher.speichern(treffer, heute: tag)
        _ = try await speicher.speichern(nurKategorie, heute: tag)
        _ = try await speicher.speichern(nurHaendler, heute: tag)

        var filter = AusgabenFilter()
        filter.kategorieID = gesuchteKategorie
        filter.haendlerID = gesuchterHaendler
        let ergebnis = try await speicher.ausgabenOhneReihenfolge(filter)
        #expect(Set(ergebnis.map(\.metadaten.id)) == [treffer.metadaten.id])
    }

    @Test("D-3: ausgabenOhneReihenfolge respektiert nurPapierkorb in beiden Richtungen")
    func testOhneReihenfolgeRespektiertNurPapierkorb() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        let aktiv = try ausgabe(datum: tag, heute: tag)
        let imPapierkorb = try ausgabe(datum: tag, heute: tag, geloeschtAm: tag)
        _ = try await speicher.speichern(aktiv, heute: tag)
        _ = try await speicher.speichern(imPapierkorb, heute: tag)

        let standard = try await speicher.ausgabenOhneReihenfolge(AusgabenFilter())
        #expect(Set(standard.map(\.metadaten.id)) == [aktiv.metadaten.id])

        let papierkorb = try await speicher.ausgabenOhneReihenfolge(AusgabenFilter(nurPapierkorb: true))
        #expect(Set(papierkorb.map(\.metadaten.id)) == [imPapierkorb.metadaten.id])
    }

    @Test(
        "D-4: ausgabenOhneReihenfolge mit ausschließlich Leerzeichen als Volltext liefert dasselbe Ergebnis wie ohne Volltextfilter"
    )
    func testOhneReihenfolgeMitNurLeerzeichenVolltextLiefertUngefiltert() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        let erste = try ausgabe(datum: tag, heute: tag, notiz: "Wocheneinkauf")
        let zweite = try ausgabe(datum: tag, heute: tag, notiz: "Tanken")
        _ = try await speicher.speichern(erste, heute: tag)
        _ = try await speicher.speichern(zweite, heute: tag)

        let ohneFilter = try await speicher.ausgabenOhneReihenfolge(AusgabenFilter())
        let mitWhitespace = try await speicher.ausgabenOhneReihenfolge(AusgabenFilter(volltext: "   "))
        #expect(Set(mitWhitespace.map(\.metadaten.id)) == Set(ohneFilter.map(\.metadaten.id)))
    }

    @Test("D-5: ausgabenOhneReihenfolge liefert ein leeres Ergebnis für einen leeren Bestand")
    func testOhneReihenfolgeLeererBestand() async throws {
        let speicher = SpeicherFake()
        let ergebnis = try await speicher.ausgabenOhneReihenfolge(AusgabenFilter())
        #expect(ergebnis.isEmpty)
    }

    @Test("D-5: ausgabenOhneReihenfolge liefert ein leeres Ergebnis, wenn kein Datensatz auf den Filter passt")
    func testOhneReihenfolgeLeeresErgebnis() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        _ = try await speicher.speichern(ausgabe(datum: tag, heute: tag), heute: tag)

        let ergebnis = try await speicher.ausgabenOhneReihenfolge(AusgabenFilter(haendlerID: UUID()))
        #expect(ergebnis.isEmpty)
    }

    @Test("D-6: Die Gesamtsumme des neuen Pfads entspricht der Gesamtsumme von suchen(...)")
    func testOhneReihenfolgeGesamtsummeEntsprichtSuchen() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        for cent: Int64 in [500, 999, 1_234, 42] {
            _ = try await speicher.speichern(ausgabe(betrag: cent, datum: tag, heute: tag), heute: tag)
        }

        let ueberSuchen = try await speicher.suchen(AusgabenFilter())
        let ueberNeuenPfad = try await speicher.ausgabenOhneReihenfolge(AusgabenFilter())

        let summeSuchen = ueberSuchen.reduce(Int64(0)) { $0 + $1.betrag.cent }
        let summeNeuerPfad = ueberNeuenPfad.reduce(Int64(0)) { $0 + $1.betrag.cent }
        #expect(summeNeuerPfad == summeSuchen)
        #expect(Set(ueberNeuenPfad.map(\.metadaten.id)) == Set(ueberSuchen.map(\.metadaten.id)))
    }

    @Test("D-7: ausgabenOhneReihenfolge liefert für den Fake bewusst eine andere Reihenfolge als .datumAbsteigend")
    func testOhneReihenfolgeFakeWeichtVonDatumAbsteigendAb() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        // Feste UUIDs statt zufälliger: `spaet` erhält bewusst die lexikografisch **größere** ID,
        // `frueh` die kleinere – `.datumAbsteigend` und die aufsteigende ID-Sortierung des Fakes
        // liefern dadurch garantiert die exakt entgegengesetzte Reihenfolge, nicht nur zufällig meist.
        let frueh = try ausgabeMitID(
            feststehendeID("00000000-0000-0000-0000-0000000000A1"),
            datum: try Kalendertag(jahr: 2026, monat: 1, tag: 1), heute: tag
        )
        let spaet = try ausgabeMitID(feststehendeID("00000000-0000-0000-0000-0000000000A2"), datum: tag, heute: tag)
        _ = try await speicher.speichern(frueh, heute: tag)
        _ = try await speicher.speichern(spaet, heute: tag)

        let sortiert = try await speicher.suchen(AusgabenFilter(), sortierung: .datumAbsteigend)
        #expect(sortiert.map(\.metadaten.id) == [spaet.metadaten.id, frueh.metadaten.id])

        let unsortiert = try await speicher.ausgabenOhneReihenfolge(AusgabenFilter())
        #expect(unsortiert.map(\.metadaten.id) == [frueh.metadaten.id, spaet.metadaten.id])
        #expect(unsortiert.map(\.metadaten.id) != sortiert.map(\.metadaten.id))
    }

    private func feststehendeID(_ zeichenkette: String) -> UUID {
        UUID(uuidString: zeichenkette) ?? UUID()
    }

    private func ausgabeMitID(_ id: UUID, betrag cent: Int64 = 100, datum: Kalendertag, heute: Kalendertag) throws
        -> Ausgabe
    {
        try Ausgabe(
            metadaten: try EntitaetsMetadaten(
                id: id, erstelltAm: heute, geaendertAm: heute,
                aenderungskennung: Aenderungskennung(revision: 1, geraeteID: UUID())
            ),
            betrag: try Geldbetrag(cent: cent),
            datum: datum,
            heute: heute,
            kategorieID: UUID()
        )
    }
}
