import AusgabenDomain
import Foundation
import Testing

@testable import AusgabenPersistenz

private enum InjizierterTestFehler: Error, Equatable {
    case absichtlich
}

/// Atomarität von `WiederholungsRegelAnlage.anlegen(...)` (Invariante 12): Serie und erste Version
/// entstehen in genau einem `save()`; ein Fehlschlag hinterlässt keinen Teilzustand.
@Suite("WiederholungsRegelAnlage – Persistenz")
struct WiederholungsRegelAnlagePersistenzTests {
    private func heute() throws -> Kalendertag { try Kalendertag(jahr: 2026, monat: 3, tag: 1) }

    private func vorlage() throws -> WiederholungsVorlage {
        WiederholungsVorlage(betrag: try Geldbetrag(cent: 999), kategorieID: UUID())
    }

    @Test("Erfolgreiche Anlage schreibt Serie und Version in genau einem save()")
    func testErfolgreicheAnlageInEinemSave() async throws {
        let speicher = try neuerSpeicher()
        let anlage: any WiederholungsRegelAnlage = speicher
        let tag = try heute()
        let aufrufeVorher = await speicher.anzahlSpeichernAufrufe

        let (serie, version) = try await anlage.anlegen(
            name: "Miete",
            startdatum: tag,
            intervall: try Wiederholungsintervall(einheit: .monate, vielfaches: 1),
            anker: nil,
            vorlage: try vorlage(),
            nacherzeugungsWahl: nil,
            heute: tag
        )
        #expect(version.serieID == serie.metadaten.id)
        #expect(await speicher.anzahlSpeichernAufrufe == aufrufeVorher + 1)

        let serieRepo: any WiederholungsSerieRepository = speicher
        #expect(try await serieRepo.finden(id: serie.metadaten.id) != nil)
    }

    @Test("Ein injizierter Speicherfehler hinterlässt weder Serie noch Version noch fortgeschriebenen lokalerZaehler")
    func testInjizierterFehlerHinterlaesstKeinenTeilzustand() async throws {
        let container = try AusgabenModelContainer.erzeugeInMemory()
        let speicher = SwiftDataSpeicher(container: container)
        let anlage: any WiederholungsRegelAnlage = speicher
        let tag = try heute()

        let zustandVorher = try await speicher.lesen()
        await speicher.setzeNaechstenTestFehlerBeimSpeichern(InjizierterTestFehler.absichtlich)

        await #expect(throws: InjizierterTestFehler.absichtlich) {
            _ = try await anlage.anlegen(
                name: nil,
                startdatum: tag,
                intervall: try Wiederholungsintervall(einheit: .monate, vielfaches: 1),
                anker: nil,
                vorlage: try vorlage(),
                nacherzeugungsWahl: nil,
                heute: tag
            )
        }

        let serieRepo: any WiederholungsSerieRepository = speicher
        #expect(try await serieRepo.alle().isEmpty)
        let zustandNachher = try await speicher.lesen()
        #expect(zustandNachher.lokalerZaehler == zustandVorher.lokalerZaehler)

        // Auch über einen frischen SwiftDataSpeicher gegen denselben Container.
        let frischerSpeicher = SwiftDataSpeicher(container: container)
        let frischeSerieRepo: any WiederholungsSerieRepository = frischerSpeicher
        #expect(try await frischeSerieRepo.alle().isEmpty)
    }

    @Test("nacherzeugungswahlErforderlich hinterlässt keinen Schreibvorgang")
    func testFehlendeWahlHinterlaesstKeinenSchreibvorgang() async throws {
        let speicher = try neuerSpeicher()
        let anlage: any WiederholungsRegelAnlage = speicher
        let tag = try heute()
        let aufrufeVorher = await speicher.anzahlSpeichernAufrufe

        await #expect(throws: WiederholungsRegelAnlageFehler.nacherzeugungswahlErforderlich) {
            _ = try await anlage.anlegen(
                name: nil,
                startdatum: try Kalendertag(jahr: 2026, monat: 1, tag: 1),
                intervall: try Wiederholungsintervall(einheit: .monate, vielfaches: 1),
                anker: nil,
                vorlage: try vorlage(),
                nacherzeugungsWahl: nil,
                heute: tag
            )
        }
        #expect(await speicher.anzahlSpeichernAufrufe == aufrufeVorher)
    }
}
