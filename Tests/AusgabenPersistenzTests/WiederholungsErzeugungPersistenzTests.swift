import AusgabenDomain
import Foundation
import Testing

@testable import AusgabenPersistenz

private enum InjizierterTestFehler: Error, Equatable {
    case absichtlich
}

/// **Entscheidung 7/Invariante 13 der P7-Akzeptanzmatrix:** Ein vollständiger Erzeugungslauf über
/// mehrere gleichzeitig fällige Serien schreibt alle neuen Zeilen aller Serien in genau einem
/// `save()`; ein Fehlschlag hinterlässt für keine der beteiligten Serien einen Teilbestand.
@Suite("WiederholungsErzeugung – Persistenz")
struct WiederholungsErzeugungPersistenzTests {
    private func heute() throws -> Kalendertag { try Kalendertag(jahr: 2026, monat: 3, tag: 15) }

    private func vorlage(betragCent: Int64) throws -> WiederholungsVorlage {
        WiederholungsVorlage(betrag: try Geldbetrag(cent: betragCent), kategorieID: UUID())
    }

    /// Legt vier Serien an: **zwei** mit jeweils mehreren tatsächlich neu zu schreibenden fälligen
    /// Terminen, eine pausierte, eine bereits vollständig erzeugte (Pflicht-Test-Vorgabe der
    /// P7-Akzeptanzmatrix §6/§7). Zwei unabhängig schreibende Serien sind entscheidend, nicht nur
    /// eine: Mit nur einer tatsächlich schreibenden Serie könnte eine (in Matrix-Version 1.0
    /// verworfene) Pro-Serie-`sichernMitRollback()`-Variante nicht von der laut Entscheidung 7
    /// korrekten Mehrserien-Transaktion unterschieden werden – ein `save()` je Serie ergäbe bei nur
    /// einer schreibenden Serie ebenfalls `anzahlSpeichernAufrufe == 1` und würde bei Fehlerinjektion
    /// ebenfalls nur diese eine Serie betreffen (Opus-Review-Befund B-2).
    private func vierSerien(
        speicher: SwiftDataSpeicher,
        tag: Kalendertag
    ) async throws -> (
        mehrereTermine: WiederholungsSerie,
        zweiteMitTerminen: WiederholungsSerie,
        pausiert: WiederholungsSerie,
        vollstaendig: WiederholungsSerie
    ) {
        let anlage: any WiederholungsRegelAnlage = speicher
        let erzeugung: any WiederholungsErzeugung = speicher

        // "vollstaendig" wird zuerst angelegt und sofort für sich allein vollständig erzeugt, damit
        // dieser Lauf nicht versehentlich auch die unten erst danach angelegten, eigentlich noch
        // ausstehenden Serien mit erzeugt (ein `vollstaendigenLaufDurchfuehren(...)` verarbeitet
        // immer **alle** zu diesem Zeitpunkt existierenden Serien).
        let (vollstaendig, _) = try await anlage.anlegen(
            name: "Bereits vollständig erzeugt",
            startdatum: tag,
            intervall: try Wiederholungsintervall(einheit: .monate, vielfaches: 1),
            anker: nil,
            vorlage: try vorlage(betragCent: 300),
            nacherzeugungsWahl: nil,
            heute: tag
        )
        _ = try await erzeugung.vollstaendigenLaufDurchfuehren(heute: tag)

        let (mehrereTermine, _) = try await anlage.anlegen(
            name: "Mehrere Termine",
            startdatum: try Kalendertag(jahr: 2026, monat: 1, tag: 1),
            intervall: try Wiederholungsintervall(einheit: .monate, vielfaches: 1),
            anker: nil,
            vorlage: try vorlage(betragCent: 100),
            nacherzeugungsWahl: .vergangeneTermineNacherzeugen,
            heute: tag
        )
        let (zweiteMitTerminen, _) = try await anlage.anlegen(
            name: "Zweite mit Terminen",
            startdatum: try Kalendertag(jahr: 2026, monat: 2, tag: 1),
            intervall: try Wiederholungsintervall(einheit: .monate, vielfaches: 1),
            anker: nil,
            vorlage: try vorlage(betragCent: 400),
            nacherzeugungsWahl: .vergangeneTermineNacherzeugen,
            heute: tag
        )
        let (pausiert, _) = try await anlage.anlegen(
            name: "Pausiert",
            startdatum: try Kalendertag(jahr: 2026, monat: 1, tag: 1),
            intervall: try Wiederholungsintervall(einheit: .monate, vielfaches: 1),
            anker: nil,
            vorlage: try vorlage(betragCent: 200),
            nacherzeugungsWahl: .vergangeneTermineNacherzeugen,
            heute: tag
        )
        let pauseRepo: any WiederholungspauseRepository = speicher
        _ = try await pauseRepo.speichern(
            try Wiederholungspause(
                metadaten: .neuAngelegt(heute: tag),
                serieID: pausiert.metadaten.id,
                von: try Kalendertag(jahr: 2026, monat: 1, tag: 1),
                bis: nil
            ),
            heute: tag
        )

        return (mehrereTermine, zweiteMitTerminen, pausiert, vollstaendig)
    }

    @Test("Ein Lauf über mehrere gleichzeitig fällige Serien schreibt alle neuen Zeilen in genau einem save()")
    func testMehrSerienLaufInEinemSave() async throws {
        let speicher = try neuerSpeicher()
        let tag = try heute()
        let (mehrereTermine, zweiteMitTerminen, pausiert, vollstaendig) = try await vierSerien(
            speicher: speicher,
            tag: tag
        )
        let aufrufeVorher = await speicher.anzahlSpeichernAufrufe

        let erzeugung: any WiederholungsErzeugung = speicher
        let ergebnis = try await erzeugung.vollstaendigenLaufDurchfuehren(heute: tag)

        #expect(
            await speicher.anzahlSpeichernAufrufe == aufrufeVorher + 1,
            "Ein Mehr-Serien-Lauf über zwei tatsächlich schreibende Serien ist trotzdem genau ein save()."
        )
        #expect(ergebnis.neueAusgabenJeSerie[mehrereTermine.metadaten.id]?.count == 3)
        #expect(ergebnis.neueAusgabenJeSerie[zweiteMitTerminen.metadaten.id]?.count == 2)
        #expect(ergebnis.neueAusgabenJeSerie[pausiert.metadaten.id] == nil)
        #expect(ergebnis.neueAusgabenJeSerie[vollstaendig.metadaten.id] == nil)
    }

    @Test(
        "Ein injizierter Speicherfehler mitten in einem Mehr-Serien-Lauf hinterlässt für keine der zwei fälligen Serien einen Teilbestand"
    )
    func testInjizierterFehlerHinterlaesstKeineSerieTeilbestand() async throws {
        let container = try AusgabenModelContainer.erzeugeInMemory()
        let speicher = SwiftDataSpeicher(container: container)
        let tag = try heute()
        let (mehrereTermine, zweiteMitTerminen, _, _) = try await vierSerien(speicher: speicher, tag: tag)

        let zustandVorher = try await speicher.lesen()
        await speicher.setzeNaechstenTestFehlerBeimSpeichern(InjizierterTestFehler.absichtlich)

        let erzeugung: any WiederholungsErzeugung = speicher
        await #expect(throws: InjizierterTestFehler.absichtlich) {
            _ = try await erzeugung.vollstaendigenLaufDurchfuehren(heute: tag)
        }

        let zustandNachher = try await speicher.lesen()
        #expect(zustandNachher.lokalerZaehler == zustandVorher.lokalerZaehler)

        let frischerSpeicher = SwiftDataSpeicher(container: container)
        let vorkommnisRepo: any WiederholungsVorkommnisRepository = frischerSpeicher
        #expect(
            try await vorkommnisRepo.vorkommnisse(serieID: mehrereTermine.metadaten.id).isEmpty,
            "Kein einziger Termin der ersten fälligen Serie darf trotz des Fehlschlags entstanden sein."
        )
        #expect(
            try await vorkommnisRepo.vorkommnisse(serieID: zweiteMitTerminen.metadaten.id).isEmpty,
            """
            Kein einziger Termin der zweiten fälligen Serie darf trotz des Fehlschlags entstanden \
            sein – nicht nur die zuletzt verarbeitete Serie bleibt leer (Invariante 13).
            """
        )
    }

    @Test("Absturz-während-Erzeugung mit mehreren fälligen Terminen derselben Serie hinterlässt keinen Teilbestand")
    func testAbsturzMitMehrerenTerminenDerselbenSerie() async throws {
        let container = try AusgabenModelContainer.erzeugeInMemory()
        let speicher = SwiftDataSpeicher(container: container)
        let tag = try heute()
        let anlage: any WiederholungsRegelAnlage = speicher
        let (serie, _) = try await anlage.anlegen(
            name: nil,
            startdatum: try Kalendertag(jahr: 2026, monat: 1, tag: 1),
            intervall: try Wiederholungsintervall(einheit: .monate, vielfaches: 1),
            anker: nil,
            vorlage: try vorlage(betragCent: 500),
            nacherzeugungsWahl: .vergangeneTermineNacherzeugen,
            heute: tag
        )

        await speicher.setzeNaechstenTestFehlerBeimSpeichern(InjizierterTestFehler.absichtlich)
        let erzeugung: any WiederholungsErzeugung = speicher
        await #expect(throws: InjizierterTestFehler.absichtlich) {
            _ = try await erzeugung.vollstaendigenLaufDurchfuehren(heute: tag)
        }

        let frischerSpeicher = SwiftDataSpeicher(container: container)
        let vorkommnisRepo: any WiederholungsVorkommnisRepository = frischerSpeicher
        #expect(try await vorkommnisRepo.vorkommnisse(serieID: serie.metadaten.id).isEmpty)

        // Ein erneuter, erfolgreicher Lauf holt anschließend alle drei Termine idempotent nach.
        let erzeugungFrisch: any WiederholungsErzeugung = frischerSpeicher
        let ergebnis = try await erzeugungFrisch.vollstaendigenLaufDurchfuehren(heute: tag)
        #expect(ergebnis.neueAusgabenJeSerie[serie.metadaten.id]?.count == 3)
    }

    @Test("Ein Lauf ohne jede fällige Serie liefert ein leeres Ergebnis, kein Fehler")
    func testLaufOhneFaelligeSerieLiefertLeeresErgebnis() async throws {
        let speicher = try neuerSpeicher()
        let erzeugung: any WiederholungsErzeugung = speicher
        let ergebnis = try await erzeugung.vollstaendigenLaufDurchfuehren(heute: try heute())
        #expect(ergebnis.neueAusgabenJeSerie.isEmpty)
    }
}
