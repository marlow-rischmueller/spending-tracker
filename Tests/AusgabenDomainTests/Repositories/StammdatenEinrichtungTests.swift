import AusgabenDomain
import Foundation
import Testing

/// Tests für `StammdatenEinrichtung` (F-01), ausgeführt gegen den Test-Doppelgänger `SpeicherFake`.
@Suite("StammdatenEinrichtung")
struct StammdatenEinrichtungTests {

    private func heute() throws -> Kalendertag {
        try Kalendertag(jahr: 2026, monat: 8, tag: 14)
    }

    @Test("Legt bei leerem Bestand genau die neun Standardkategorien in Reihenfolge an")
    func testLegtStandardkategorienAn() async throws {
        let speicher = SpeicherFake()
        let repo: any KategorieRepository = speicher
        let dienst = StammdatenEinrichtung(kategorieRepository: repo)

        let angelegt = try await dienst.standardkategorienSicherstellen(heute: heute())

        #expect(angelegt.map(\.name) == StandardKategorien.alle.map(\.name))
        #expect(angelegt.map(\.sortierung) == Array(0..<StandardKategorien.alle.count))
        #expect(angelegt.filter(\.istSystemkategorie).map(\.name) == ["Sonstiges"])
        #expect(angelegt.allSatisfy { !$0.archiviert })
    }

    @Test("Sonstiges ist als einzige Kategorie eine Systemkategorie und nicht archivierbar")
    func testSonstigesIstSystemkategorie() async throws {
        let speicher = SpeicherFake()
        let repo: any KategorieRepository = speicher
        let dienst = StammdatenEinrichtung(kategorieRepository: repo)

        let angelegt = try await dienst.standardkategorienSicherstellen(heute: heute())
        let sonstiges = try #require(angelegt.first { $0.name == "Sonstiges" })

        #expect(sonstiges.istSystemkategorie)
        #expect(throws: KategorieFehler.systemkategorieNichtArchivierbar) {
            _ = try sonstiges.archivieren()
        }
    }

    @Test("Ist idempotent: wiederholter Aufruf erzeugt keine Duplikate")
    func testIstIdempotent() async throws {
        let speicher = SpeicherFake()
        let repo: any KategorieRepository = speicher
        let dienst = StammdatenEinrichtung(kategorieRepository: repo)

        let ersterAufruf = try await dienst.standardkategorienSicherstellen(heute: heute())
        let zweiterAufruf = try await dienst.standardkategorienSicherstellen(heute: heute())

        #expect(Set(zweiterAufruf.map(\.metadaten.id)) == Set(ersterAufruf.map(\.metadaten.id)))
        let bestand = try await repo.alle(einschliesslichArchivierter: true)
        #expect(bestand.count == StandardKategorien.alle.count)
    }

    @Test("Ist bei bereits vorhandenem, abweichendem Bestand ein No-op")
    func testNoOpBeiVorhandenemBestand() async throws {
        let speicher = SpeicherFake()
        let repo: any KategorieRepository = speicher
        let tag = try heute()
        let vorhanden = try await speicher.speichern(
            Kategorie(metadaten: try testMetadaten(), name: "Eigene Kategorie", sortierung: 0),
            heute: tag
        )
        let dienst = StammdatenEinrichtung(kategorieRepository: repo)

        let ergebnis = try await dienst.standardkategorienSicherstellen(heute: tag)

        #expect(ergebnis.map(\.metadaten.id) == [vorhanden.metadaten.id])
        let bestand = try await repo.alle(einschliesslichArchivierter: true)
        #expect(bestand.count == 1)
    }
}
