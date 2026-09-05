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

    // MARK: - Stopp-D-Nachbesserung (P9.1 Schritt 10): sortiereHaendlerMitTieBreak

    /// Feste UUIDs (analog `SchnellhaendlerTests.festeIDNiedriger`/`festeIDHoeher`) statt zufälliger
    /// `testMetadaten()`-IDs: Der Tie-Break bei identischem Anzeigenamen muss unabhängig von der
    /// Einfügereihenfolge und über mehrere Prozessläufe deterministisch nach `id.uuidString`
    /// aufsteigend sortieren – ein zufällig erzeugtes UUID-Paar könnte diesen Fall nicht wiederholbar
    /// nachweisen.
    private static let festeIDNiedriger = UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1))
    private static let festeIDHoeher = UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2))

    @Test("alle(...): Tie-Break bei identischem Anzeigenamen ist deterministisch nach id.uuidString")
    func testAlleTieBreakBeiGleichemAnzeigenameIstDeterministisch() async throws {
        let speicher = try neuerSpeicher()
        let repo: any HaendlerRepository = speicher
        let tag = try heute()

        // Bewusst in umgekehrter (höhere ID zuerst) Reihenfolge angelegt – die Ausgabereihenfolge
        // darf sich daraus nicht ergeben, ausschließlich aus dem `id.uuidString`-Vergleich.
        try await repo.speichern(
            Haendler(metadaten: try testMetadaten(id: Self.festeIDHoeher, tag: tag), anzeigename: "Gleich"),
            heute: tag
        )
        try await repo.speichern(
            Haendler(metadaten: try testMetadaten(id: Self.festeIDNiedriger, tag: tag), anzeigename: "Gleich"),
            heute: tag
        )

        let alle = try await repo.alle(einschliesslichArchivierter: true)
        #expect(alle.map(\.metadaten.id) == [Self.festeIDNiedriger, Self.festeIDHoeher])
    }

    /// Ergebnisgleichheit der optimierten Sortierung (`sortiereHaendlerMitTieBreak`, Werttyp-Extraktion
    /// statt direktem `@Model`-Zugriff im Komparator) gegen eine unabhängig im Test berechnete
    /// Erwartung: eine Mischung aus eindeutigen Namen, einem echten Tie-Break-Paar und archivierten
    /// Zeilen, absichtlich in nicht-sortierter Reihenfolge angelegt.
    @Test("alle(...): Ergebnis entspricht bei gemischtem Bestand der unabhängig erwarteten Sortierung")
    func testAlleErgebnisgleichheitBeiGemischtemBestand() async throws {
        let speicher = try neuerSpeicher()
        let repo: any HaendlerRepository = speicher
        let tag = try heute()

        try await repo.speichern(haendler(name: "Rewe", tag: tag), heute: tag)
        try await repo.speichern(haendler(name: "Aldi", tag: tag), heute: tag)
        let lidl = try await repo.speichern(haendler(name: "Lidl", tag: tag), heute: tag)
        try await repo.speichern(lidl.archivieren(), heute: tag)
        try await repo.speichern(
            Haendler(metadaten: try testMetadaten(id: Self.festeIDHoeher, tag: tag), anzeigename: "Netto"),
            heute: tag
        )
        try await repo.speichern(
            Haendler(metadaten: try testMetadaten(id: Self.festeIDNiedriger, tag: tag), anzeigename: "Netto"),
            heute: tag
        )

        let aktive = try await repo.alle(einschliesslichArchivierter: false)
        #expect(aktive.map(\.anzeigename) == ["Aldi", "Netto", "Netto", "Rewe"])
        // Innerhalb des "Netto"-Tie-Breaks: niedrigere ID zuerst.
        let nettoIndizes = aktive.enumerated().filter { $0.element.anzeigename == "Netto" }.map(\.offset)
        #expect(nettoIndizes.count == 2)
        #expect(aktive[nettoIndizes[0]].metadaten.id == Self.festeIDNiedriger)
        #expect(aktive[nettoIndizes[1]].metadaten.id == Self.festeIDHoeher)

        let alle = try await repo.alle(einschliesslichArchivierter: true)
        #expect(alle.map(\.anzeigename) == ["Aldi", "Lidl", "Netto", "Netto", "Rewe"])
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

    // MARK: - T-15: speichern lehnt eine unbekannte Standardkategorie ab (Persistenzbeleg)

    /// Denselben Fall prüft `HaendlerRepositoryVertragsTests` gegen `SpeicherFake`. Beide
    /// Implementierungen müssen sich gleich verhalten (E-1) – dieser Test ist der Beleg für die
    /// echte `SwiftDataSpeicher`-Umsetzung, wie von der Akzeptanzmatrix unter „10.2 Persistenz"
    /// verlangt.
    @Test("T-15: speichern lehnt eine unbekannte Standardkategorie gegen echte Persistenz ab")
    func testSpeichernLehntUnbekannteStandardkategorieAbPersistenz() async throws {
        let speicher = try neuerSpeicher()
        let repo: any HaendlerRepository = speicher
        let tag = try heute()
        let versuch = try Haendler(
            metadaten: try testMetadaten(tag: tag),
            anzeigename: "Edeka",
            standardKategorieID: UUID()
        )
        await #expect(throws: HaendlerSpeichernFehler.standardKategorieUnbekannt) {
            try await repo.speichern(versuch, heute: tag)
        }
        #expect(try await repo.finden(id: versuch.metadaten.id) == nil)
    }

    // MARK: - T-16: Schnellzugriffs-Kandidatenfilter gegen echte Persistenz (I-2)

    @Test("T-16: Der Kandidatenfilter berücksichtigt archivierte Kategorie und archivierten Händler")
    func testSchnellzugriffsKandidatenfilterGegenPersistenz() async throws {
        let speicher = try neuerSpeicher()
        let haendlerRepo: any HaendlerRepository = speicher
        let kategorieRepo: any KategorieRepository = speicher
        let tag = try heute()

        let aktiveKategorie = try await kategorieRepo.speichern(
            Kategorie(metadaten: try testMetadaten(tag: tag), name: "Lebensmittel", sortierung: 0),
            heute: tag
        )
        let archivierteKategorie = try await kategorieRepo.speichern(
            try Kategorie(metadaten: try testMetadaten(tag: tag), name: "Freizeit", sortierung: 1).archivieren(),
            heute: tag
        )

        let gueltigerKandidat = try await haendlerRepo.speichern(
            Haendler(
                metadaten: try testMetadaten(tag: tag), anzeigename: "Edeka",
                standardKategorieID: aktiveKategorie.metadaten.id
            ),
            heute: tag
        )
        let ohneStandardkategorie = try await haendlerRepo.speichern(
            Haendler(metadaten: try testMetadaten(tag: tag), anzeigename: "Rewe"), heute: tag
        )
        let mitArchivierterKategorie = try await haendlerRepo.speichern(
            Haendler(
                metadaten: try testMetadaten(tag: tag), anzeigename: "Aldi",
                standardKategorieID: archivierteKategorie.metadaten.id
            ),
            heute: tag
        )
        let archivierterHaendlerMitGueltigerKategorie = try await haendlerRepo.speichern(
            Haendler(
                metadaten: try testMetadaten(tag: tag), anzeigename: "Lidl",
                standardKategorieID: aktiveKategorie.metadaten.id
            ).archivieren(),
            heute: tag
        )

        // Die Kandidatenprüfung selbst kennt keine Persistenz – der Aufrufer löst die
        // Standardkategorie einmalig gegen den geladenen Bestand auf (Doku `istSchnellzugriffsKandidat`).
        let alleHaendler = try await haendlerRepo.alle(einschliesslichArchivierter: true)
        let alleKategorien = try await kategorieRepo.alle(einschliesslichArchivierter: true)
        func kandidat(_ haendler: Haendler) -> Bool {
            haendler.istSchnellzugriffsKandidat(
                standardKategorie: alleKategorien.first { $0.metadaten.id == haendler.standardKategorieID }
            )
        }

        #expect(kandidat(alleHaendler.first { $0.metadaten.id == gueltigerKandidat.metadaten.id }!))
        #expect(!kandidat(alleHaendler.first { $0.metadaten.id == ohneStandardkategorie.metadaten.id }!))
        #expect(!kandidat(alleHaendler.first { $0.metadaten.id == mitArchivierterKategorie.metadaten.id }!))
        #expect(
            !kandidat(alleHaendler.first { $0.metadaten.id == archivierterHaendlerMitGueltigerKategorie.metadaten.id }!)
        )
    }
}
