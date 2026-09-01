import AusgabenDomain
import Foundation
import Testing

/// Pflicht-Regressionstest zu Invariante 6 der P9-Akzeptanzmatrix (Opus-Review-Befund I-4/T-2): Nur
/// tatsächlich erzeugte `Ausgabe`-Zeilen fließen in Kennzahlen/Diagramme ein – Vorschau-Termine (F-12,
/// künftige, noch nicht erzeugte Instanzen einer wiederkehrenden Serie) sind über
/// `AusgabeRepository.suchen(...)` strukturell nicht erreichbar und deshalb nie enthalten.
///
/// Vor dieser Nachbesserung war dieser Sachverhalt nur durch das Typsystem plausibel (`Auswertung.*`
/// nimmt `[Ausgabe]` entgegen, `WiederholungsVorschau.kommendeTermine(...)` liefert
/// `WiederholungsFaelligkeitsberechnung.FaelligerTermin` – ein anderer Typ), aber durch keinen Test
/// belegt. Dieser Test führt die reale Erzeugung (`WiederholungsErzeugung`) bis „heute" durch, berechnet
/// unabhängig davon die Vorschau für einen Horizont danach und zeigt konkret: Die Vorschau-Termine
/// erscheinen weder unter den tatsächlich gespeicherten Ausgaben noch in den daraus berechneten
/// Kennzahlen.
@Suite("Auswertung – Invariante 6 (Vorschau-Termine)")
struct AuswertungVorschauInvarianteTests {
    @Test("Kommende, noch nicht erzeugte Vorschau-Termine fließen nicht in gespeicherte Ausgaben oder Kennzahlen ein")
    func testVorschauTermineFliessenNichtInKennzahlenEin() async throws {
        let fake = WiederholungsSpeicherFake()
        let heute = try tag(2026, 6, 15)
        let anlage: any WiederholungsRegelAnlage = fake
        let erzeugung: any WiederholungsErzeugung = fake

        let kategorieID = UUID()
        let (serie, _) = try await anlage.anlegen(
            name: "Miete",
            startdatum: try tag(2026, 1, 15),
            intervall: try monatlich(),
            anker: nil,
            vorlage: WiederholungsVorlage(betrag: try Geldbetrag(cent: 50_000), kategorieID: kategorieID),
            nacherzeugungsWahl: .vergangeneTermineNacherzeugen,
            heute: heute
        )

        // Realer Lauf bis „heute" – erzeugt Ausgaben für Januar bis Juni, aber (per Definition von
        // `bis: heute`) keine künftigen Termine.
        _ = try await erzeugung.vollstaendigenLaufDurchfuehren(heute: heute)
        let gespeicherteAusgaben = await fake.alleAusgaben()
        #expect(gespeicherteAusgaben.count == 6, "Januar bis Juni: sechs monatliche Termine bis einschließlich heute.")

        // Vorschau unabhängig davon berechnen: Horizont drei Monate über „heute" hinaus ergibt drei
        // weitere, künftige (noch nicht erzeugte) Termine.
        let serieRepo: any WiederholungsSerieRepository = fake
        let versionRepo: any WiederholungsRegelVersionRepository = fake
        let vorkommnisRepo: any WiederholungsVorkommnisRepository = fake
        let pauseRepo: any WiederholungspauseRepository = fake

        let geladeneSerie = try #require(try await serieRepo.finden(id: serie.metadaten.id))
        let versionen = try await versionRepo.versionen(serieID: serie.metadaten.id)
        let pausen = try await pauseRepo.pausen(serieID: serie.metadaten.id)
        let bereitsVorhanden = Set(
            try await vorkommnisRepo.vorkommnisse(serieID: serie.metadaten.id).map(\.faelligkeitsdatum))
        let horizont = try tag(2026, 9, 15)

        let vorschau = WiederholungsVorschau.kommendeTermine(
            serie: geladeneSerie,
            versionen: versionen,
            pausen: pausen,
            bereitsVorhanden: bereitsVorhanden,
            heute: heute,
            horizont: horizont
        )
        #expect(vorschau.count == 3, "Juli, August, September: drei künftige, noch nicht erzeugte Termine.")

        // Kern der Invariante: Kein Vorschau-Termin-Datum taucht unter den tatsächlich gespeicherten
        // Ausgaben auf – die Vorschau hat keinen eigenen, versehentlich geteilten Speicherpfad.
        let gespeicherteDaten = Set(gespeicherteAusgaben.map(\.datum))
        for termin in vorschau {
            #expect(
                !gespeicherteDaten.contains(termin.datum),
                "Vorschau-Termin \(termin.datum) darf nicht bereits als gespeicherte Ausgabe existieren.")
        }

        // Kennzahlen (Auswertung.*) rechnen ausschließlich mit den tatsächlich gespeicherten Ausgaben –
        // die drei Vorschau-Beträge (je 50.000 Cent) sind darin nicht enthalten.
        #expect(Auswertung.anzahl(gespeicherteAusgaben) == 6)
        #expect(Auswertung.gesamtsummeCent(gespeicherteAusgaben) == 6 * 50_000)
    }
}
