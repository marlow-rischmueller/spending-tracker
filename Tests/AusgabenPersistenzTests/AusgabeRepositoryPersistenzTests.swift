import AusgabenDomain
import AusgabenPersistenz
import Foundation
import Testing

@Suite("AusgabeRepository – Persistenz")
struct AusgabeRepositoryPersistenzTests {
    private func heute() throws -> Kalendertag { try Kalendertag(jahr: 2026, monat: 8, tag: 13) }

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
            metadaten: try testMetadaten(tag: heute),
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
        let speicher = try neuerSpeicher()
        let repo: any AusgabeRepository = speicher
        let tag = try heute()
        let angelegt = try await repo.speichern(ausgabe(datum: tag, heute: tag), heute: tag)
        #expect(angelegt.metadaten.aenderungskennung.revision == 1)

        let geaendert = try Ausgabe(
            metadaten: angelegt.metadaten,
            betrag: try Geldbetrag(cent: 999),
            datum: angelegt.datum,
            heute: tag,
            kategorieID: angelegt.kategorieID
        )
        let aktualisiert = try await repo.speichern(geaendert, heute: tag)
        #expect(aktualisiert.metadaten.aenderungskennung.revision == 2)
        #expect(aktualisiert.betrag.cent == 999)
    }

    // MARK: - Filter

    @Test("suchen filtert nach Zeitraum, Kategorie, Unterkategorie, Händler, Zahlungsquelle und Herkunft")
    func testFilterFelder() async throws {
        let speicher = try neuerSpeicher()
        let ausgabeRepo: any AusgabeRepository = speicher
        let tag = try heute()
        let kategorieA = UUID()
        let kategorieB = UUID()
        let unterkategorie = UUID()
        let haendler = UUID()
        let zahlungsquelle = UUID()

        let treffer = try await ausgabeRepo.speichern(
            ausgabe(
                datum: tag,
                heute: tag,
                kategorieID: kategorieA,
                unterkategorieID: unterkategorie,
                haendlerID: haendler,
                zahlungsquelleID: zahlungsquelle,
                herkunft: .wiederkehrend
            ),
            heute: tag
        )
        try await ausgabeRepo.speichern(
            ausgabe(datum: tag.plus(tage: -1), heute: tag, kategorieID: kategorieB),
            heute: tag
        )

        var filter = AusgabenFilter()
        filter.kategorieID = kategorieA
        var ergebnis = try await ausgabeRepo.suchen(filter)
        #expect(ergebnis.map(\.metadaten.id) == [treffer.metadaten.id])

        filter = AusgabenFilter()
        filter.unterkategorieID = unterkategorie
        ergebnis = try await ausgabeRepo.suchen(filter)
        #expect(ergebnis.map(\.metadaten.id) == [treffer.metadaten.id])

        filter = AusgabenFilter()
        filter.haendlerID = haendler
        ergebnis = try await ausgabeRepo.suchen(filter)
        #expect(ergebnis.map(\.metadaten.id) == [treffer.metadaten.id])

        filter = AusgabenFilter()
        filter.zahlungsquelleID = zahlungsquelle
        ergebnis = try await ausgabeRepo.suchen(filter)
        #expect(ergebnis.map(\.metadaten.id) == [treffer.metadaten.id])

        filter = AusgabenFilter()
        filter.herkunft = .wiederkehrend
        ergebnis = try await ausgabeRepo.suchen(filter)
        #expect(ergebnis.map(\.metadaten.id) == [treffer.metadaten.id])

        filter = AusgabenFilter()
        filter.zeitraum = try Kalenderzeitraum(start: tag, ende: tag)
        ergebnis = try await ausgabeRepo.suchen(filter)
        #expect(ergebnis.map(\.metadaten.id) == [treffer.metadaten.id])
    }

    @Test("Volltextsuche findet Treffer sowohl in der Notiz als auch im referenzierten Händlernamen")
    func testVolltextsuche() async throws {
        let speicher = try neuerSpeicher()
        let ausgabeRepo: any AusgabeRepository = speicher
        let haendlerRepo: any HaendlerRepository = speicher
        let tag = try heute()

        let edeka = try await haendlerRepo.speichern(
            Haendler(metadaten: try testMetadaten(tag: tag), anzeigename: "Edeka"),
            heute: tag
        )
        let perNotiz = try await ausgabeRepo.speichern(
            ausgabe(datum: tag, heute: tag, notiz: "Wocheneinkauf Getränke"),
            heute: tag
        )
        let perHaendler = try await ausgabeRepo.speichern(
            ausgabe(datum: tag, heute: tag, haendlerID: edeka.metadaten.id),
            heute: tag
        )
        try await ausgabeRepo.speichern(ausgabe(datum: tag, heute: tag, notiz: "unbeteiligt"), heute: tag)

        var filter = AusgabenFilter()
        filter.volltext = "getränke"
        let notizTreffer = try await ausgabeRepo.suchen(filter)
        #expect(notizTreffer.map(\.metadaten.id) == [perNotiz.metadaten.id])

        filter = AusgabenFilter()
        filter.volltext = "EDEKA"
        let haendlerTreffer = try await ausgabeRepo.suchen(filter)
        #expect(haendlerTreffer.map(\.metadaten.id) == [perHaendler.metadaten.id])
    }

    @Test("Der Papierkorb ist standardmäßig ausgeblendet; nurPapierkorb liefert ausschließlich gelöschte")
    func testPapierkorbFilter() async throws {
        let speicher = try neuerSpeicher()
        let repo: any AusgabeRepository = speicher
        let tag = try heute()
        let aktive = try await repo.speichern(ausgabe(datum: tag, heute: tag), heute: tag)
        let geloeschte = try await repo.speichern(
            ausgabe(datum: tag, heute: tag).geloescht(am: tag),
            heute: tag
        )

        let standard = try await repo.suchen(AusgabenFilter())
        #expect(standard.map(\.metadaten.id) == [aktive.metadaten.id])

        var papierkorbFilter = AusgabenFilter()
        papierkorbFilter.nurPapierkorb = true
        let papierkorb = try await repo.suchen(papierkorbFilter)
        #expect(papierkorb.map(\.metadaten.id) == [geloeschte.metadaten.id])
    }

    // MARK: - Sortierung inkl. Tie-Break

    @Test("Sortierung nach Datum sortiert korrekt und bricht Gleichstand stabil über die ID")
    func testSortierungDatumMitTieBreak() async throws {
        let speicher = try neuerSpeicher()
        let repo: any AusgabeRepository = speicher
        let tag = try heute()

        let a = try await repo.speichern(ausgabe(datum: tag, heute: tag), heute: tag)
        let b = try await repo.speichern(ausgabe(datum: tag, heute: tag), heute: tag)
        let frueher = try await repo.speichern(ausgabe(datum: tag.plus(tage: -1), heute: tag), heute: tag)

        let erwarteteReihenfolgeGleichstand = [a, b].sorted { $0.metadaten.id.uuidString < $1.metadaten.id.uuidString }

        let absteigend = try await repo.suchen(AusgabenFilter(), sortierung: .datumAbsteigend)
        #expect(
            absteigend.map(\.metadaten.id) == erwarteteReihenfolgeGleichstand.map(\.metadaten.id) + [
                frueher.metadaten.id
            ])

        let aufsteigend = try await repo.suchen(AusgabenFilter(), sortierung: .datumAufsteigend)
        #expect(
            aufsteigend.map(\.metadaten.id) == [frueher.metadaten.id]
                + erwarteteReihenfolgeGleichstand.map(\.metadaten.id))
    }

    @Test("Sortierung nach Betrag sortiert korrekt und bricht Gleichstand stabil über die ID")
    func testSortierungBetragMitTieBreak() async throws {
        let speicher = try neuerSpeicher()
        let repo: any AusgabeRepository = speicher
        let tag = try heute()

        let a = try await repo.speichern(ausgabe(betrag: 500, datum: tag, heute: tag), heute: tag)
        let b = try await repo.speichern(ausgabe(betrag: 500, datum: tag, heute: tag), heute: tag)
        let teurer = try await repo.speichern(ausgabe(betrag: 999, datum: tag, heute: tag), heute: tag)

        let erwarteteReihenfolgeGleichstand = [a, b].sorted { $0.metadaten.id.uuidString < $1.metadaten.id.uuidString }

        let absteigend = try await repo.suchen(AusgabenFilter(), sortierung: .betragAbsteigend)
        #expect(
            absteigend.map(\.metadaten.id) == [teurer.metadaten.id]
                + erwarteteReihenfolgeGleichstand.map(\.metadaten.id)
        )

        let aufsteigend = try await repo.suchen(AusgabenFilter(), sortierung: .betragAufsteigend)
        #expect(
            aufsteigend.map(\.metadaten.id) == erwarteteReihenfolgeGleichstand.map(\.metadaten.id) + [
                teurer.metadaten.id
            ]
        )
    }

    // MARK: - P9, Entscheidung 13: Zeitraum-SQL-Prädikat – Regressionstest
    //
    // In der P9-Akzeptanzmatrix Abschnitt 8 (Ebene 2) verpflichtend vorgesehen, aber zunächst
    // versäumt: ein Beweis, dass `suchen(...)` mit dem seit Entscheidung 13 auf SQL-Ebene formulierten
    // Zeitraum-Prädikat exakt dieselbe Reihenfolge liefert wie eine unabhängig berechnete
    // Referenzmenge – nicht nur „stimmt mit der eigenen Produktivsortierung überein“, sondern gegen
    // eine im Test selbst aus dem ungekürzten Bestand gefilterte und nach dem dokumentierten
    // UUID-Tie-Break sortierte Menge.

    @Test(
        "Zeitraum-SQL-Prädikat liefert dieselbe Reihenfolge wie eine unabhängig in Swift gefilterte/sortierte Referenzmenge"
    )
    func testZeitraumPraedikatGegenUnabhaengigeReferenzmenge() async throws {
        let speicher = try neuerSpeicher()
        let repo: any AusgabeRepository = speicher
        let heute = try heute()

        let zeitraum = try Kalenderzeitraum(start: heute.plus(tage: -6), ende: heute.plus(tage: -2))

        // Vor dem Zeitraum.
        let vor1 = try await repo.speichern(ausgabe(datum: heute.plus(tage: -10), heute: heute), heute: heute)
        let vor2 = try await repo.speichern(ausgabe(datum: heute.plus(tage: -8), heute: heute), heute: heute)
        // Innerhalb des Zeitraums, zwei Zeilen mit identischem Datum (Gleichstand im Sortierschlüssel).
        let tieA = try await repo.speichern(ausgabe(datum: heute.plus(tage: -5), heute: heute), heute: heute)
        let tieB = try await repo.speichern(ausgabe(datum: heute.plus(tage: -5), heute: heute), heute: heute)
        // Innerhalb des Zeitraums, eigenständiges Datum.
        let einzeln = try await repo.speichern(ausgabe(datum: heute.plus(tage: -3), heute: heute), heute: heute)
        // Nach dem Zeitraum (weiterhin nicht in der Zukunft, F-02).
        let nach1 = try await repo.speichern(ausgabe(datum: heute.plus(tage: -1), heute: heute), heute: heute)
        let nach2 = try await repo.speichern(ausgabe(datum: heute, heute: heute), heute: heute)

        // Papierkorb-Zweig: dieselbe Vor-/Innerhalb-/Nach-Struktur, diesmal mit `geloeschtAm` gesetzt,
        // wieder mit einem Gleichstand innerhalb des Zeitraums.
        let geloeschtVor = try await repo.speichern(
            ausgabe(datum: heute.plus(tage: -9), heute: heute, geloeschtAm: heute), heute: heute)
        let geloeschtTieA = try await repo.speichern(
            ausgabe(datum: heute.plus(tage: -4), heute: heute, geloeschtAm: heute), heute: heute)
        let geloeschtTieB = try await repo.speichern(
            ausgabe(datum: heute.plus(tage: -4), heute: heute, geloeschtAm: heute), heute: heute)
        let geloeschtNach = try await repo.speichern(
            ausgabe(datum: heute.plus(tage: -1), heute: heute, geloeschtAm: heute), heute: heute)

        // Referenzmengen: ungekürzter Bestand, unabhängig vom Produktivcode in Swift zuerst nach
        // Papierkorb-Status, dann nach Zeitraum gefiltert und nach dem in `AusgabenSortierung`
        // dokumentierten Vertrag sortiert (primär absteigend nach Datum, bei Gleichstand aufsteigend
        // nach `id.uuidString`).
        let vollstaendigerBestand = [
            vor1, vor2, tieA, tieB, einzeln, nach1, nach2,
            geloeschtVor, geloeschtTieA, geloeschtTieB, geloeschtNach,
        ]

        func referenzmenge(nurPapierkorb: Bool) -> [Ausgabe] {
            vollstaendigerBestand
                .filter { ($0.geloeschtAm != nil) == nurPapierkorb }
                .filter { zeitraum.enthaelt($0.datum) }
                .sorted {
                    $0.datum != $1.datum
                        ? $0.datum > $1.datum : $0.metadaten.id.uuidString < $1.metadaten.id.uuidString
                }
        }

        let erwartetAktiv = referenzmenge(nurPapierkorb: false)
        let erwartetPapierkorb = referenzmenge(nurPapierkorb: true)

        // Absicherung gegen einen vakuosen Testerfolg: Beide Referenzmengen müssen tatsächlich exakt
        // die dafür vorgesehenen Zeilen enthalten (weder mehr noch weniger), bevor sie als Erwartung
        // für den Produktivpfad dienen.
        #expect(Set(erwartetAktiv.map(\.metadaten.id)) == Set([tieA, tieB, einzeln].map(\.metadaten.id)))
        #expect(
            Set(erwartetPapierkorb.map(\.metadaten.id)) == Set([geloeschtTieA, geloeschtTieB].map(\.metadaten.id)))

        // Tatsächliche Abfragen: heutiger Produktivpfad mit Zeitraum als SQL-Prädikat, je einmal für
        // den aktiven und einmal für den Papierkorb-Zweig.
        let tatsaechlichAktiv = try await repo.suchen(AusgabenFilter(zeitraum: zeitraum), sortierung: .datumAbsteigend)
        #expect(tatsaechlichAktiv.map(\.metadaten.id) == erwartetAktiv.map(\.metadaten.id))

        let tatsaechlichPapierkorb = try await repo.suchen(
            AusgabenFilter(zeitraum: zeitraum, nurPapierkorb: true), sortierung: .datumAbsteigend)
        #expect(tatsaechlichPapierkorb.map(\.metadaten.id) == erwartetPapierkorb.map(\.metadaten.id))
    }

    // MARK: - P9, Entscheidung 16: Sortier-Vorextraktion – Regressionstests
    //
    // Übernommen aus dem isolierten Prototyp (`docs/reviews/p9-k14-variante-e-befund.md`), jetzt
    // gegen den echten `AusgabeRepository`-Aufruf statt gegen eine isolierte Kopie der Sortierfunktion.
    // Erwartete Reihenfolge manuell anhand des dokumentierten UUID-Tie-Breaks vorausberechnet, nicht
    // nur gegen die vorherige Implementierung verglichen.

    private func feststehendeID(_ zeichenkette: String) -> UUID {
        UUID(uuidString: zeichenkette) ?? UUID()
    }

    private func ausgabeMitID(_ id: UUID, betrag cent: Int64 = 100, datum: Kalendertag, heute: Kalendertag) throws
        -> Ausgabe
    {
        try Ausgabe(
            metadaten: try testMetadaten(id: id, tag: heute),
            betrag: try Geldbetrag(cent: cent),
            datum: datum,
            heute: heute,
            kategorieID: UUID()
        )
    }

    @Test("P9/Entscheidung 16: datumAbsteigend – Tie-Break exakt gegen vorausberechnete Reihenfolge")
    func testEntscheidung16DatumAbsteigend() async throws {
        let speicher = try neuerSpeicher()
        let repo: any AusgabeRepository = speicher
        let tag = try heute()
        let spaet = tag
        let frueh = tag.plus(tage: -1)
        let tieNiedrig = feststehendeID("00000000-0000-0000-0000-0000000000E1")
        let tieHoch = feststehendeID("00000000-0000-0000-0000-0000000000E2")
        let einzelnFrueh = feststehendeID("00000000-0000-0000-0000-0000000000E3")

        try await repo.speichern(ausgabeMitID(tieHoch, datum: spaet, heute: tag), heute: tag)
        try await repo.speichern(ausgabeMitID(einzelnFrueh, datum: frueh, heute: tag), heute: tag)
        try await repo.speichern(ausgabeMitID(tieNiedrig, datum: spaet, heute: tag), heute: tag)

        let ergebnis = try await repo.suchen(AusgabenFilter(), sortierung: .datumAbsteigend)
        #expect(ergebnis.map(\.metadaten.id) == [tieNiedrig, tieHoch, einzelnFrueh])
    }

    @Test("P9/Entscheidung 16: datumAufsteigend – Tie-Break exakt gegen vorausberechnete Reihenfolge")
    func testEntscheidung16DatumAufsteigend() async throws {
        let speicher = try neuerSpeicher()
        let repo: any AusgabeRepository = speicher
        let tag = try heute()
        let spaet = tag
        let frueh = tag.plus(tage: -1)
        let tieNiedrig = feststehendeID("00000000-0000-0000-0000-0000000000E1")
        let tieHoch = feststehendeID("00000000-0000-0000-0000-0000000000E2")
        let einzelnFrueh = feststehendeID("00000000-0000-0000-0000-0000000000E3")

        try await repo.speichern(ausgabeMitID(tieHoch, datum: spaet, heute: tag), heute: tag)
        try await repo.speichern(ausgabeMitID(einzelnFrueh, datum: frueh, heute: tag), heute: tag)
        try await repo.speichern(ausgabeMitID(tieNiedrig, datum: spaet, heute: tag), heute: tag)

        let ergebnis = try await repo.suchen(AusgabenFilter(), sortierung: .datumAufsteigend)
        #expect(ergebnis.map(\.metadaten.id) == [einzelnFrueh, tieNiedrig, tieHoch])
    }

    @Test("P9/Entscheidung 16: betragAbsteigend – Tie-Break exakt gegen vorausberechnete Reihenfolge")
    func testEntscheidung16BetragAbsteigend() async throws {
        let speicher = try neuerSpeicher()
        let repo: any AusgabeRepository = speicher
        let tag = try heute()
        let tieNiedrig = feststehendeID("00000000-0000-0000-0000-0000000000F1")
        let tieHoch = feststehendeID("00000000-0000-0000-0000-0000000000F2")
        let einzelnHoeher = feststehendeID("00000000-0000-0000-0000-0000000000F3")

        try await repo.speichern(ausgabeMitID(tieHoch, betrag: 500, datum: tag, heute: tag), heute: tag)
        try await repo.speichern(ausgabeMitID(einzelnHoeher, betrag: 900, datum: tag, heute: tag), heute: tag)
        try await repo.speichern(ausgabeMitID(tieNiedrig, betrag: 500, datum: tag, heute: tag), heute: tag)

        let ergebnis = try await repo.suchen(AusgabenFilter(), sortierung: .betragAbsteigend)
        #expect(ergebnis.map(\.metadaten.id) == [einzelnHoeher, tieNiedrig, tieHoch])
    }

    @Test("P9/Entscheidung 16: betragAufsteigend – Tie-Break exakt gegen vorausberechnete Reihenfolge")
    func testEntscheidung16BetragAufsteigend() async throws {
        let speicher = try neuerSpeicher()
        let repo: any AusgabeRepository = speicher
        let tag = try heute()
        let tieNiedrig = feststehendeID("00000000-0000-0000-0000-0000000000F1")
        let tieHoch = feststehendeID("00000000-0000-0000-0000-0000000000F2")
        let einzelnHoeher = feststehendeID("00000000-0000-0000-0000-0000000000F3")

        try await repo.speichern(ausgabeMitID(tieHoch, betrag: 500, datum: tag, heute: tag), heute: tag)
        try await repo.speichern(ausgabeMitID(einzelnHoeher, betrag: 900, datum: tag, heute: tag), heute: tag)
        try await repo.speichern(ausgabeMitID(tieNiedrig, betrag: 500, datum: tag, heute: tag), heute: tag)

        let ergebnis = try await repo.suchen(AusgabenFilter(), sortierung: .betragAufsteigend)
        #expect(ergebnis.map(\.metadaten.id) == [tieNiedrig, tieHoch, einzelnHoeher])
    }

    @Test("P9/Entscheidung 16: limit schneidet exakt gleich mitten durch eine Tie-Gruppe")
    func testEntscheidung16LimitAnTieGrenze() async throws {
        let speicher = try neuerSpeicher()
        let repo: any AusgabeRepository = speicher
        let tag = try heute()
        let spaet = tag
        let frueh = tag.plus(tage: -1)
        let tie1 = feststehendeID("00000000-0000-0000-0000-0000000000A1")
        let tie2 = feststehendeID("00000000-0000-0000-0000-0000000000A2")
        let tie3 = feststehendeID("00000000-0000-0000-0000-0000000000A3")
        let einzeln = feststehendeID("00000000-0000-0000-0000-0000000000A4")

        try await repo.speichern(ausgabeMitID(tie3, datum: spaet, heute: tag), heute: tag)
        try await repo.speichern(ausgabeMitID(tie1, datum: spaet, heute: tag), heute: tag)
        try await repo.speichern(ausgabeMitID(einzeln, datum: frueh, heute: tag), heute: tag)
        try await repo.speichern(ausgabeMitID(tie2, datum: spaet, heute: tag), heute: tag)

        // Vollständige Reihenfolge wäre [tie1, tie2, tie3, einzeln]; limit: 2 muss exakt die beiden
        // lexikografisch kleinsten Gewinner der Tie-Gruppe liefern, in derselben Reihenfolge.
        let ergebnis = try await repo.suchen(AusgabenFilter(), sortierung: .datumAbsteigend, limit: 2)
        #expect(ergebnis.map(\.metadaten.id) == [tie1, tie2])
    }

    // MARK: - limit-Vertrag

    @Test("Ein negatives limit wirft AusgabenSuchfehler.ungueltigesLimit")
    func testLimitNegativWirft() async throws {
        let speicher = try neuerSpeicher()
        let repo: any AusgabeRepository = speicher
        await #expect(throws: AusgabenSuchfehler.ungueltigesLimit(-1)) {
            try await repo.suchen(AusgabenFilter(), sortierung: .datumAbsteigend, limit: -1)
        }
    }

    @Test("limit == 0 liefert ein leeres Ergebnis statt eines Fehlers")
    func testLimitNullLiefertLeer() async throws {
        let speicher = try neuerSpeicher()
        let repo: any AusgabeRepository = speicher
        let tag = try heute()
        try await repo.speichern(ausgabe(datum: tag, heute: tag), heute: tag)

        let ergebnis = try await repo.suchen(AusgabenFilter(), sortierung: .datumAbsteigend, limit: 0)
        #expect(ergebnis.isEmpty)
    }

    @Test("limit begrenzt die Ergebnismenge stabil über wiederholte Aufrufe bei Gleichständen")
    func testLimitStabilBeiGleichstand() async throws {
        let speicher = try neuerSpeicher()
        let repo: any AusgabeRepository = speicher
        let tag = try heute()
        for _ in 0..<5 {
            try await repo.speichern(ausgabe(datum: tag, heute: tag), heute: tag)
        }

        let erstesErgebnis = try await repo.suchen(AusgabenFilter(), sortierung: .datumAbsteigend, limit: 3)
        let zweitesErgebnis = try await repo.suchen(AusgabenFilter(), sortierung: .datumAbsteigend, limit: 3)
        #expect(erstesErgebnis.count == 3)
        #expect(erstesErgebnis.map(\.metadaten.id) == zweitesErgebnis.map(\.metadaten.id))
    }

    @Test("finden liefert nil für unbekannte ID")
    func testFindenUnbekannt() async throws {
        let speicher = try neuerSpeicher()
        let repo: any AusgabeRepository = speicher
        #expect(try await repo.finden(id: UUID()) == nil)
    }

    @Test("suchen liefert ein leeres Ergebnis für einen völlig leeren Bestand")
    func testSuchenLeererBestand() async throws {
        let speicher = try neuerSpeicher()
        let repo: any AusgabeRepository = speicher
        let ergebnis = try await repo.suchen(AusgabenFilter())
        #expect(ergebnis.isEmpty)
    }

    @Test("Ein leerer Volltext-String wirkt wie kein Textfilter")
    func testLeererVolltextIstKeinFilter() async throws {
        let speicher = try neuerSpeicher()
        let repo: any AusgabeRepository = speicher
        let tag = try heute()
        try await repo.speichern(ausgabe(datum: tag, heute: tag, notiz: "Wocheneinkauf"), heute: tag)

        var filter = AusgabenFilter()
        filter.volltext = ""
        let ergebnis = try await repo.suchen(filter)
        #expect(ergebnis.count == 1)
    }

    @Test("Ein Volltext aus ausschließlich Leerzeichen wirkt wie kein Textfilter")
    func testNurLeerzeichenVolltextIstKeinFilter() async throws {
        let speicher = try neuerSpeicher()
        let repo: any AusgabeRepository = speicher
        let tag = try heute()
        try await repo.speichern(ausgabe(datum: tag, heute: tag, notiz: "Wocheneinkauf"), heute: tag)
        try await repo.speichern(ausgabe(datum: tag, heute: tag, notiz: "Tanken"), heute: tag)

        var filter = AusgabenFilter()
        filter.volltext = "   "
        let ergebnis = try await repo.suchen(filter)
        #expect(ergebnis.count == 2)
    }

    @Test("speichern lehnt einen dangling Fremdschlüssel nicht ab – Referenzprüfung ist Aufgabe von loeschen")
    func testDanglingFremdschluesselWirdGespeichert() async throws {
        let speicher = try neuerSpeicher()
        let repo: any AusgabeRepository = speicher
        let tag = try heute()
        let unbekannteKategorieID = UUID()

        let gespeichert = try await repo.speichern(
            ausgabe(datum: tag, heute: tag, kategorieID: unbekannteKategorieID),
            heute: tag
        )
        #expect(gespeichert.kategorieID == unbekannteKategorieID)

        let gefunden = try #require(await repo.finden(id: gespeichert.metadaten.id))
        #expect(gefunden.kategorieID == unbekannteKategorieID)
    }

    // MARK: - Existenzprüfung (F-20, Opus-Review-Befund N-1/I-1, P9-Nachbesserung Runde 2)

    @Test("gibtEsAktiveAusgabe liefert false für einen völlig leeren Bestand")
    func testGibtEsAktiveAusgabeBeiLeeremBestand() async throws {
        let speicher = try neuerSpeicher()
        let repo: any AusgabeRepository = speicher
        #expect(try await repo.gibtEsAktiveAusgabe() == false)
    }

    @Test("gibtEsAktiveAusgabe liefert true, sobald mindestens eine aktive Ausgabe existiert")
    func testGibtEsAktiveAusgabeBeiAktiverAusgabe() async throws {
        let speicher = try neuerSpeicher()
        let repo: any AusgabeRepository = speicher
        let tag = try heute()
        _ = try await repo.speichern(ausgabe(datum: tag, heute: tag), heute: tag)

        #expect(try await repo.gibtEsAktiveAusgabe() == true)
    }

    @Test("gibtEsAktiveAusgabe ignoriert Papierkorb-Einträge – ein Bestand ausschließlich im Papierkorb liefert false")
    func testGibtEsAktiveAusgabeIgnoriertPapierkorb() async throws {
        let speicher = try neuerSpeicher()
        let repo: any AusgabeRepository = speicher
        let tag = try heute()
        _ = try await repo.speichern(ausgabe(datum: tag, heute: tag).geloescht(am: tag), heute: tag)

        #expect(try await repo.gibtEsAktiveAusgabe() == false)
    }

    @Test("gibtEsAktiveAusgabe liefert true, wenn neben Papierkorb-Einträgen auch eine aktive Ausgabe existiert")
    func testGibtEsAktiveAusgabeBeiGemischtemBestand() async throws {
        let speicher = try neuerSpeicher()
        let repo: any AusgabeRepository = speicher
        let tag = try heute()
        _ = try await repo.speichern(ausgabe(datum: tag, heute: tag).geloescht(am: tag), heute: tag)
        _ = try await repo.speichern(ausgabe(datum: tag, heute: tag), heute: tag)

        #expect(try await repo.gibtEsAktiveAusgabe() == true)
    }

    // MARK: - ausgabenOhneReihenfolge (Schritt-11-K14-Gegenmaßnahme, P-1 bis P-5)
    //
    // Dieselbe vollständige Filtersemantik wie `suchen(...)`, geprüft gegen einen echten
    // `SwiftDataSpeicher` – als ID-Menge, nie als Reihenfolge (die Methode sichert keine zu).

    @Test(
        "P-1: ausgabenOhneReihenfolge filtert nach Zeitraum, Kategorie, Unterkategorie, Händler, Zahlungsquelle und Herkunft"
    )
    func testOhneReihenfolgeFilterFelder() async throws {
        let speicher = try neuerSpeicher()
        let ausgabeRepo: any AusgabeRepository = speicher
        let tag = try heute()
        let kategorieA = UUID()
        let kategorieB = UUID()
        let unterkategorie = UUID()
        let haendler = UUID()
        let zahlungsquelle = UUID()

        let treffer = try await ausgabeRepo.speichern(
            ausgabe(
                datum: tag,
                heute: tag,
                kategorieID: kategorieA,
                unterkategorieID: unterkategorie,
                haendlerID: haendler,
                zahlungsquelleID: zahlungsquelle,
                herkunft: .wiederkehrend
            ),
            heute: tag
        )
        try await ausgabeRepo.speichern(
            ausgabe(datum: tag.plus(tage: -1), heute: tag, kategorieID: kategorieB),
            heute: tag
        )

        var filter = AusgabenFilter()
        filter.kategorieID = kategorieA
        var ergebnis = try await ausgabeRepo.ausgabenOhneReihenfolge(filter)
        #expect(Set(ergebnis.map(\.metadaten.id)) == [treffer.metadaten.id])

        filter = AusgabenFilter()
        filter.unterkategorieID = unterkategorie
        ergebnis = try await ausgabeRepo.ausgabenOhneReihenfolge(filter)
        #expect(Set(ergebnis.map(\.metadaten.id)) == [treffer.metadaten.id])

        filter = AusgabenFilter()
        filter.haendlerID = haendler
        ergebnis = try await ausgabeRepo.ausgabenOhneReihenfolge(filter)
        #expect(Set(ergebnis.map(\.metadaten.id)) == [treffer.metadaten.id])

        filter = AusgabenFilter()
        filter.zahlungsquelleID = zahlungsquelle
        ergebnis = try await ausgabeRepo.ausgabenOhneReihenfolge(filter)
        #expect(Set(ergebnis.map(\.metadaten.id)) == [treffer.metadaten.id])

        filter = AusgabenFilter()
        filter.herkunft = .wiederkehrend
        ergebnis = try await ausgabeRepo.ausgabenOhneReihenfolge(filter)
        #expect(Set(ergebnis.map(\.metadaten.id)) == [treffer.metadaten.id])

        filter = AusgabenFilter()
        filter.zeitraum = try Kalenderzeitraum(start: tag, ende: tag)
        ergebnis = try await ausgabeRepo.ausgabenOhneReihenfolge(filter)
        #expect(Set(ergebnis.map(\.metadaten.id)) == [treffer.metadaten.id])
    }

    @Test("P-2: ausgabenOhneReihenfolge kombiniert mehrere Filterfelder gegen den echten Store")
    func testOhneReihenfolgeKombinierteFilter() async throws {
        let speicher = try neuerSpeicher()
        let ausgabeRepo: any AusgabeRepository = speicher
        let tag = try heute()
        let gesuchteKategorie = UUID()
        let gesuchterHaendler = UUID()

        let treffer = try await ausgabeRepo.speichern(
            ausgabe(datum: tag, heute: tag, kategorieID: gesuchteKategorie, haendlerID: gesuchterHaendler),
            heute: tag
        )
        try await ausgabeRepo.speichern(ausgabe(datum: tag, heute: tag, kategorieID: gesuchteKategorie), heute: tag)
        try await ausgabeRepo.speichern(ausgabe(datum: tag, heute: tag, haendlerID: gesuchterHaendler), heute: tag)

        var filter = AusgabenFilter()
        filter.kategorieID = gesuchteKategorie
        filter.haendlerID = gesuchterHaendler
        let ergebnis = try await ausgabeRepo.ausgabenOhneReihenfolge(filter)
        #expect(Set(ergebnis.map(\.metadaten.id)) == [treffer.metadaten.id])
    }

    @Test("P-2: exakte Zeitraumgrenzen – je ein Tag davor und danach bleibt außen vor")
    func testOhneReihenfolgeExakteZeitraumgrenzen() async throws {
        let speicher = try neuerSpeicher()
        let ausgabeRepo: any AusgabeRepository = speicher
        let heute = try heute()
        // Zeitraum vollständig in der Vergangenheit relativ zu `heute`, damit auch „ein Tag nach dem
        // Ende" noch kein Zukunftsdatum ist (F-02: `Ausgabe.datum <= heute`).
        let zeitraum = try Kalenderzeitraum(start: heute.plus(tage: -6), ende: heute.plus(tage: -2))

        let vorStart = try await ausgabeRepo.speichern(
            ausgabe(datum: heute.plus(tage: -7), heute: heute), heute: heute)
        let amStart = try await ausgabeRepo.speichern(
            ausgabe(datum: heute.plus(tage: -6), heute: heute), heute: heute)
        let amEnde = try await ausgabeRepo.speichern(
            ausgabe(datum: heute.plus(tage: -2), heute: heute), heute: heute)
        let nachEnde = try await ausgabeRepo.speichern(
            ausgabe(datum: heute.plus(tage: -1), heute: heute), heute: heute)

        let ergebnis = try await ausgabeRepo.ausgabenOhneReihenfolge(AusgabenFilter(zeitraum: zeitraum))
        #expect(Set(ergebnis.map(\.metadaten.id)) == Set([amStart, amEnde].map(\.metadaten.id)))
        #expect(!ergebnis.contains { $0.metadaten.id == vorStart.metadaten.id })
        #expect(!ergebnis.contains { $0.metadaten.id == nachEnde.metadaten.id })
    }

    @Test("P-3: ausgabenOhneReihenfolge respektiert nurPapierkorb in beiden Richtungen gegen den echten Store")
    func testOhneReihenfolgePapierkorbBeideRichtungen() async throws {
        let speicher = try neuerSpeicher()
        let repo: any AusgabeRepository = speicher
        let tag = try heute()
        let aktive = try await repo.speichern(ausgabe(datum: tag, heute: tag), heute: tag)
        let geloeschte = try await repo.speichern(
            ausgabe(datum: tag, heute: tag).geloescht(am: tag),
            heute: tag
        )

        let standard = try await repo.ausgabenOhneReihenfolge(AusgabenFilter())
        #expect(Set(standard.map(\.metadaten.id)) == [aktive.metadaten.id])

        var papierkorbFilter = AusgabenFilter()
        papierkorbFilter.nurPapierkorb = true
        let papierkorb = try await repo.ausgabenOhneReihenfolge(papierkorbFilter)
        #expect(Set(papierkorb.map(\.metadaten.id)) == [geloeschte.metadaten.id])
    }

    @Test(
        "P-4: ausgabenOhneReihenfolge findet Volltext-Treffer sowohl in der Notiz als auch im referenzierten Händlernamen"
    )
    func testOhneReihenfolgeVolltextsuche() async throws {
        let speicher = try neuerSpeicher()
        let ausgabeRepo: any AusgabeRepository = speicher
        let haendlerRepo: any HaendlerRepository = speicher
        let tag = try heute()

        let edeka = try await haendlerRepo.speichern(
            Haendler(metadaten: try testMetadaten(tag: tag), anzeigename: "Edeka"),
            heute: tag
        )
        let perNotiz = try await ausgabeRepo.speichern(
            ausgabe(datum: tag, heute: tag, notiz: "Wocheneinkauf Getränke"),
            heute: tag
        )
        let perHaendler = try await ausgabeRepo.speichern(
            ausgabe(datum: tag, heute: tag, haendlerID: edeka.metadaten.id),
            heute: tag
        )
        try await ausgabeRepo.speichern(ausgabe(datum: tag, heute: tag, notiz: "unbeteiligt"), heute: tag)

        var filter = AusgabenFilter()
        filter.volltext = "getränke"
        let notizTreffer = try await ausgabeRepo.ausgabenOhneReihenfolge(filter)
        #expect(Set(notizTreffer.map(\.metadaten.id)) == [perNotiz.metadaten.id])

        filter = AusgabenFilter()
        filter.volltext = "EDEKA"
        let haendlerTreffer = try await ausgabeRepo.ausgabenOhneReihenfolge(filter)
        #expect(Set(haendlerTreffer.map(\.metadaten.id)) == [perHaendler.metadaten.id])
    }

    @Test(
        "P-5: Regression – bestehende suchen(...)-Sortier-, Tie-Break-, Limit- und Volltextsuchtests bleiben unverändert grün"
    )
    func testSuchenRegressionNachExtraktion() async throws {
        // Kein eigenständiger neuer Testfall: Dieser Test dokumentiert ausdrücklich, dass P-5 durch
        // die bereits bestehenden, unveränderten Tests dieser Suite erbracht wird (u. a.
        // `testFilterFelder`, `testVolltextsuche`, `testPapierkorbFilter`,
        // `testSortierungDatumMitTieBreak`, `testSortierungBetragMitTieBreak`,
        // `testZeitraumPraedikatGegenUnabhaengigeReferenzmenge`, `testEntscheidung16*`,
        // `testLimitNegativWirft`, `testLimitNullLiefertLeer`, `testLimitStabilBeiGleichstand`) –
        // die Extraktion von `gefilterteZeilen(_:)` in `AusgabeRepository+SwiftDataSpeicher.swift`
        // darf an `suchen(...)`s Verhalten nichts ändern, und genau das belegt ihr unveränderter
        // grüner Ausgang nach der Extraktion.
        let speicher = try neuerSpeicher()
        let repo: any AusgabeRepository = speicher
        let tag = try heute()
        let a = try await repo.speichern(ausgabe(datum: tag, heute: tag), heute: tag)
        let b = try await repo.speichern(ausgabe(datum: tag.plus(tage: -1), heute: tag), heute: tag)
        let ergebnis = try await repo.suchen(AusgabenFilter(), sortierung: .datumAbsteigend)
        #expect(ergebnis.map(\.metadaten.id) == [a.metadaten.id, b.metadaten.id])
    }
}
