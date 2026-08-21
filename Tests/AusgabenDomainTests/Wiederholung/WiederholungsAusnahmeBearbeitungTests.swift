import AusgabenDomain
import Foundation
import Testing

@Suite("WiederholungsAusnahmeBearbeitung")
struct WiederholungsAusnahmeBearbeitungTests {
    private func angelegteSerieMitEinemTermin(
        fake: WiederholungsSpeicherFake,
        heute: Kalendertag
    ) async throws -> (serie: WiederholungsSerie, vorkommnis: WiederholungsVorkommnis, ausgabe: Ausgabe) {
        let anlage: any WiederholungsRegelAnlage = fake
        let (serie, _) = try await anlage.anlegen(
            name: nil,
            startdatum: heute,
            intervall: try monatlich(),
            anker: nil,
            vorlage: WiederholungsVorlage(betrag: try Geldbetrag(cent: 999), kategorieID: UUID()),
            nacherzeugungsWahl: nil,
            heute: heute
        )
        let erzeugung: any WiederholungsErzeugung = fake
        let ergebnis = try await erzeugung.vollstaendigenLaufDurchfuehren(heute: heute)
        let ausgabe = try #require(ergebnis.neueAusgabenJeSerie[serie.metadaten.id]?.first)
        let vorkommnisRepository: any WiederholungsVorkommnisRepository = fake
        let vorkommnis = try #require(
            try await vorkommnisRepository.vorkommnisse(serieID: serie.metadaten.id).first
        )
        return (serie, vorkommnis, ausgabe)
    }

    @Test("Markiert das Vorkommnis korrekt und aktualisiert die verknüpfte Ausgabe")
    func testMarkierenUndAktualisieren() async throws {
        let fake = WiederholungsSpeicherFake()
        let heute = try tag(2026, 3, 1)
        let (_, vorkommnis, ausgabe) = try await angelegteSerieMitEinemTermin(fake: fake, heute: heute)

        let bearbeiteteAusgabe = try Ausgabe(
            metadaten: ausgabe.metadaten,
            betrag: try Geldbetrag(cent: 4242),
            datum: ausgabe.datum,
            heute: heute,
            kategorieID: ausgabe.kategorieID,
            notiz: "individuell angepasst",
            herkunft: .wiederkehrend
        )
        let ausnahmeBearbeitung: any WiederholungsAusnahmeBearbeitung = fake
        let (gespeicherteAusgabe, aktualisiertesVorkommnis) = try await ausnahmeBearbeitung.bearbeiten(
            ausgabe: bearbeiteteAusgabe,
            vorkommnisID: vorkommnis.metadaten.id,
            heute: heute
        )
        #expect(gespeicherteAusgabe.betrag.cent == 4242)
        #expect(gespeicherteAusgabe.notiz == "individuell angepasst")
        #expect(aktualisiertesVorkommnis.istAusnahme)
        #expect(aktualisiertesVorkommnis.ausgabeID == ausgabe.metadaten.id)
    }

    @Test("Eine inkonsistente Ausgabe-/Vorkommnis-Zuordnung wird abgelehnt")
    func testInkonsistenteZuordnungWirdAbgelehnt() async throws {
        let fake = WiederholungsSpeicherFake()
        let heute = try tag(2026, 3, 1)
        let (_, vorkommnis, _) = try await angelegteSerieMitEinemTermin(fake: fake, heute: heute)

        let fremdeAusgabe = try Ausgabe(
            metadaten: .neuAngelegt(heute: heute),
            betrag: try Geldbetrag(cent: 100),
            datum: heute,
            heute: heute,
            kategorieID: UUID(),
            herkunft: .manuell
        )
        let ausnahmeBearbeitung: any WiederholungsAusnahmeBearbeitung = fake
        await #expect(throws: WiederholungsAusnahmeBearbeitungFehler.ausgabeVorkommnisInkonsistent) {
            _ = try await ausnahmeBearbeitung.bearbeiten(
                ausgabe: fremdeAusgabe,
                vorkommnisID: vorkommnis.metadaten.id,
                heute: heute
            )
        }
    }

    @Test("Eine unbekannte vorkommnisID wird abgelehnt")
    func testUnbekannteVorkommnisIDWirdAbgelehnt() async throws {
        let fake = WiederholungsSpeicherFake()
        let heute = try tag(2026, 3, 1)
        let ausgabe = try Ausgabe(
            metadaten: .neuAngelegt(heute: heute),
            betrag: try Geldbetrag(cent: 100),
            datum: heute,
            heute: heute,
            kategorieID: UUID(),
            herkunft: .wiederkehrend
        )
        let ausnahmeBearbeitung: any WiederholungsAusnahmeBearbeitung = fake
        await #expect(throws: WiederholungsAusnahmeBearbeitungFehler.vorkommnisNichtGefunden) {
            _ = try await ausnahmeBearbeitung.bearbeiten(ausgabe: ausgabe, vorkommnisID: UUID(), heute: heute)
        }
    }
}
