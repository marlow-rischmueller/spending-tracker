import AusgabenDomain
import AusgabenPersistenz
import Foundation
import Testing

@Suite("ZahlungsquelleRepository – Persistenz")
struct ZahlungsquelleRepositoryPersistenzTests {
    private func heute() throws -> Kalendertag { try Kalendertag(jahr: 2026, monat: 8, tag: 13) }

    private func zahlungsquelle(name: String, sortierung: Int = 0, tag: Kalendertag) throws -> Zahlungsquelle {
        try Zahlungsquelle(metadaten: try testMetadaten(tag: tag), name: name, sortierung: sortierung)
    }

    @Test("alle(einschliesslichArchivierter:) blendet archivierte Zahlungsquellen standardmäßig aus")
    func testAlleBlendetArchivierteAus() async throws {
        let speicher = try neuerSpeicher()
        let repo: any ZahlungsquelleRepository = speicher
        let tag = try heute()
        try await repo.speichern(zahlungsquelle(name: "Bargeld", sortierung: 0, tag: tag), heute: tag)
        let karte = try await repo.speichern(zahlungsquelle(name: "Karte", sortierung: 1, tag: tag), heute: tag)
        try await repo.speichern(karte.archivieren(), heute: tag)

        let aktive = try await repo.alle(einschliesslichArchivierter: false)
        #expect(aktive.map(\.name) == ["Bargeld"])

        let alle = try await repo.alle(einschliesslichArchivierter: true)
        #expect(alle.map(\.name) == ["Bargeld", "Karte"])
    }

    @Test("loeschen entfernt eine unreferenzierte Zahlungsquelle endgültig")
    func testLoeschenUnreferenziert() async throws {
        let speicher = try neuerSpeicher()
        let repo: any ZahlungsquelleRepository = speicher
        let tag = try heute()
        let angelegt = try await repo.speichern(zahlungsquelle(name: "Bargeld", tag: tag), heute: tag)

        try await repo.loeschen(zahlungsquelleID: angelegt.metadaten.id)
        #expect(try await repo.finden(id: angelegt.metadaten.id) == nil)
    }

    @Test("loeschen lehnt eine durch eine Ausgabe referenzierte Zahlungsquelle ab")
    func testLoeschenReferenziert() async throws {
        let speicher = try neuerSpeicher()
        let zahlungsquelleRepo: any ZahlungsquelleRepository = speicher
        let ausgabeRepo: any AusgabeRepository = speicher
        let tag = try heute()
        let angelegt = try await zahlungsquelleRepo.speichern(zahlungsquelle(name: "Bargeld", tag: tag), heute: tag)

        let ausgabe = try Ausgabe(
            metadaten: try testMetadaten(tag: tag),
            betrag: try Geldbetrag(cent: 300),
            datum: tag,
            heute: tag,
            kategorieID: UUID(),
            zahlungsquelleID: angelegt.metadaten.id
        )
        try await ausgabeRepo.speichern(ausgabe, heute: tag)

        await #expect(throws: StammdatenLoeschFehler.nochReferenziert) {
            try await zahlungsquelleRepo.loeschen(zahlungsquelleID: angelegt.metadaten.id)
        }
    }
}
