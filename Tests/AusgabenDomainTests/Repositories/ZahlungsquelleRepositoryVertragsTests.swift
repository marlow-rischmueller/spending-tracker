import AusgabenDomain
import Foundation
import Testing

/// Vertragstests für `ZahlungsquelleRepository`, ausgeführt gegen den Test-Doppelgänger `SpeicherFake`.
@Suite("ZahlungsquelleRepository – Vertrag")
struct ZahlungsquelleRepositoryVertragsTests {

    private func heute() throws -> Kalendertag {
        try Kalendertag(jahr: 2026, monat: 8, tag: 13)
    }

    @Test("alle(einschliesslichArchivierter: false) blendet archivierte Zahlungsquellen aus")
    func testAlleBlendetArchivierteAus() async throws {
        let speicher = SpeicherFake()
        let repo: any ZahlungsquelleRepository = speicher
        let tag = try heute()
        let aktiv = try await speicher.speichern(
            Zahlungsquelle(metadaten: try testMetadaten(), name: "Girokonto", sortierung: 0),
            heute: tag
        )
        let archiviertBasis = try await speicher.speichern(
            Zahlungsquelle(metadaten: try testMetadaten(), name: "Altes Konto", sortierung: 1),
            heute: tag
        )
        _ = try await speicher.speichern(archiviertBasis.archivieren(), heute: tag)

        let nurAktive = try await repo.alle(einschliesslichArchivierter: false)
        #expect(nurAktive.map(\.metadaten.id) == [aktiv.metadaten.id])
    }

    @Test("loeschen einer referenzierten Zahlungsquelle wirft nochReferenziert")
    func testLoeschenReferenzierterZahlungsquelleWirftFehler() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        let zahlungsquelle = try await speicher.speichern(
            Zahlungsquelle(metadaten: try testMetadaten(), name: "Girokonto", sortierung: 0),
            heute: tag
        )
        let ausgabe = try Ausgabe(
            metadaten: try testMetadaten(),
            betrag: try Geldbetrag(cent: 500),
            datum: tag,
            heute: tag,
            kategorieID: UUID(),
            zahlungsquelleID: zahlungsquelle.metadaten.id
        )
        _ = try await speicher.speichern(ausgabe, heute: tag)

        await #expect(throws: StammdatenLoeschFehler.nochReferenziert) {
            try await speicher.loeschen(zahlungsquelleID: zahlungsquelle.metadaten.id)
        }
    }

    // MARK: - Standard-Zahlungsquelle (E-10)

    /// Legt drei aktive Quellen an und gibt sie in Anlegereihenfolge zurück.
    private func dreiQuellen(_ speicher: SpeicherFake, tag: Kalendertag) async throws -> [Zahlungsquelle] {
        var angelegt: [Zahlungsquelle] = []
        for (index, name) in ["Bar", "Karte", "Konto"].enumerated() {
            angelegt.append(
                try await speicher.speichern(
                    Zahlungsquelle(metadaten: try testMetadaten(), name: name, sortierung: index),
                    heute: tag
                )
            )
        }
        return angelegt
    }

    private func markierte(_ repo: any ZahlungsquelleRepository) async throws -> [UUID] {
        try await repo.alle(einschliesslichArchivierter: true).filter(\.istStandard).map(\.metadaten.id)
    }

    @Test("standardZahlungsquelleSetzen lehnt eine unbekannte Ziel-ID ab")
    func testStandardSetzenUnbekannteID() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        _ = try await dreiQuellen(speicher, tag: tag)

        await #expect(throws: ZahlungsquelleStandardFehler.zahlungsquelleUnbekannt) {
            try await speicher.standardZahlungsquelleSetzen(id: UUID(), heute: tag)
        }
        #expect(try await markierte(speicher).isEmpty)
    }

    @Test("standardZahlungsquelleSetzen lehnt eine archivierte Ziel-ID ab")
    func testStandardSetzenArchivierteID() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        let quellen = try await dreiQuellen(speicher, tag: tag)
        _ = try await speicher.speichern(quellen[1].archivieren(), heute: tag)

        await #expect(throws: ZahlungsquelleStandardFehler.zahlungsquelleArchiviert) {
            try await speicher.standardZahlungsquelleSetzen(id: quellen[1].metadaten.id, heute: tag)
        }
        #expect(try await markierte(speicher).isEmpty)
    }

    @Test("standardZahlungsquelleSetzen markiert genau eine Quelle und ersetzt die vorherige")
    func testStandardSetzenWechsel() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        let quellen = try await dreiQuellen(speicher, tag: tag)

        try await speicher.standardZahlungsquelleSetzen(id: quellen[0].metadaten.id, heute: tag)
        #expect(try await markierte(speicher) == [quellen[0].metadaten.id])

        try await speicher.standardZahlungsquelleSetzen(id: quellen[2].metadaten.id, heute: tag)
        #expect(try await markierte(speicher) == [quellen[2].metadaten.id])
    }

    @Test("standardZahlungsquelleSetzen(id: nil) entfernt jede Markierung, die Ableitungsregel bleibt")
    func testStandardSetzenNilEntferntMarkierungen() async throws {
        let speicher = SpeicherFake()
        let repo: any ZahlungsquelleRepository = speicher
        let tag = try heute()
        let quellen = try await dreiQuellen(speicher, tag: tag)
        try await speicher.standardZahlungsquelleSetzen(id: quellen[0].metadaten.id, heute: tag)

        try await speicher.standardZahlungsquelleSetzen(id: nil, heute: tag)
        #expect(try await markierte(speicher).isEmpty)

        // Bleibt genau eine aktive Quelle übrig, ist sie weiterhin die **wirksame** Standardquelle –
        // die persistierte Markierung ist dafür nicht nötig (E-10, Ableitungsregel 2).
        for quelle in quellen.dropFirst() {
            _ = try await speicher.speichern(quelle.archivieren(), heute: tag)
        }
        let aktive = try await repo.alle(einschliesslichArchivierter: false)
        #expect(StandardZahlungsquelle.ermitteln(aktive)?.metadaten.id == quellen[0].metadaten.id)
    }

    @Test("speichern kann die Markierung weder setzen noch löschen")
    func testSpeichernAendertMarkierungNicht() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        let quellen = try await dreiQuellen(speicher, tag: tag)
        try await speicher.standardZahlungsquelleSetzen(id: quellen[0].metadaten.id, heute: tag)

        // Eine veraltete Fassung ohne Markierung darf die bestehende Markierung nicht löschen.
        let veraltet = try Zahlungsquelle(
            metadaten: quellen[0].metadaten,
            name: "Bar neu",
            sortierung: 0,
            istStandard: false
        )
        let gespeichert = try await speicher.speichern(veraltet, heute: tag)
        #expect(gespeichert.istStandard)
        #expect(gespeichert.name == "Bar neu")

        // Eine frei markierte Fassung darf keine zweite Markierung erzeugen.
        let angemasst = try Zahlungsquelle(
            metadaten: quellen[1].metadaten,
            name: quellen[1].name,
            sortierung: quellen[1].sortierung,
            istStandard: true
        )
        #expect(try await speicher.speichern(angemasst, heute: tag).istStandard == false)
        #expect(try await markierte(speicher) == [quellen[0].metadaten.id])
    }

    @Test("Entarchivieren erzeugt keine zweite Markierung")
    func testEntarchivierenOhneZweiteMarkierung() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        let quellen = try await dreiQuellen(speicher, tag: tag)
        try await speicher.standardZahlungsquelleSetzen(id: quellen[1].metadaten.id, heute: tag)

        // Die markierte Quelle archivieren (regulärer `speichern`-Pfad) und wieder entarchivieren.
        let archiviert = try await speicher.speichern(quellen[1].archivieren(), heute: tag)
        #expect(archiviert.istStandard == false)
        try await speicher.standardZahlungsquelleSetzen(id: quellen[0].metadaten.id, heute: tag)

        let entarchiviert = try await speicher.speichern(archiviert.entarchivieren(), heute: tag)
        #expect(entarchiviert.istStandard == false)
        #expect(try await markierte(speicher) == [quellen[0].metadaten.id])
    }

    @Test("archivierenMitStandardwechsel archiviert und setzt die Nachfolge gemeinsam")
    func testArchivierenMitStandardwechsel() async throws {
        let speicher = SpeicherFake()
        let repo: any ZahlungsquelleRepository = speicher
        let tag = try heute()
        let quellen = try await dreiQuellen(speicher, tag: tag)
        try await speicher.standardZahlungsquelleSetzen(id: quellen[0].metadaten.id, heute: tag)
        let zaehlerVorher = await speicher.aktuellerInstallationszustand().lokalerZaehler

        try await speicher.archivierenMitStandardwechsel(
            id: quellen[0].metadaten.id,
            neuerStandard: quellen[2].metadaten.id,
            heute: tag
        )

        let alte = try #require(try await repo.finden(id: quellen[0].metadaten.id))
        #expect(alte.archiviert)
        #expect(alte.istStandard == false)
        #expect(try await markierte(speicher) == [quellen[2].metadaten.id])
        // Genau zwei Quellen ändern sich (die archivierte und die neue Standardquelle) und erhalten je
        // **eine** neue Änderungskennung – die zugleich archivierte und entmarkierte Quelle also nicht
        // zwei. Ablesbar am Zählerfortschritt, der von der Wörterbuchreihenfolge unabhängig ist.
        #expect(await speicher.aktuellerInstallationszustand().lokalerZaehler == zaehlerVorher + 2)
    }

    @Test("archivierenMitStandardwechsel ohne Nachfolge lässt keine Markierung zurück")
    func testArchivierenOhneNachfolge() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        let quellen = try await dreiQuellen(speicher, tag: tag)
        try await speicher.standardZahlungsquelleSetzen(id: quellen[0].metadaten.id, heute: tag)

        try await speicher.archivierenMitStandardwechsel(
            id: quellen[0].metadaten.id,
            neuerStandard: nil,
            heute: tag
        )
        #expect(try await markierte(speicher).isEmpty)
    }

    @Test("archivierenMitStandardwechsel lehnt sich selbst, Unbekanntes und Archiviertes als Nachfolge ab")
    func testArchivierenMitUngueltigerNachfolge() async throws {
        let speicher = SpeicherFake()
        let repo: any ZahlungsquelleRepository = speicher
        let tag = try heute()
        let quellen = try await dreiQuellen(speicher, tag: tag)
        _ = try await speicher.speichern(quellen[2].archivieren(), heute: tag)

        await #expect(throws: ZahlungsquelleStandardFehler.zahlungsquelleArchiviert) {
            try await speicher.archivierenMitStandardwechsel(
                id: quellen[0].metadaten.id, neuerStandard: quellen[0].metadaten.id, heute: tag)
        }
        await #expect(throws: ZahlungsquelleStandardFehler.zahlungsquelleUnbekannt) {
            try await speicher.archivierenMitStandardwechsel(
                id: quellen[0].metadaten.id, neuerStandard: UUID(), heute: tag)
        }
        await #expect(throws: ZahlungsquelleStandardFehler.zahlungsquelleArchiviert) {
            try await speicher.archivierenMitStandardwechsel(
                id: quellen[0].metadaten.id, neuerStandard: quellen[2].metadaten.id, heute: tag)
        }
        await #expect(throws: ZahlungsquelleStandardFehler.zahlungsquelleUnbekannt) {
            try await speicher.archivierenMitStandardwechsel(id: UUID(), neuerStandard: nil, heute: tag)
        }

        // Keine der abgelehnten Anfragen darf etwas verändert haben.
        let unveraendert = try #require(try await repo.finden(id: quellen[0].metadaten.id))
        #expect(unveraendert == quellen[0])
        #expect(try await markierte(speicher).isEmpty)
    }

    @Test("Ein Standardwechsel verändert keine bestehende Ausgabe (I-1a)")
    func testStandardwechselLaesstAusgabenUnveraendert() async throws {
        let speicher = SpeicherFake()
        let ausgabeRepo: any AusgabeRepository = speicher
        let tag = try heute()
        let quellen = try await dreiQuellen(speicher, tag: tag)
        let ausgabe = try await speicher.speichern(
            Ausgabe(
                metadaten: try testMetadaten(),
                betrag: try Geldbetrag(cent: 700),
                datum: tag,
                heute: tag,
                kategorieID: UUID(),
                zahlungsquelleID: quellen[0].metadaten.id
            ),
            heute: tag
        )

        try await speicher.standardZahlungsquelleSetzen(id: quellen[1].metadaten.id, heute: tag)
        try await speicher.archivierenMitStandardwechsel(
            id: quellen[1].metadaten.id, neuerStandard: quellen[2].metadaten.id, heute: tag)

        #expect(try await ausgabeRepo.finden(id: ausgabe.metadaten.id) == ausgabe)
    }

    @Test("loeschen entfernt eine unreferenzierte Zahlungsquelle")
    func testLoeschenEntferntUnreferenzierteZahlungsquelle() async throws {
        let speicher = SpeicherFake()
        let repo: any ZahlungsquelleRepository = speicher
        let tag = try heute()
        let zahlungsquelle = try await speicher.speichern(
            Zahlungsquelle(metadaten: try testMetadaten(), name: "Girokonto", sortierung: 0),
            heute: tag
        )
        try await speicher.loeschen(zahlungsquelleID: zahlungsquelle.metadaten.id)
        let gefunden = try await repo.finden(id: zahlungsquelle.metadaten.id)
        #expect(gefunden == nil)
    }
}
