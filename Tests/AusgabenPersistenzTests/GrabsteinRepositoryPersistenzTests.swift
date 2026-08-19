import AusgabenDomain
import Foundation
import Testing

@testable import AusgabenPersistenz

/// Persistenztests für `endgueltigLoeschen(ausgabeID:heute:)` (P6, Invariante 1) – Atomarität,
/// Fehlerinjektion, Fehler bei einer Ausgabe außerhalb des Papierkorbs.
@Suite("GrabsteinRepository – Persistenz")
struct GrabsteinRepositoryPersistenzTests {
    private func heute() throws -> Kalendertag { try Kalendertag(jahr: 2026, monat: 8, tag: 30) }

    private func kategorieID(_ speicher: SwiftDataSpeicher, tag: Kalendertag) async throws -> UUID {
        let kategorieRepository: any KategorieRepository = speicher
        let angelegt = try await kategorieRepository.speichern(
            Kategorie(metadaten: .neuAngelegt(heute: tag), name: "Lebensmittel", sortierung: 0),
            heute: tag
        )
        return angelegt.metadaten.id
    }

    private func geloeschteAusgabe(_ speicher: SwiftDataSpeicher, kategorieID: UUID, tag: Kalendertag) async throws
        -> Ausgabe
    {
        let ausgabeRepository: any AusgabeRepository = speicher
        let angelegt = try Ausgabe(
            metadaten: .neuAngelegt(heute: tag), betrag: try Geldbetrag(cent: 500), datum: tag, heute: tag,
            kategorieID: kategorieID
        )
        let gespeichert = try await ausgabeRepository.speichern(angelegt, heute: tag)
        return try await ausgabeRepository.speichern(gespeichert.geloescht(am: tag), heute: tag)
    }

    @Test(
        "endgueltigLoeschen legt einen Grabstein an, löscht die Ausgabe-Zeile, hebt den Zähler an – in genem Speichervorgang"
    )
    func testEndgueltigLoeschenAtomarität() async throws {
        let speicher = try neuerSpeicher()
        let ausgabeRepository: any AusgabeRepository = speicher
        let grabsteinRepository: any GrabsteinRepository = speicher
        let tag = try heute()
        let kategorie = try await kategorieID(speicher, tag: tag)
        let ausgabe = try await geloeschteAusgabe(speicher, kategorieID: kategorie, tag: tag)

        let zustandVorher = try await speicher.lesen()
        let grabstein = try await ausgabeRepository.endgueltigLoeschen(ausgabeID: ausgabe.metadaten.id, heute: tag)

        #expect(grabstein.id == ausgabe.metadaten.id)
        #expect(grabstein.entitaetsTyp == .ausgabe)
        #expect(grabstein.aenderungskennung.revision > zustandVorher.lokalerZaehler)

        #expect(try await ausgabeRepository.finden(id: ausgabe.metadaten.id) == nil)
        let gefundenerGrabstein = try await grabsteinRepository.finden(id: ausgabe.metadaten.id)
        #expect(gefundenerGrabstein == grabstein)

        let zustandNachher = try await speicher.lesen()
        #expect(zustandNachher.lokalerZaehler == grabstein.aenderungskennung.revision)
    }

    @Test("endgueltigLoeschen wirft nichtImPapierkorb für eine aktive Ausgabe")
    func testNichtImPapierkorb() async throws {
        let speicher = try neuerSpeicher()
        let ausgabeRepository: any AusgabeRepository = speicher
        let tag = try heute()
        let kategorie = try await kategorieID(speicher, tag: tag)
        let angelegt = try Ausgabe(
            metadaten: .neuAngelegt(heute: tag), betrag: try Geldbetrag(cent: 500), datum: tag, heute: tag,
            kategorieID: kategorie
        )
        let aktiveAusgabe = try await ausgabeRepository.speichern(angelegt, heute: tag)

        await #expect(throws: PapierkorbFehler.nichtImPapierkorb) {
            try await ausgabeRepository.endgueltigLoeschen(ausgabeID: aktiveAusgabe.metadaten.id, heute: tag)
        }
        #expect(try await ausgabeRepository.finden(id: aktiveAusgabe.metadaten.id) != nil)
    }

    @Test("endgueltigLoeschen wirft nichtGefunden für eine unbekannte ID")
    func testNichtGefunden() async throws {
        let speicher = try neuerSpeicher()
        let ausgabeRepository: any AusgabeRepository = speicher
        await #expect(throws: PapierkorbFehler.nichtGefunden) {
            try await ausgabeRepository.endgueltigLoeschen(ausgabeID: UUID(), heute: try heute())
        }
    }

    @Test(
        "Ein injizierter Speicherfehler bei endgueltigLoeschen lässt weder Ausgabe noch Grabstein noch Zähler verändert"
    )
    func testFehlerinjektionBeiEndgueltigLoeschen() async throws {
        let container = try AusgabenModelContainer.erzeugeInMemory()
        let speicher = SwiftDataSpeicher(container: container)
        let ausgabeRepository: any AusgabeRepository = speicher
        let grabsteinRepository: any GrabsteinRepository = speicher
        let tag = try heute()
        let kategorie = try await kategorieID(speicher, tag: tag)
        let ausgabe = try await geloeschteAusgabe(speicher, kategorieID: kategorie, tag: tag)
        let zustandVorher = try await speicher.lesen()

        struct InjizierterTestFehler: Error, Equatable {}
        await speicher.setzeNaechstenTestFehlerBeimSpeichern(InjizierterTestFehler())

        await #expect(throws: InjizierterTestFehler.self) {
            try await ausgabeRepository.endgueltigLoeschen(ausgabeID: ausgabe.metadaten.id, heute: tag)
        }

        // Über denselben Actor …
        #expect(try await ausgabeRepository.finden(id: ausgabe.metadaten.id) != nil)
        #expect(try await grabsteinRepository.finden(id: ausgabe.metadaten.id) == nil)
        let zustandNachher = try await speicher.lesen()
        #expect(zustandNachher.lokalerZaehler == zustandVorher.lokalerZaehler)

        // … und entscheidend zusätzlich über einen frischen SwiftDataSpeicher gegen denselben
        // ModelContainer.
        let frischerSpeicher = SwiftDataSpeicher(container: container)
        let frischesAusgabeRepo: any AusgabeRepository = frischerSpeicher
        let frischesGrabsteinRepo: any GrabsteinRepository = frischerSpeicher
        #expect(try await frischesAusgabeRepo.finden(id: ausgabe.metadaten.id) != nil)
        #expect(try await frischesGrabsteinRepo.finden(id: ausgabe.metadaten.id) == nil)
        let frischerZustand = try await frischerSpeicher.lesen()
        #expect(frischerZustand.lokalerZaehler == zustandVorher.lokalerZaehler)
    }
}
