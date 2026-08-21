import AusgabenDomain
import Foundation
import Testing

@testable import AusgabenPersistenz

private enum InjizierterTestFehler: Error, Equatable {
    case absichtlich
}

/// Atomarität von `WiederholungsAusnahmeBearbeitung.bearbeiten(...)` (Invariante 14).
@Suite("WiederholungsAusnahmeBearbeitung – Persistenz")
struct WiederholungsAusnahmeBearbeitungPersistenzTests {
    private func heute() throws -> Kalendertag { try Kalendertag(jahr: 2026, monat: 3, tag: 1) }

    private func angelegtesVorkommnisMitAusgabe(
        speicher: SwiftDataSpeicher,
        tag: Kalendertag
    ) async throws -> (vorkommnis: WiederholungsVorkommnis, ausgabe: Ausgabe) {
        let anlage: any WiederholungsRegelAnlage = speicher
        let (serie, _) = try await anlage.anlegen(
            name: nil,
            startdatum: tag,
            intervall: try Wiederholungsintervall(einheit: .monate, vielfaches: 1),
            anker: nil,
            vorlage: WiederholungsVorlage(betrag: try Geldbetrag(cent: 999), kategorieID: UUID()),
            nacherzeugungsWahl: nil,
            heute: tag
        )
        let erzeugung: any WiederholungsErzeugung = speicher
        let ergebnis = try await erzeugung.vollstaendigenLaufDurchfuehren(heute: tag)
        let ausgabe = try #require(ergebnis.neueAusgabenJeSerie[serie.metadaten.id]?.first)
        let vorkommnisRepo: any WiederholungsVorkommnisRepository = speicher
        let vorkommnis = try #require(try await vorkommnisRepo.vorkommnisse(serieID: serie.metadaten.id).first)
        return (vorkommnis, ausgabe)
    }

    @Test("Ausgabe-Update und Ausnahme-Markierung entstehen in genau einem save()")
    func testBearbeitungInEinemSave() async throws {
        let speicher = try neuerSpeicher()
        let tag = try heute()
        let (vorkommnis, ausgabe) = try await angelegtesVorkommnisMitAusgabe(speicher: speicher, tag: tag)
        let aufrufeVorher = await speicher.anzahlSpeichernAufrufe

        let bearbeitung: any WiederholungsAusnahmeBearbeitung = speicher
        let bearbeiteteAusgabe = try Ausgabe(
            metadaten: ausgabe.metadaten,
            betrag: try Geldbetrag(cent: 5000),
            datum: ausgabe.datum,
            heute: tag,
            kategorieID: ausgabe.kategorieID,
            herkunft: .wiederkehrend
        )
        _ = try await bearbeitung.bearbeiten(
            ausgabe: bearbeiteteAusgabe, vorkommnisID: vorkommnis.metadaten.id, heute: tag)
        #expect(await speicher.anzahlSpeichernAufrufe == aufrufeVorher + 1)

        let ausgabeRepo: any AusgabeRepository = speicher
        #expect(try await ausgabeRepo.finden(id: ausgabe.metadaten.id)?.betrag.cent == 5000)
        let vorkommnisRepo: any WiederholungsVorkommnisRepository = speicher
        let aktualisiertesVorkommnis = try #require(await vorkommnisRepo.finden(id: vorkommnis.metadaten.id))
        #expect(aktualisiertesVorkommnis.istAusnahme)
    }

    @Test("Ein injizierter Speicherfehler hinterlässt weder eine geänderte Ausgabe noch ein markiertes Vorkommnis")
    func testInjizierterFehlerHinterlaesstKeinenTeilzustand() async throws {
        let container = try AusgabenModelContainer.erzeugeInMemory()
        let speicher = SwiftDataSpeicher(container: container)
        let tag = try heute()
        let (vorkommnis, ausgabe) = try await angelegtesVorkommnisMitAusgabe(speicher: speicher, tag: tag)

        await speicher.setzeNaechstenTestFehlerBeimSpeichern(InjizierterTestFehler.absichtlich)
        let bearbeitung: any WiederholungsAusnahmeBearbeitung = speicher
        let bearbeiteteAusgabe = try Ausgabe(
            metadaten: ausgabe.metadaten,
            betrag: try Geldbetrag(cent: 5000),
            datum: ausgabe.datum,
            heute: tag,
            kategorieID: ausgabe.kategorieID,
            herkunft: .wiederkehrend
        )
        await #expect(throws: InjizierterTestFehler.absichtlich) {
            _ = try await bearbeitung.bearbeiten(
                ausgabe: bearbeiteteAusgabe,
                vorkommnisID: vorkommnis.metadaten.id,
                heute: tag
            )
        }

        let frischerSpeicher = SwiftDataSpeicher(container: container)
        let ausgabeRepo: any AusgabeRepository = frischerSpeicher
        #expect(try await ausgabeRepo.finden(id: ausgabe.metadaten.id)?.betrag.cent == ausgabe.betrag.cent)
        let vorkommnisRepo: any WiederholungsVorkommnisRepository = frischerSpeicher
        let unveraendertesVorkommnis = try #require(await vorkommnisRepo.finden(id: vorkommnis.metadaten.id))
        #expect(!unveraendertesVorkommnis.istAusnahme)
    }

    @Test("Eine inkonsistente Ausgabe-/Vorkommnis-Zuordnung wird abgelehnt, kein Schreibvorgang")
    func testInkonsistenteZuordnungOhneSchreibvorgang() async throws {
        let speicher = try neuerSpeicher()
        let tag = try heute()
        let (vorkommnis, _) = try await angelegtesVorkommnisMitAusgabe(speicher: speicher, tag: tag)
        let aufrufeVorher = await speicher.anzahlSpeichernAufrufe

        let fremdeAusgabe = try Ausgabe(
            metadaten: .neuAngelegt(heute: tag),
            betrag: try Geldbetrag(cent: 100),
            datum: tag,
            heute: tag,
            kategorieID: UUID(),
            herkunft: .manuell
        )
        let bearbeitung: any WiederholungsAusnahmeBearbeitung = speicher
        await #expect(throws: WiederholungsAusnahmeBearbeitungFehler.ausgabeVorkommnisInkonsistent) {
            _ = try await bearbeitung.bearbeiten(
                ausgabe: fremdeAusgabe, vorkommnisID: vorkommnis.metadaten.id, heute: tag)
        }
        #expect(await speicher.anzahlSpeichernAufrufe == aufrufeVorher)
    }
}
