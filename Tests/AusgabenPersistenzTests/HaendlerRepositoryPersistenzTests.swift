import AusgabenDomain
import AusgabenPersistenz
import Foundation
import Testing

@Suite("HaendlerRepository – Persistenz")
struct HaendlerRepositoryPersistenzTests {
    private func heute() throws -> Kalendertag { try Kalendertag(jahr: 2026, monat: 8, tag: 13) }

    private func haendler(name: String, tag: Kalendertag) throws -> Haendler {
        try Haendler(metadaten: try testMetadaten(tag: tag), anzeigename: name)
    }

    @Test("vorschlaege findet unabhängig von Groß-/Kleinschreibung und Diakritika")
    func testVorschlaegeNormalisiert() async throws {
        let speicher = try neuerSpeicher()
        let repo: any HaendlerRepository = speicher
        let tag = try heute()
        try await repo.speichern(haendler(name: "Édeka", tag: tag), heute: tag)

        let treffer = try await repo.vorschlaege(fuerEingabe: "EDEKA")
        #expect(treffer.map(\.anzeigename) == ["Édeka"])
    }

    @Test("vorschlaege blendet archivierte Händler aus")
    func testVorschlaegeBlendetArchivierteAus() async throws {
        let speicher = try neuerSpeicher()
        let repo: any HaendlerRepository = speicher
        let tag = try heute()
        let angelegt = try await repo.speichern(haendler(name: "Edeka", tag: tag), heute: tag)
        try await repo.speichern(angelegt.archivieren(), heute: tag)

        let treffer = try await repo.vorschlaege(fuerEingabe: "edeka")
        #expect(treffer.isEmpty)
    }

    @Test("vorschlaege liefert eine leere Liste bei fehlendem Treffer")
    func testVorschlaegeOhneTreffer() async throws {
        let speicher = try neuerSpeicher()
        let repo: any HaendlerRepository = speicher
        let tag = try heute()
        try await repo.speichern(haendler(name: "Edeka", tag: tag), heute: tag)

        let treffer = try await repo.vorschlaege(fuerEingabe: "Rewe")
        #expect(treffer.isEmpty)
    }

    @Test("alle(einschliesslichArchivierter:) sortiert nach Anzeigename und blendet archivierte aus")
    func testAlleSortiertUndFiltert() async throws {
        let speicher = try neuerSpeicher()
        let repo: any HaendlerRepository = speicher
        let tag = try heute()
        try await repo.speichern(haendler(name: "Rewe", tag: tag), heute: tag)
        let edeka = try await repo.speichern(haendler(name: "Edeka", tag: tag), heute: tag)
        try await repo.speichern(edeka.archivieren(), heute: tag)

        let aktive = try await repo.alle(einschliesslichArchivierter: false)
        #expect(aktive.map(\.anzeigename) == ["Rewe"])

        let alle = try await repo.alle(einschliesslichArchivierter: true)
        #expect(alle.map(\.anzeigename) == ["Edeka", "Rewe"])
    }

    @Test("loeschen lehnt einen durch eine Ausgabe referenzierten Händler ab")
    func testLoeschenReferenziert() async throws {
        let speicher = try neuerSpeicher()
        let haendlerRepo: any HaendlerRepository = speicher
        let ausgabeRepo: any AusgabeRepository = speicher
        let tag = try heute()
        let angelegt = try await haendlerRepo.speichern(haendler(name: "Edeka", tag: tag), heute: tag)

        let ausgabe = try Ausgabe(
            metadaten: try testMetadaten(tag: tag),
            betrag: try Geldbetrag(cent: 750),
            datum: tag,
            heute: tag,
            kategorieID: UUID(),
            haendlerID: angelegt.metadaten.id
        )
        try await ausgabeRepo.speichern(ausgabe, heute: tag)

        await #expect(throws: StammdatenLoeschFehler.nochReferenziert) {
            try await haendlerRepo.loeschen(haendlerID: angelegt.metadaten.id)
        }
    }
}
