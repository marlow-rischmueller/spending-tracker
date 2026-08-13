import AusgabenDomain
import Foundation
import Testing

/// Vertragstests für `HaendlerRepository`, ausgeführt gegen den Test-Doppelgänger `SpeicherFake`.
@Suite("HaendlerRepository – Vertrag")
struct HaendlerRepositoryVertragsTests {

    private func heute() throws -> Kalendertag {
        try Kalendertag(jahr: 2026, monat: 8, tag: 13)
    }

    @Test("vorschlaege findet Händler unabhängig von Groß-/Kleinschreibung und Diakritika")
    func testVorschlaegeFindenUnabhaengigVonSchreibweise() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        let edeka = try Haendler(metadaten: try testMetadaten(), anzeigename: "Édeka")
        _ = try await speicher.speichern(edeka, heute: tag)

        let treffer = try await speicher.vorschlaege(fuerEingabe: "EDEKA")
        #expect(treffer.map(\.anzeigename) == ["Édeka"])
    }

    @Test("vorschlaege blendet archivierte Händler aus")
    func testVorschlaegeBlendenArchivierteAus() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        let angelegt = try await speicher.speichern(
            Haendler(metadaten: try testMetadaten(), anzeigename: "Edeka"),
            heute: tag
        )
        _ = try await speicher.speichern(angelegt.archivieren(), heute: tag)

        let treffer = try await speicher.vorschlaege(fuerEingabe: "edeka")
        #expect(treffer.isEmpty)
    }

    @Test("vorschlaege liefert keinen Treffer für einen nicht enthaltenen Text")
    func testVorschlaegeOhneTrefferLiefertLeer() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        _ = try await speicher.speichern(Haendler(metadaten: try testMetadaten(), anzeigename: "Edeka"), heute: tag)

        let treffer = try await speicher.vorschlaege(fuerEingabe: "Rewe")
        #expect(treffer.isEmpty)
    }

    @Test("loeschen einer referenzierten Händler wirft nochReferenziert")
    func testLoeschenReferenziertenHaendlerWirftFehler() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        let haendler = try await speicher.speichern(
            Haendler(metadaten: try testMetadaten(), anzeigename: "Edeka"),
            heute: tag
        )
        let ausgabe = try Ausgabe(
            metadaten: try testMetadaten(),
            betrag: try Geldbetrag(cent: 500),
            datum: tag,
            heute: tag,
            kategorieID: UUID(),
            haendlerID: haendler.metadaten.id
        )
        _ = try await speicher.speichern(ausgabe, heute: tag)

        await #expect(throws: StammdatenLoeschFehler.nochReferenziert) {
            try await speicher.loeschen(haendlerID: haendler.metadaten.id)
        }
    }

    @Test("loeschen entfernt einen unreferenzierten Händler")
    func testLoeschenEntferntUnreferenziertenHaendler() async throws {
        let speicher = SpeicherFake()
        let repo: any HaendlerRepository = speicher
        let tag = try heute()
        let haendler = try await speicher.speichern(
            Haendler(metadaten: try testMetadaten(), anzeigename: "Edeka"),
            heute: tag
        )
        try await speicher.loeschen(haendlerID: haendler.metadaten.id)
        let gefunden = try await repo.finden(id: haendler.metadaten.id)
        #expect(gefunden == nil)
    }
}
