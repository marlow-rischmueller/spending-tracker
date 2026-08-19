import AusgabenDomain
import Foundation
import Testing

/// `SpeicherFake` implementiert `finden(id:)` für mehrere Repository-Protokolle mit demselben Namen
/// und unterschiedlichem Rückgabetyp – ein direkter Aufruf ist daher mehrdeutig, solange der
/// Rückgabetyp nicht über den Aufrufkontext feststeht (z. B. bei `== nil`). Dieser Helfer bindet
/// eindeutig an `AusgabeRepository`.
private func ausgabeRepository(_ speicher: SpeicherFake) -> any AusgabeRepository { speicher }

@Suite("PapierkorbBereinigung – 30-Tage-Bereinigung (F-10, K5)")
struct PapierkorbBereinigungTests {
    private func heute() throws -> Kalendertag { try Kalendertag(jahr: 2026, monat: 8, tag: 30) }

    private func kategorie(_ speicher: SpeicherFake, tag: Kalendertag) async throws -> UUID {
        let angelegt = try await speicher.speichern(
            Kategorie(metadaten: .neuAngelegt(heute: tag), name: "Lebensmittel", sortierung: 0),
            heute: tag
        )
        return angelegt.metadaten.id
    }

    /// Legt eine bereits gelöschte (Papierkorb-)Ausgabe an, deren `geloeschtAm` `tageImPapierkorb` vor
    /// `heute` liegt.
    private func geloeschteAusgabe(
        _ speicher: SpeicherFake,
        kategorieID: UUID,
        tageImPapierkorb: Int,
        heute: Kalendertag
    ) async throws -> Ausgabe {
        let geloeschtAm = heute.plus(tage: -tageImPapierkorb)
        let angelegt = try Ausgabe(
            metadaten: .neuAngelegt(heute: geloeschtAm),
            betrag: try Geldbetrag(cent: 500),
            datum: geloeschtAm,
            heute: geloeschtAm,
            kategorieID: kategorieID
        )
        let gespeichert = try await speicher.speichern(angelegt, heute: geloeschtAm)
        return try await speicher.speichern(gespeichert.geloescht(am: geloeschtAm), heute: geloeschtAm)
    }

    @Test("Genau 30 Tage im Papierkorb ist fällig (Grenzfall)")
    func testGenau30TageIstFaellig() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        let kategorieID = try await kategorie(speicher, tag: tag)
        let ausgabe = try await geloeschteAusgabe(speicher, kategorieID: kategorieID, tageImPapierkorb: 30, heute: tag)

        let anzahl = try await PapierkorbBereinigung().bereinigen(ausgabeRepository: speicher, heute: tag)

        #expect(anzahl == 1)
        #expect(try await ausgabeRepository(speicher).finden(id: ausgabe.metadaten.id) == nil)
        let grabsteinRepository: any GrabsteinRepository = speicher
        let grabstein = try await grabsteinRepository.finden(id: ausgabe.metadaten.id)
        #expect(grabstein != nil, "Die endgültige Löschung muss einen Grabstein anlegen.")
        #expect(grabstein?.entitaetsTyp == .ausgabe)
    }

    @Test("29 Tage im Papierkorb ist noch nicht fällig")
    func test29TageIstNochNichtFaellig() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        let kategorieID = try await kategorie(speicher, tag: tag)
        let ausgabe = try await geloeschteAusgabe(speicher, kategorieID: kategorieID, tageImPapierkorb: 29, heute: tag)

        let anzahl = try await PapierkorbBereinigung().bereinigen(ausgabeRepository: speicher, heute: tag)

        #expect(anzahl == 0)
        #expect(try await ausgabeRepository(speicher).finden(id: ausgabe.metadaten.id) != nil)
    }

    @Test("Mehrere fällige Einträge werden alle bereinigt, nicht fällige bleiben unberührt")
    func testMehrereFaelligeWerdenBereinigt() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        let kategorieID = try await kategorie(speicher, tag: tag)
        let faellig1 = try await geloeschteAusgabe(speicher, kategorieID: kategorieID, tageImPapierkorb: 31, heute: tag)
        let faellig2 = try await geloeschteAusgabe(speicher, kategorieID: kategorieID, tageImPapierkorb: 45, heute: tag)
        let nichtFaellig = try await geloeschteAusgabe(
            speicher, kategorieID: kategorieID, tageImPapierkorb: 10, heute: tag)

        let anzahl = try await PapierkorbBereinigung().bereinigen(ausgabeRepository: speicher, heute: tag)

        #expect(anzahl == 2)
        #expect(try await ausgabeRepository(speicher).finden(id: faellig1.metadaten.id) == nil)
        #expect(try await ausgabeRepository(speicher).finden(id: faellig2.metadaten.id) == nil)
        #expect(try await ausgabeRepository(speicher).finden(id: nichtFaellig.metadaten.id) != nil)
    }

    @Test("Kein fälliger Eintrag -> keine Wirkung")
    func testKeineFaelligen() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        let kategorieID = try await kategorie(speicher, tag: tag)
        _ = try await geloeschteAusgabe(speicher, kategorieID: kategorieID, tageImPapierkorb: 5, heute: tag)

        let anzahl = try await PapierkorbBereinigung().bereinigen(ausgabeRepository: speicher, heute: tag)
        #expect(anzahl == 0)
    }

    @Test("Idempotent über zwei aufeinanderfolgende Läufe: der zweite Lauf findet nichts mehr")
    func testIdempotentUeberZweiLaeufe() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        let kategorieID = try await kategorie(speicher, tag: tag)
        _ = try await geloeschteAusgabe(speicher, kategorieID: kategorieID, tageImPapierkorb: 30, heute: tag)

        let erstlauf = try await PapierkorbBereinigung().bereinigen(ausgabeRepository: speicher, heute: tag)
        let zweitlauf = try await PapierkorbBereinigung().bereinigen(ausgabeRepository: speicher, heute: tag)

        #expect(erstlauf == 1)
        #expect(zweitlauf == 0)
        let grabsteinRepository: any GrabsteinRepository = speicher
        let grabsteine = try await grabsteinRepository.alle()
        #expect(grabsteine.count == 1, "Kein Doppel-Grabstein nach zwei Läufen.")
    }

    @Test("Ein fehlschlagender Einzeltreffer blockiert nicht die Bereinigung der übrigen fälligen Einträge")
    func testFehlschlagenderEinzeltrefferBlockiertUebrigeNicht() async throws {
        let speicher = SpeicherFake()
        let tag = try heute()
        let kategorieID = try await kategorie(speicher, tag: tag)
        let fehlerhaft = try await geloeschteAusgabe(
            speicher, kategorieID: kategorieID, tageImPapierkorb: 30, heute: tag)
        let intakt = try await geloeschteAusgabe(speicher, kategorieID: kategorieID, tageImPapierkorb: 40, heute: tag)

        await speicher.setzeNaechstenFehlerBeiEndgueltigLoeschen(fehlerhaft.metadaten.id)

        await #expect(throws: (any Error).self) {
            try await PapierkorbBereinigung().bereinigen(ausgabeRepository: speicher, heute: tag)
        }

        // Der intakte Treffer wurde trotz des Fehlers beim anderen bereinigt.
        #expect(try await ausgabeRepository(speicher).finden(id: intakt.metadaten.id) == nil)
        // Der fehlerhafte Treffer bleibt unverändert im Papierkorb – kein Doppel-Grabstein, kein
        // Teilzustand.
        #expect(try await ausgabeRepository(speicher).finden(id: fehlerhaft.metadaten.id) != nil)

        // Ein erneuter Lauf holt den zuvor fehlgeschlagenen Treffer nach (Invariante 13).
        let nachlauf = try await PapierkorbBereinigung().bereinigen(ausgabeRepository: speicher, heute: tag)
        #expect(nachlauf == 1)
        #expect(try await ausgabeRepository(speicher).finden(id: fehlerhaft.metadaten.id) == nil)
    }
}
