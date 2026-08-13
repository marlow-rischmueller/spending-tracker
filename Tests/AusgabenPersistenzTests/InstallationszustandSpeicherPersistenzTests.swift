import AusgabenDomain
import AusgabenPersistenz
import Foundation
import Testing

@Suite("InstallationszustandSpeicher – Persistenz")
struct InstallationszustandSpeicherPersistenzTests {
    private func heute() throws -> Kalendertag { try Kalendertag(jahr: 2026, monat: 8, tag: 13) }

    @Test("Die allererste Ausführung erzeugt eine neue geraeteID und einen Zähler von 0")
    func testErsteAusfuehrungErzeugtNeuenZustand() async throws {
        let speicher = try neuerSpeicher()
        let zustand = try await speicher.lesen()
        #expect(zustand.lokalerZaehler == 0)
    }

    @Test("schreiben persistiert den Installationszustand vollständig")
    func testSchreibenPersistiertVollstaendig() async throws {
        let speicher = try neuerSpeicher()
        let neueGeraeteID = UUID()
        try await speicher.schreiben(Installationszustand(geraeteID: neueGeraeteID, lokalerZaehler: 42))

        let gelesen = try await speicher.lesen()
        #expect(gelesen.geraeteID == neueGeraeteID)
        #expect(gelesen.lokalerZaehler == 42)
    }

    @Test("Zwei aufeinanderfolgende lokale Änderungen erhöhen den Zähler monoton")
    func testZaehlerErhoehtSichMonoton() async throws {
        let speicher = try neuerSpeicher()
        let kategorieRepo: any KategorieRepository = speicher
        let tag = try heute()

        try await kategorieRepo.speichern(
            try Kategorie(metadaten: try testMetadaten(tag: tag), name: "Erste", sortierung: 0),
            heute: tag
        )
        let nachErster = try await speicher.lesen()
        #expect(nachErster.lokalerZaehler == 1)

        try await kategorieRepo.speichern(
            try Kategorie(metadaten: try testMetadaten(tag: tag), name: "Zweite", sortierung: 1),
            heute: tag
        )
        let nachZweiter = try await speicher.lesen()
        #expect(nachZweiter.lokalerZaehler == 2)
    }
}
