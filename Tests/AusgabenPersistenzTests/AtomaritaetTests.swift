import AusgabenDomain
import AusgabenPersistenz
import Foundation
import Testing

/// Prüft die in `docs/architecture/repository-vertraege.md` verbindlich geforderte Atomarität von
/// Entitätsschreiben und `Installationszustand.lokalerZaehler` (ADR-003, ADR-009 §4.3) über
/// fachliche Validierungsfehler, die laut Implementierung **vor** jeder Kontextmutation geworfen
/// werden – der Installationszustand darf davon unberührt bleiben.
///
/// Für den ergänzenden Fall eines tatsächlichen `ModelContext.save()`-Fehlschlags (der über eine
/// fachliche Validierung hinausgeht) siehe `TransaktionsFehlerinjektionTests.swift`: Dort erzwingt
/// eine `@testable`-Fehlerinjektion (`SwiftDataSpeicher.naechsterTestFehlerBeimSpeichern`) einen
/// `save()`-Fehlschlag gezielt nach einer bereits erfolgten Kontextmutation, was hier – bei rein
/// fachlichen Ablehnungen vor jeder Mutation – nicht geprüft wird.
@Suite("Atomarität von Entität und Installationszustand")
struct AtomaritaetTests {
    private func heute() throws -> Kalendertag { try Kalendertag(jahr: 2026, monat: 8, tag: 13) }

    @Test("Ein abgelehnter doppelter Unterkategorie-Name lässt den Installationszustand unverändert")
    func testDoppelterNameLaesstZaehlerUnveraendert() async throws {
        let speicher = try neuerSpeicher()
        let kategorieRepo: any KategorieRepository = speicher
        let unterkategorieRepo: any UnterkategorieRepository = speicher
        let tag = try heute()

        let kategorie = try await kategorieRepo.speichern(
            try Kategorie(metadaten: try testMetadaten(tag: tag), name: "Lebensmittel", sortierung: 0),
            heute: tag
        )
        try await unterkategorieRepo.speichern(
            try Unterkategorie(
                metadaten: try testMetadaten(tag: tag),
                elternKategorieID: kategorie.metadaten.id,
                name: "Getränke",
                sortierung: 0
            ),
            heute: tag
        )
        let zustandVorFehlversuch = try await speicher.lesen()

        await #expect(throws: UnterkategorieSpeichernFehler.nameBereitsVergeben) {
            try await unterkategorieRepo.speichern(
                try Unterkategorie(
                    metadaten: try testMetadaten(tag: tag),
                    elternKategorieID: kategorie.metadaten.id,
                    name: "Getränke",
                    sortierung: 1
                ),
                heute: tag
            )
        }

        let zustandNachFehlversuch = try await speicher.lesen()
        #expect(zustandNachFehlversuch.lokalerZaehler == zustandVorFehlversuch.lokalerZaehler)
    }

    @Test("Eine abgelehnte Löschung wegen bestehender Referenz ändert weder Zähler noch Bestand")
    func testAbgelehnteLoeschungAendertNichts() async throws {
        let speicher = try neuerSpeicher()
        let kategorieRepo: any KategorieRepository = speicher
        let ausgabeRepo: any AusgabeRepository = speicher
        let tag = try heute()

        let kategorie = try await kategorieRepo.speichern(
            try Kategorie(metadaten: try testMetadaten(tag: tag), name: "Lebensmittel", sortierung: 0),
            heute: tag
        )
        try await ausgabeRepo.speichern(
            try Ausgabe(
                metadaten: try testMetadaten(tag: tag),
                betrag: try Geldbetrag(cent: 500),
                datum: tag,
                heute: tag,
                kategorieID: kategorie.metadaten.id
            ),
            heute: tag
        )
        let zustandVorFehlversuch = try await speicher.lesen()

        await #expect(throws: StammdatenLoeschFehler.nochReferenziert) {
            try await kategorieRepo.loeschen(kategorieID: kategorie.metadaten.id)
        }

        let zustandNachFehlversuch = try await speicher.lesen()
        #expect(zustandNachFehlversuch.lokalerZaehler == zustandVorFehlversuch.lokalerZaehler)
        #expect(try await kategorieRepo.finden(id: kategorie.metadaten.id) != nil)
    }

    @Test("Jeder erfolgreiche Schreibvorgang hebt den Zähler auf mindestens die vergebene Revision an")
    func testZaehlerDecktVergebeneRevisionenAb() async throws {
        let speicher = try neuerSpeicher()
        let ausgabeRepo: any AusgabeRepository = speicher
        let tag = try heute()

        let erste = try await ausgabeRepo.speichern(
            try Ausgabe(
                metadaten: try testMetadaten(tag: tag),
                betrag: try Geldbetrag(cent: 100),
                datum: tag,
                heute: tag,
                kategorieID: UUID()
            ),
            heute: tag
        )
        let zweite = try await ausgabeRepo.speichern(
            try Ausgabe(
                metadaten: try testMetadaten(tag: tag),
                betrag: try Geldbetrag(cent: 200),
                datum: tag,
                heute: tag,
                kategorieID: UUID()
            ),
            heute: tag
        )

        let zustand = try await speicher.lesen()
        #expect(zustand.lokalerZaehler >= erste.metadaten.aenderungskennung.revision)
        #expect(zustand.lokalerZaehler >= zweite.metadaten.aenderungskennung.revision)
        #expect(zustand.lokalerZaehler == zweite.metadaten.aenderungskennung.revision)
    }
}
