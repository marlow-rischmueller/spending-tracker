import AusgabenDomain
import Foundation
import Testing

/// Tests für `StammdatenEinrichtung` (F-01), ausgeführt gegen den Test-Doppelgänger `SpeicherFake`.
///
/// Diese Suite prüft die Orchestrierungslogik (welche Kategorien/Zahlungsquellen werden gebaut, in
/// welcher Reihenfolge/`sortierung`, Idempotenz). Die eigentliche Atomaritätszusicherung von
/// `ErsteinrichtungAbschluss` – dass ein Speicherfehler nie einen Teilbestand hinterlässt – prüft
/// `SpeicherFake` nicht (siehe Dokumentation dort); dafür ist
/// `Tests/AusgabenPersistenzTests/ErsteinrichtungAbschlussPersistenzTests.swift` gegen die echte
/// SwiftData-Umsetzung mit gezielter Fehlerinjektion zuständig.
@Suite("StammdatenEinrichtung")
struct StammdatenEinrichtungTests {

    private func heute() throws -> Kalendertag {
        try Kalendertag(jahr: 2026, monat: 8, tag: 14)
    }

    private func dienst(_ speicher: SpeicherFake) -> StammdatenEinrichtung {
        let abschluss: any ErsteinrichtungAbschluss = speicher
        return StammdatenEinrichtung(abschluss: abschluss)
    }

    @Test("Legt bei leerem Bestand genau die neun Standardkategorien in Reihenfolge an")
    func testLegtStandardkategorienAn() async throws {
        let speicher = SpeicherFake()
        let repo: any KategorieRepository = speicher

        let hatEingerichtet = try await dienst(speicher).abschliessen(zahlungsquellen: [], heute: heute())

        #expect(hatEingerichtet)
        // `alle(...)` liefert aufsteigend nach `sortierung` (SpeicherFake wie SwiftDataSpeicher) – die
        // Paarung Name ↔ `sortierung` ist die eigentliche Anforderung aus `StandardKategorien.swift`
        // („Reihenfolge ist zugleich die vorgegebene sortierung"), nicht nur die Namensmenge.
        let angelegt = try await repo.alle(einschliesslichArchivierter: true)
        #expect(angelegt.map(\.name) == StandardKategorien.alle.map(\.name))
        #expect(angelegt.map(\.sortierung) == Array(0..<StandardKategorien.alle.count))
        #expect(angelegt.filter(\.istSystemkategorie).map(\.name) == ["Sonstiges"])
        #expect(angelegt.allSatisfy { !$0.archiviert })
    }

    @Test("Legt zusätzlich die übergebenen Zahlungsquellen ohne Duplikate an")
    func testLegtZahlungsquellenAn() async throws {
        let speicher = SpeicherFake()
        let kategorieRepo: any KategorieRepository = speicher
        let zahlungsquelleRepo: any ZahlungsquelleRepository = speicher
        let eingaben = [
            StammdatenEinrichtung.ZahlungsquelleEingabe(name: "Girokonto"),
            StammdatenEinrichtung.ZahlungsquelleEingabe(name: "Bargeld", symbol: "banknote"),
        ]

        try await dienst(speicher).abschliessen(zahlungsquellen: eingaben, heute: heute())

        let kategorien = try await kategorieRepo.alle(einschliesslichArchivierter: true)
        #expect(kategorien.map(\.name) == StandardKategorien.alle.map(\.name))

        let zahlungsquellen = try await zahlungsquelleRepo.alle(einschliesslichArchivierter: true)
        #expect(zahlungsquellen.map(\.name) == ["Girokonto", "Bargeld"])
        #expect(Set(zahlungsquellen.map(\.metadaten.id)).count == 2)
        #expect(zahlungsquellen.first { $0.name == "Bargeld" }?.symbol == "banknote")
    }

    @Test("Sonstiges ist als einzige Kategorie eine Systemkategorie und nicht archivierbar")
    func testSonstigesIstSystemkategorie() async throws {
        let speicher = SpeicherFake()
        let repo: any KategorieRepository = speicher

        try await dienst(speicher).abschliessen(zahlungsquellen: [], heute: heute())
        let angelegt = try await repo.alle(einschliesslichArchivierter: true)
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

        let ersterAufruf = try await dienst(speicher).abschliessen(zahlungsquellen: [], heute: heute())
        let bestandNachErstemAufruf = try await repo.alle(einschliesslichArchivierter: true)

        let zweiterAufruf = try await dienst(speicher).abschliessen(zahlungsquellen: [], heute: heute())
        let bestandNachZweitemAufruf = try await repo.alle(einschliesslichArchivierter: true)

        #expect(ersterAufruf)
        #expect(!zweiterAufruf)
        #expect(bestandNachZweitemAufruf.map(\.metadaten.id) == bestandNachErstemAufruf.map(\.metadaten.id))
        #expect(bestandNachZweitemAufruf.count == StandardKategorien.alle.count)
    }

    @Test("Reicht istStandard nur für Eingaben weiter, die es ausdrücklich anfordern (P9.1 Schritt 5)")
    func testGibtIstStandardNurFuerAusdruecklichAngeforderteEingabenWeiter() async throws {
        let speicher = SpeicherFake()
        let zahlungsquelleRepo: any ZahlungsquelleRepository = speicher
        let eingaben = [
            StammdatenEinrichtung.ZahlungsquelleEingabe(name: "Bar", istStandard: true),
            StammdatenEinrichtung.ZahlungsquelleEingabe(name: "Girokonto"),
        ]

        try await dienst(speicher).abschliessen(zahlungsquellen: eingaben, heute: heute())

        let zahlungsquellen = try await zahlungsquelleRepo.alle(einschliesslichArchivierter: true)
        #expect(zahlungsquellen.first { $0.name == "Bar" }?.istStandard == true)
        #expect(
            zahlungsquellen.first { $0.name == "Girokonto" }?.istStandard == false,
            "Eine Eingabe ohne istStandard bleibt unmarkiert – unverändertes Verhalten bestehender Aufrufer."
        )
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

        let hatEingerichtet = try await dienst(speicher).abschliessen(zahlungsquellen: [], heute: tag)

        #expect(!hatEingerichtet)
        let bestand = try await repo.alle(einschliesslichArchivierter: true)
        #expect(bestand.map(\.metadaten.id) == [vorhanden.metadaten.id])
    }
}
