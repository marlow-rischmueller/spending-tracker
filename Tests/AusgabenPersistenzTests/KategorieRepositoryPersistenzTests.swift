import AusgabenDomain
import AusgabenPersistenz
import Foundation
import Testing

@Suite("KategorieRepository – Persistenz")
struct KategorieRepositoryPersistenzTests {
    private func heute() throws -> Kalendertag { try Kalendertag(jahr: 2026, monat: 8, tag: 13) }

    private func kategorie(name: String = "Lebensmittel", sortierung: Int = 0, tag: Kalendertag) throws -> Kategorie {
        try Kategorie(metadaten: try testMetadaten(tag: tag), name: name, sortierung: sortierung)
    }

    @Test("speichern vergibt bei Neuanlage Revision 1, bei Aktualisierung eine höhere Revision")
    func testRevisionsvergabe() async throws {
        let speicher = try neuerSpeicher()
        let repo: any KategorieRepository = speicher
        let tag = try heute()

        let angelegt = try await repo.speichern(kategorie(tag: tag), heute: tag)
        #expect(angelegt.metadaten.aenderungskennung.revision == 1)

        let geaendert = try Kategorie(
            metadaten: angelegt.metadaten,
            name: "Lebensmittel & Drogerie",
            sortierung: angelegt.sortierung
        )
        let aktualisiert = try await repo.speichern(geaendert, heute: tag)
        #expect(aktualisiert.metadaten.aenderungskennung.revision == 2)
        #expect(aktualisiert.name == "Lebensmittel & Drogerie")

        let gefunden = try #require(await repo.finden(id: angelegt.metadaten.id))
        #expect(gefunden.name == "Lebensmittel & Drogerie")
    }

    @Test("finden liefert nil für unbekannte ID")
    func testFindenUnbekannt() async throws {
        let speicher = try neuerSpeicher()
        let repo: any KategorieRepository = speicher
        #expect(try await repo.finden(id: UUID()) == nil)
    }

    @Test("alle(einschliesslichArchivierter:) blendet archivierte Kategorien standardmäßig aus")
    func testAlleBlendetArchivierteAus() async throws {
        let speicher = try neuerSpeicher()
        let repo: any KategorieRepository = speicher
        let tag = try heute()

        let aktiv = try await repo.speichern(kategorie(name: "Aktiv", sortierung: 0, tag: tag), heute: tag)
        let archivierbar = try await repo.speichern(kategorie(name: "Archiviert", sortierung: 1, tag: tag), heute: tag)
        let archiviert = try archivierbar.archivieren()
        try await repo.speichern(archiviert, heute: tag)

        let nurAktive = try await repo.alle(einschliesslichArchivierter: false)
        #expect(nurAktive.map(\.name) == ["Aktiv"])

        let alle = try await repo.alle(einschliesslichArchivierter: true)
        #expect(Set(alle.map(\.name)) == Set(["Aktiv", "Archiviert"]))
        _ = aktiv
    }

    @Test("loeschen entfernt eine unreferenzierte Kategorie endgültig")
    func testLoeschenUnreferenziert() async throws {
        let speicher = try neuerSpeicher()
        let repo: any KategorieRepository = speicher
        let tag = try heute()
        let angelegt = try await repo.speichern(kategorie(tag: tag), heute: tag)

        try await repo.loeschen(kategorieID: angelegt.metadaten.id)
        #expect(try await repo.finden(id: angelegt.metadaten.id) == nil)
    }

    @Test("loeschen lehnt eine durch eine Ausgabe referenzierte Kategorie ab")
    func testLoeschenReferenziertDurchAusgabe() async throws {
        let speicher = try neuerSpeicher()
        let kategorieRepo: any KategorieRepository = speicher
        let ausgabeRepo: any AusgabeRepository = speicher
        let tag = try heute()
        let angelegteKategorie = try await kategorieRepo.speichern(kategorie(tag: tag), heute: tag)

        let ausgabe = try Ausgabe(
            metadaten: try testMetadaten(tag: tag),
            betrag: try Geldbetrag(cent: 500),
            datum: tag,
            heute: tag,
            kategorieID: angelegteKategorie.metadaten.id
        )
        try await ausgabeRepo.speichern(ausgabe, heute: tag)

        await #expect(throws: StammdatenLoeschFehler.nochReferenziert) {
            try await kategorieRepo.loeschen(kategorieID: angelegteKategorie.metadaten.id)
        }
    }

    @Test("loeschen lehnt eine durch eine Unterkategorie referenzierte Kategorie ab")
    func testLoeschenReferenziertDurchUnterkategorie() async throws {
        let speicher = try neuerSpeicher()
        let kategorieRepo: any KategorieRepository = speicher
        let unterkategorieRepo: any UnterkategorieRepository = speicher
        let tag = try heute()
        let angelegteKategorie = try await kategorieRepo.speichern(kategorie(tag: tag), heute: tag)

        let unterkategorie = try Unterkategorie(
            metadaten: try testMetadaten(tag: tag),
            elternKategorieID: angelegteKategorie.metadaten.id,
            name: "Getränke",
            sortierung: 0
        )
        try await unterkategorieRepo.speichern(unterkategorie, heute: tag)

        await #expect(throws: StammdatenLoeschFehler.nochReferenziert) {
            try await kategorieRepo.loeschen(kategorieID: angelegteKategorie.metadaten.id)
        }
    }
}
