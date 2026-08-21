import AusgabenDomain
import Foundation
import Testing

@testable import AusgabenPersistenz

/// Entscheidung 8 gegen einen echten `SwiftDataSpeicher` – hier ist keine künstliche Verzögerung
/// nötig, da echte SwiftData-I/O bereits reale Suspendierungspunkte enthält (die reine
/// Reentranz-Demonstration mit künstlicher Verzögerung lebt in `WiederholungsErzeugungsLaufTests`,
/// Ebene 1).
@Suite("WiederholungsErzeugungsLauf – Persistenz")
struct WiederholungsErzeugungsLaufPersistenzTests {
    private func heute() throws -> Kalendertag { try Kalendertag(jahr: 2026, monat: 3, tag: 15) }

    @Test(
        "Zwei gleichzeitig ausgelöste durchfuehren(heute:)-Aufrufe erzeugen zusammen exakt dieselbe Menge wie ein einzelner"
    )
    func testGleichzeitigeAufrufeErzeugenKeineDuplikate() async throws {
        let speicher = try neuerSpeicher()
        let tag = try heute()
        let anlage: any WiederholungsRegelAnlage = speicher
        let (serie, _) = try await anlage.anlegen(
            name: nil,
            startdatum: try Kalendertag(jahr: 2026, monat: 1, tag: 1),
            intervall: try Wiederholungsintervall(einheit: .monate, vielfaches: 1),
            anker: nil,
            vorlage: WiederholungsVorlage(betrag: try Geldbetrag(cent: 999), kategorieID: UUID()),
            nacherzeugungsWahl: .vergangeneTermineNacherzeugen,
            heute: tag
        )
        let aufrufeVorher = await speicher.anzahlSpeichernAufrufe
        let zaehlerVorher = try await speicher.lesen().lokalerZaehler

        let erzeugung: any WiederholungsErzeugung = speicher
        let lauf = WiederholungsErzeugungsLauf(erzeugung: erzeugung)

        async let erstesErgebnis = lauf.durchfuehren(heute: tag)
        async let zweitesErgebnis = lauf.durchfuehren(heute: tag)
        _ = try await (erstesErgebnis, zweitesErgebnis)

        #expect(
            await speicher.anzahlSpeichernAufrufe == aufrufeVorher + 1,
            "Nur ein tatsächlicher sichernMitRollback()-Aufruf über beide durchfuehren(heute:)-Aufrufe hinweg."
        )
        let vorkommnisRepo: any WiederholungsVorkommnisRepository = speicher
        let vorkommnisse = try await vorkommnisRepo.vorkommnisse(serieID: serie.metadaten.id)
        #expect(vorkommnisse.count == 3, "Keine Duplikate über beide Aufrufe hinweg.")

        // Opus-Review-Befund B-6: Explizit den lokalerZaehler prüfen, nicht nur behaupten, dass er
        // nicht doppelt gezählt wurde. Drei Termine verbrauchen je zwei Revisionen (Ausgabe +
        // Vorkommnis) – bei einer fälschlich zweifach ausgeführten Erzeugung wären es zwölf statt
        // sechs.
        let zaehlerNachher = try await speicher.lesen().lokalerZaehler
        #expect(zaehlerNachher == zaehlerVorher + 6)
    }
}
