import AusgabenDomain
import Foundation
import SwiftData
import Testing

@testable import AusgabenPersistenz

/// Prüft die beiden Fehlerpfade in `AusgabeMapping.domaene(_:)`, die keine der übrigen
/// Repository-/Migrationstests erreicht, weil kein Schreibpfad der Repository-Schicht selbst eine
/// unbekannte `herkunft` oder `waehrungscode` erzeugen kann. Eine beschädigte oder von außerhalb der
/// Repository-Schicht manipulierte Datenbankzeile ist der einzige realistische Weg dorthin – hier
/// über einen direkten, `@testable` erzeugten `SDAusgabe`-Datensatz nachgebildet.
@Suite("AusgabeMapping – Fehlerpfade bei beschädigten Zeilen")
struct AusgabeMappingFehlerTests {
    private func heute() throws -> Kalendertag { try Kalendertag(jahr: 2026, monat: 8, tag: 13) }

    private func rohzeile(herkunft: String, waehrungscode: String, in context: ModelContext, tag: Date) -> SDAusgabe {
        let zeile = SDAusgabe(
            id: UUID(),
            erstelltAm: tag,
            geaendertAm: tag,
            revision: 1,
            geraeteID: UUID(),
            betragCent: 500,
            waehrungscode: waehrungscode,
            datum: tag,
            kategorieID: UUID(),
            unterkategorieID: nil,
            haendlerID: nil,
            zahlungsquelleID: nil,
            notiz: nil,
            herkunft: herkunft,
            geloeschtAm: nil
        )
        context.insert(zeile)
        return zeile
    }

    @Test("Eine unbekannte herkunft-Zeichenkette wird als Mapping-Fehler erkannt, nicht stillschweigend übernommen")
    func testUnbekannteHerkunft() async throws {
        let container = try AusgabenModelContainer.erzeugeInMemory()
        let context = ModelContext(container)
        let tag = try heute().alsUTCDatum()
        let zeile = rohzeile(herkunft: "unbekannt", waehrungscode: "EUR", in: context, tag: tag)
        try context.save()

        #expect(throws: AusgabeMappingFehler.unbekannteHerkunft("unbekannt")) {
            try domaene(zeile)
        }
    }

    @Test("Ein unbekannter waehrungscode wird als Mapping-Fehler erkannt, nicht stillschweigend übernommen")
    func testUnbekannteWaehrung() async throws {
        let container = try AusgabenModelContainer.erzeugeInMemory()
        let context = ModelContext(container)
        let tag = try heute().alsUTCDatum()
        let zeile = rohzeile(herkunft: "manuell", waehrungscode: "USD", in: context, tag: tag)
        try context.save()

        #expect(throws: AusgabeMappingFehler.unbekannteWaehrung("USD")) {
            try domaene(zeile)
        }
    }
}
