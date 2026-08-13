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
