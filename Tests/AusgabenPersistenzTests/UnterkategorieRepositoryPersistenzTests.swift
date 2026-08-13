import AusgabenDomain
import AusgabenPersistenz
import Foundation
import Testing

@Suite("UnterkategorieRepository – Persistenz")
struct UnterkategorieRepositoryPersistenzTests {
    private func heute() throws -> Kalendertag { try Kalendertag(jahr: 2026, monat: 8, tag: 13) }

    private func neueKategorie(name: String, tag: Kalendertag, speicher: SwiftDataSpeicher) async throws -> Kategorie {
        let repo: any KategorieRepository = speicher
        return try await repo.speichern(
            try Kategorie(metadaten: try testMetadaten(tag: tag), name: name, sortierung: 0),
            heute: tag
        )
    }

    private func unterkategorie(
        elternKategorieID: UUID,
        name: String,
        sortierung: Int = 0,
        tag: Kalendertag
    ) throws -> Unterkategorie {
        try Unterkategorie(
            metadaten: try testMetadaten(tag: tag),
            elternKategorieID: elternKategorieID,
            name: name,
            sortierung: sortierung
        )
    }

    @Test("Doppelter Name innerhalb derselben Elternkategorie wird abgelehnt")
    func testDoppelterNameAbgelehnt() async throws {
        let speicher = try neuerSpeicher()
        let repo: any UnterkategorieRepository = speicher
        let tag = try heute()
        let kategorie = try await neueKategorie(name: "Lebensmittel", tag: tag, speicher: speicher)

        try await repo.speichern(
            unterkategorie(elternKategorieID: kategorie.metadaten.id, name: "Getränke", tag: tag), heute: tag)

        await #expect(throws: UnterkategorieSpeichernFehler.nameBereitsVergeben) {
            try await repo.speichern(
                self.unterkategorie(elternKategorieID: kategorie.metadaten.id, name: "getränke", tag: tag),
                heute: tag
            )
        }
    }

    @Test("Derselbe Name unter verschiedenen Elternkategorien ist erlaubt")
    func testGleicherNameUnterschiedlicheEltern() async throws {
        let speicher = try neuerSpeicher()
        let repo: any UnterkategorieRepository = speicher
        let tag = try heute()
        let kategorieA = try await neueKategorie(name: "Lebensmittel", tag: tag, speicher: speicher)
        let kategorieB = try await neueKategorie(name: "Freizeit", tag: tag, speicher: speicher)

        try await repo.speichern(
            unterkategorie(elternKategorieID: kategorieA.metadaten.id, name: "Getränke", tag: tag), heute: tag)
        let zweite = try await repo.speichern(
            unterkategorie(elternKategorieID: kategorieB.metadaten.id, name: "Getränke", tag: tag),
            heute: tag
        )
        #expect(zweite.name == "Getränke")
    }

    @Test("Erneutes Speichern derselben Unterkategorie ist erlaubt (kein Konflikt mit sich selbst)")
    func testErneutesSpeichernDerselbenUnterkategorie() async throws {
        let speicher = try neuerSpeicher()
        let repo: any UnterkategorieRepository = speicher
        let tag = try heute()
        let kategorie = try await neueKategorie(name: "Lebensmittel", tag: tag, speicher: speicher)
        let angelegt = try await repo.speichern(
            unterkategorie(elternKategorieID: kategorie.metadaten.id, name: "Getränke", tag: tag),
            heute: tag
        )
        let aktualisiert = try await repo.speichern(angelegt.archivieren(), heute: tag)
        #expect(aktualisiert.archiviert)
        #expect(aktualisiert.metadaten.aenderungskennung.revision > angelegt.metadaten.aenderungskennung.revision)
    }

    @Test("fuerKategorie liefert nur eigene Unterkategorien, sortiert und archivierungsgefiltert")
    func testFuerKategorie() async throws {
        let speicher = try neuerSpeicher()
        let repo: any UnterkategorieRepository = speicher
        let tag = try heute()
        let kategorieA = try await neueKategorie(name: "Lebensmittel", tag: tag, speicher: speicher)
        let kategorieB = try await neueKategorie(name: "Freizeit", tag: tag, speicher: speicher)

        let erste = try await repo.speichern(
            unterkategorie(elternKategorieID: kategorieA.metadaten.id, name: "Zweite", sortierung: 1, tag: tag),
            heute: tag
        )
        try await repo.speichern(
            unterkategorie(elternKategorieID: kategorieA.metadaten.id, name: "Erste", sortierung: 0, tag: tag),
            heute: tag
        )
        try await repo.speichern(
            unterkategorie(elternKategorieID: kategorieB.metadaten.id, name: "Andere Kategorie", tag: tag),
            heute: tag
        )
        let archiviert = try await repo.speichern(erste.archivieren(), heute: tag)

        let aktive = try await repo.fuerKategorie(kategorieA.metadaten.id, einschliesslichArchivierter: false)
        #expect(aktive.map(\.name) == ["Erste"])

        let alle = try await repo.fuerKategorie(kategorieA.metadaten.id, einschliesslichArchivierter: true)
        #expect(alle.map(\.name) == ["Erste", "Zweite"])
        _ = archiviert
    }

    @Test("loeschen lehnt eine durch eine Ausgabe referenzierte Unterkategorie ab")
    func testLoeschenReferenziert() async throws {
        let speicher = try neuerSpeicher()
        let unterkategorieRepo: any UnterkategorieRepository = speicher
        let ausgabeRepo: any AusgabeRepository = speicher
        let tag = try heute()
        let kategorie = try await neueKategorie(name: "Lebensmittel", tag: tag, speicher: speicher)
        let angelegt = try await unterkategorieRepo.speichern(
            unterkategorie(elternKategorieID: kategorie.metadaten.id, name: "Getränke", tag: tag),
            heute: tag
        )

        let ausgabe = try Ausgabe(
            metadaten: try testMetadaten(tag: tag),
            betrag: try Geldbetrag(cent: 250),
            datum: tag,
            heute: tag,
            kategorieID: kategorie.metadaten.id,
            unterkategorieID: angelegt.metadaten.id
        )
        try await ausgabeRepo.speichern(ausgabe, heute: tag)

        await #expect(throws: StammdatenLoeschFehler.nochReferenziert) {
            try await unterkategorieRepo.loeschen(unterkategorieID: angelegt.metadaten.id)
        }
    }
}
