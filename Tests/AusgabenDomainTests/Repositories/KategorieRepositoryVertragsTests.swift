import AusgabenDomain
import Foundation
import Testing

/// Vertragstests für `KategorieRepository`, ausgeführt gegen den Test-Doppelgänger `SpeicherFake`.
@Suite("KategorieRepository – Vertrag")
struct KategorieRepositoryVertragsTests {

    private func heute() throws -> Kalendertag {
        try Kalendertag(jahr: 2026, monat: 8, tag: 13)
    }

    private func neueKategorie(name: String = "Lebensmittel") throws -> Kategorie {
        try Kategorie(metadaten: try testMetadaten(), name: name, sortierung: 0)
    }

    @Test("finden liefert nil für eine unbekannte ID")
    func testFindenLiefertNilFuerUnbekannteID() async throws {
        let speicher = SpeicherFake()
        let repo: any KategorieRepository = speicher
        let gefunden = try await repo.finden(id: UUID())
        #expect(gefunden == nil)
    }

    @Test("Neu angelegte Kategorie erhält Revision 1 und erstelltAm = heute")
    func testNeuanlageErhaeltRevisionEins() async throws {
        let speicher = SpeicherFake()
        let repo: any KategorieRepository = speicher
        let tag = try heute()
        let gespeichert = try await speicher.speichern(neueKategorie(), heute: tag)
        #expect(gespeichert.metadaten.aenderungskennung.revision == 1)
        #expect(gespeichert.metadaten.erstelltAm == tag)
        let gefunden = try await repo.finden(id: gespeichert.metadaten.id)
        #expect(gefunden == gespeichert)
    }

    @Test("Erneutes Speichern erhöht die Revision und erhält erstelltAm")
    func testErneutesSpeichernErhoehtRevision() async throws {
        let speicher = SpeicherFake()
        let angelegtAm = try heute()
        let bearbeitetAm = try Kalendertag(jahr: 2026, monat: 8, tag: 20)
        let angelegt = try await speicher.speichern(neueKategorie(), heute: angelegtAm)

        let geaendert = try Kategorie(
            metadaten: angelegt.metadaten,
            name: "Lebensmittel & Getränke",
            sortierung: angelegt.sortierung
        )
        let gespeichert = try await speicher.speichern(geaendert, heute: bearbeitetAm)

        #expect(gespeichert.metadaten.aenderungskennung.revision == 2)
        #expect(gespeichert.metadaten.erstelltAm == angelegtAm)
        #expect(gespeichert.metadaten.geaendertAm == bearbeitetAm)
        #expect(gespeichert.name == "Lebensmittel & Getränke")
    }

    @Test("alle(einschliesslichArchivierter: false) blendet archivierte Kategorien aus")
    func testAlleBlendetArchivierteAus() async throws {
        let speicher = SpeicherFake()
        let repo: any KategorieRepository = speicher
        let tag = try heute()
        let aktiv = try await speicher.speichern(neueKategorie(name: "Freizeit"), heute: tag)
        let archiviertBasis = try await speicher.speichern(neueKategorie(name: "Sonstiges Alt"), heute: tag)
        _ = try await speicher.speichern(archiviertBasis.archivieren(), heute: tag)

        let nurAktive = try await repo.alle(einschliesslichArchivierter: false)
        let alle = try await repo.alle(einschliesslichArchivierter: true)

        #expect(nurAktive.map(\.metadaten.id) == [aktiv.metadaten.id])
        #expect(Set(alle.map(\.metadaten.id)) == Set([aktiv.metadaten.id, archiviertBasis.metadaten.id]))
    }

    @Test("loeschen entfernt eine unreferenzierte Kategorie")
    func testLoeschenEntferntUnreferenzierteKategorie() async throws {
        let speicher = SpeicherFake()
        let repo: any KategorieRepository = speicher
        let kategorie = try await speicher.speichern(neueKategorie(), heute: heute())
        try await speicher.loeschen(kategorieID: kategorie.metadaten.id)
        let gefunden = try await repo.finden(id: kategorie.metadaten.id)
        #expect(gefunden == nil)
    }

    @Test("loeschen einer referenzierten Kategorie wirft nochReferenziert")
    func testLoeschenReferenzierterKategorieWirftFehler() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        let kategorie = try await speicher.speichern(neueKategorie(), heute: tag)
        let ausgabe = try Ausgabe(
            metadaten: try testMetadaten(),
            betrag: try Geldbetrag(cent: 500),
            datum: tag,
            heute: tag,
            kategorieID: kategorie.metadaten.id
        )
        _ = try await speicher.speichern(ausgabe, heute: tag)

        await #expect(throws: StammdatenLoeschFehler.nochReferenziert) {
            try await speicher.loeschen(kategorieID: kategorie.metadaten.id)
        }
    }

    @Test("loeschen einer durch eine Unterkategorie referenzierten Kategorie wirft nochReferenziert")
    func testLoeschenDurchUnterkategorieReferenzierterKategorieWirftFehler() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        let kategorie = try await speicher.speichern(neueKategorie(), heute: tag)
        let unterkategorie = try Unterkategorie(
            metadaten: try testMetadaten(),
            elternKategorieID: kategorie.metadaten.id,
            name: "Café",
            sortierung: 0
        )
        _ = try await speicher.speichern(unterkategorie, heute: tag)

        await #expect(throws: StammdatenLoeschFehler.nochReferenziert) {
            try await speicher.loeschen(kategorieID: kategorie.metadaten.id)
        }
    }

    /// P9.1 (E-1), Opus-Befund B-7: Auch ein Händler mit dieser `standardKategorieID` sperrt das
    /// Löschen – dieselbe Zusicherung prüft `HaendlerStandardkategorieUndLogoPersistenzTests` gegen die
    /// SwiftData-Umsetzung.
    @Test("loeschen einer als Händler-Standardkategorie referenzierten Kategorie wirft nochReferenziert")
    func testLoeschenDurchHaendlerStandardkategorieReferenzierterKategorieWirftFehler() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        let kategorie = try await speicher.speichern(neueKategorie(), heute: tag)
        let haendler = try await speicher.speichern(
            Haendler(
                metadaten: try testMetadaten(),
                anzeigename: "Edeka",
                standardKategorieID: kategorie.metadaten.id
            ),
            heute: tag
        )

        await #expect(throws: StammdatenLoeschFehler.nochReferenziert) {
            try await speicher.loeschen(kategorieID: kategorie.metadaten.id)
        }

        // Nach dem Lösen des Verweises ist sie löschbar.
        _ = try await speicher.speichern(
            Haendler(metadaten: haendler.metadaten, anzeigename: haendler.anzeigename),
            heute: tag
        )
        try await speicher.loeschen(kategorieID: kategorie.metadaten.id)
        let repo: any KategorieRepository = speicher
        #expect(try await repo.finden(id: kategorie.metadaten.id) == nil)
    }
}
