import AusgabenDomain
import Foundation
import Testing

/// Vertragstests für `UnterkategorieRepository`, ausgeführt gegen den Test-Doppelgänger `SpeicherFake`.
@Suite("UnterkategorieRepository – Vertrag")
struct UnterkategorieRepositoryVertragsTests {

    private func heute() throws -> Kalendertag {
        try Kalendertag(jahr: 2026, monat: 8, tag: 13)
    }

    @Test("fuerKategorie liefert nur Unterkategorien der gegebenen Elternkategorie")
    func testFuerKategorieLiefertNurEigeneUnterkategorien() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        let elternA = UUID()
        let elternB = UUID()

        let unterA = try Unterkategorie(
            metadaten: try testMetadaten(),
            elternKategorieID: elternA,
            name: "Café",
            sortierung: 0
        )
        let unterB = try Unterkategorie(
            metadaten: try testMetadaten(),
            elternKategorieID: elternB,
            name: "Restaurant",
            sortierung: 0
        )
        _ = try await speicher.speichern(unterA, heute: tag)
        _ = try await speicher.speichern(unterB, heute: tag)

        let ergebnis = try await speicher.fuerKategorie(elternA, einschliesslichArchivierter: true)
        #expect(ergebnis.map(\.name) == ["Café"])
    }

    @Test("Speichern mit doppeltem Namen innerhalb derselben Elternkategorie wirft nameBereitsVergeben")
    func testDoppelterNameInDerselbenElternkategorieWirftFehler() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        let elternID = UUID()

        let erste = try Unterkategorie(
            metadaten: try testMetadaten(),
            elternKategorieID: elternID,
            name: "Café",
            sortierung: 0
        )
        _ = try await speicher.speichern(erste, heute: tag)

        let zweite = try Unterkategorie(
            metadaten: try testMetadaten(),
            elternKategorieID: elternID,
            name: "Café",
            sortierung: 1
        )

        await #expect(throws: UnterkategorieSpeichernFehler.nameBereitsVergeben) {
            try await speicher.speichern(zweite, heute: tag)
        }
    }

    @Test("Gleicher Name unter verschiedenen Elternkategorien ist erlaubt")
    func testGleicherNameUnterschiedlicherElternErlaubt() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()

        let erste = try Unterkategorie(
            metadaten: try testMetadaten(),
            elternKategorieID: UUID(),
            name: "Café",
            sortierung: 0
        )
        let zweite = try Unterkategorie(
            metadaten: try testMetadaten(),
            elternKategorieID: UUID(),
            name: "Café",
            sortierung: 0
        )
        _ = try await speicher.speichern(erste, heute: tag)
        let gespeichert = try await speicher.speichern(zweite, heute: tag)
        #expect(gespeichert.name == "Café")
    }

    @Test("Erneutes Speichern derselben Unterkategorie unter demselben Namen löst keinen Fehler aus")
    func testErneutesSpeichernDerselbenUnterkategorieOhneFehler() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        let angelegt = try await speicher.speichern(
            Unterkategorie(metadaten: try testMetadaten(), elternKategorieID: UUID(), name: "Café", sortierung: 0),
            heute: tag
        )
        let geaendert = try Unterkategorie(
            metadaten: angelegt.metadaten,
            elternKategorieID: angelegt.elternKategorieID,
            name: "Café",
            symbol: "cup.and.saucer",
            sortierung: 0
        )
        let gespeichert = try await speicher.speichern(geaendert, heute: tag)
        #expect(gespeichert.symbol == "cup.and.saucer")
    }

    @Test("loeschen einer referenzierten Unterkategorie wirft nochReferenziert")
    func testLoeschenReferenzierterUnterkategorieWirftFehler() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        let unterkategorie = try await speicher.speichern(
            Unterkategorie(metadaten: try testMetadaten(), elternKategorieID: UUID(), name: "Café", sortierung: 0),
            heute: tag
        )
        let ausgabe = try Ausgabe(
            metadaten: try testMetadaten(),
            betrag: try Geldbetrag(cent: 500),
            datum: tag,
            heute: tag,
            kategorieID: UUID(),
            unterkategorieID: unterkategorie.metadaten.id
        )
        _ = try await speicher.speichern(ausgabe, heute: tag)

        await #expect(throws: StammdatenLoeschFehler.nochReferenziert) {
            try await speicher.loeschen(unterkategorieID: unterkategorie.metadaten.id)
        }
    }

    @Test("loeschen entfernt eine unreferenzierte Unterkategorie")
    func testLoeschenEntferntUnreferenzierteUnterkategorie() async throws {
        let speicher = SpeicherFake()
        let repo: any UnterkategorieRepository = speicher
        let tag = try heute()
        let unterkategorie = try await speicher.speichern(
            Unterkategorie(metadaten: try testMetadaten(), elternKategorieID: UUID(), name: "Café", sortierung: 0),
            heute: tag
        )
        try await speicher.loeschen(unterkategorieID: unterkategorie.metadaten.id)
        let gefunden = try await repo.finden(id: unterkategorie.metadaten.id)
        #expect(gefunden == nil)
    }
}
