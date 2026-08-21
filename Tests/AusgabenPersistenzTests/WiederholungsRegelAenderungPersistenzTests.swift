import AusgabenDomain
import Foundation
import Testing

@testable import AusgabenPersistenz

private enum InjizierterTestFehler: Error, Equatable {
    case absichtlich
}

/// Atomarität von `WiederholungsRegelAenderung.aendern(...)` (Invariante 12): Schließen der alten und
/// Anlage der neuen Version entstehen in genau einem `save()`.
@Suite("WiederholungsRegelAenderung – Persistenz")
struct WiederholungsRegelAenderungPersistenzTests {
    private func heute() throws -> Kalendertag { try Kalendertag(jahr: 2026, monat: 1, tag: 1) }

    private func vorlage(betragCent: Int64 = 999) throws -> WiederholungsVorlage {
        WiederholungsVorlage(betrag: try Geldbetrag(cent: betragCent), kategorieID: UUID())
    }

    private func angelegteSerie(speicher: SwiftDataSpeicher, tag: Kalendertag) async throws -> WiederholungsSerie {
        let anlage: any WiederholungsRegelAnlage = speicher
        let (serie, _) = try await anlage.anlegen(
            name: nil,
            startdatum: tag,
            intervall: try Wiederholungsintervall(einheit: .monate, vielfaches: 1),
            anker: nil,
            vorlage: try vorlage(),
            nacherzeugungsWahl: nil,
            heute: tag
        )
        return serie
    }

    @Test("Schließen + Neuanlage schreiben in genau einem save()")
    func testAenderungInEinemSave() async throws {
        let speicher = try neuerSpeicher()
        let tag = try heute()
        let serie = try await angelegteSerie(speicher: speicher, tag: tag)
        let aufrufeVorher = await speicher.anzahlSpeichernAufrufe

        let aenderung: any WiederholungsRegelAenderung = speicher
        let (geschlossen, neu) = try await aenderung.aendern(
            serieID: serie.metadaten.id,
            stichtag: try Kalendertag(jahr: 2026, monat: 4, tag: 1),
            neueVorlage: try vorlage(betragCent: 2000),
            neuerZeitplan: nil,
            heute: tag
        )
        #expect(await speicher.anzahlSpeichernAufrufe == aufrufeVorher + 1)
        #expect(geschlossen.wirksamBis == (try Kalendertag(jahr: 2026, monat: 3, tag: 31)))
        #expect(neu.wirksamBis == nil)

        let versionRepo: any WiederholungsRegelVersionRepository = speicher
        #expect(try await versionRepo.versionen(serieID: serie.metadaten.id).count == 2)
    }

    @Test("Ein injizierter Speicherfehler hinterlässt keinen Teilzustand")
    func testInjizierterFehlerHinterlaesstKeinenTeilzustand() async throws {
        let container = try AusgabenModelContainer.erzeugeInMemory()
        let speicher = SwiftDataSpeicher(container: container)
        let tag = try heute()
        let serie = try await angelegteSerie(speicher: speicher, tag: tag)

        let zustandVorher = try await speicher.lesen()
        await speicher.setzeNaechstenTestFehlerBeimSpeichern(InjizierterTestFehler.absichtlich)

        let aenderung: any WiederholungsRegelAenderung = speicher
        await #expect(throws: InjizierterTestFehler.absichtlich) {
            _ = try await aenderung.aendern(
                serieID: serie.metadaten.id,
                stichtag: try Kalendertag(jahr: 2026, monat: 4, tag: 1),
                neueVorlage: try vorlage(betragCent: 2000),
                neuerZeitplan: nil,
                heute: tag
            )
        }

        let zustandNachher = try await speicher.lesen()
        #expect(zustandNachher.lokalerZaehler == zustandVorher.lokalerZaehler)

        let frischerSpeicher = SwiftDataSpeicher(container: container)
        let frischeVersionRepo: any WiederholungsRegelVersionRepository = frischerSpeicher
        let versionen = try await frischeVersionRepo.versionen(serieID: serie.metadaten.id)
        #expect(versionen.count == 1, "Die ursprüngliche offene Version darf nicht geschlossen worden sein.")
        #expect(versionen.first?.wirksamBis == nil)
    }

    @Test("stichtag <= aktuelle wirksamAb hinterlässt keinen Schreibvorgang")
    func testUngueltigerStichtagHinterlaesstKeinenSchreibvorgang() async throws {
        let speicher = try neuerSpeicher()
        let tag = try heute()
        let serie = try await angelegteSerie(speicher: speicher, tag: tag)
        let aufrufeVorher = await speicher.anzahlSpeichernAufrufe

        let aenderung: any WiederholungsRegelAenderung = speicher
        await #expect(throws: WiederholungsRegelAenderungFehler.stichtagNichtNachVersionsbeginn) {
            _ = try await aenderung.aendern(
                serieID: serie.metadaten.id,
                stichtag: tag,
                neueVorlage: try vorlage(),
                neuerZeitplan: nil,
                heute: tag
            )
        }
        #expect(await speicher.anzahlSpeichernAufrufe == aufrufeVorher)
    }
}
