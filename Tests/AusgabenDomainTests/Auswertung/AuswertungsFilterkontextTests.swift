import AusgabenDomain
import Foundation
import Testing

@Suite("AuswertungsFilterkontext")
struct AuswertungsFilterkontextTests {
    private func heute() throws -> Kalendertag { try Kalendertag(jahr: 2026, monat: 8, tag: 13) }

    // MARK: - aktuellerFilter / vorperiodeFilter (K11/UC-09)

    @Test("aktuellerFilter und vorperiodeFilter übernehmen identische Nicht-Zeitraum-Felder")
    func testFilterUebernehmenIdentischeFelder() throws {
        let kategorieID = UUID()
        let unterkategorieID = UUID()
        let haendlerID = UUID()
        let zahlungsquelleID = UUID()
        let kontext = AuswertungsFilterkontext(
            zeitraumArt: .aktuellerMonat,
            kategorieID: kategorieID,
            unterkategorieID: unterkategorieID,
            haendlerID: haendlerID,
            zahlungsquelleID: zahlungsquelleID,
            herkunft: .manuell,
            volltext: "supermarkt"
        )

        let aktuell = try kontext.aktuellerFilter(heute: heute())
        let vorperiode = try kontext.vorperiodeFilter(heute: heute())

        #expect(aktuell.kategorieID == kategorieID)
        #expect(aktuell.unterkategorieID == unterkategorieID)
        #expect(aktuell.haendlerID == haendlerID)
        #expect(aktuell.zahlungsquelleID == zahlungsquelleID)
        #expect(aktuell.herkunft == .manuell)
        #expect(aktuell.volltext == "supermarkt")

        #expect(vorperiode.kategorieID == aktuell.kategorieID)
        #expect(vorperiode.unterkategorieID == aktuell.unterkategorieID)
        #expect(vorperiode.haendlerID == aktuell.haendlerID)
        #expect(vorperiode.zahlungsquelleID == aktuell.zahlungsquelleID)
        #expect(vorperiode.herkunft == aktuell.herkunft)
        #expect(vorperiode.volltext == aktuell.volltext)
        #expect(vorperiode.zeitraum != aktuell.zeitraum)
    }

    @Test(
        "Alle sieben Auswertungszeitraumart-Fälle liefern denselben Vorperiode-Zeitraum wie Auswertungszeitraum selbst",
        arguments: [
            Auswertungszeitraumart.aktuellerMonat,
            .gewaehlterMonat(jahr: 2026, monat: 3),
            .kalenderjahr,
            .letztesKalenderjahr,
            .yearToDate,
            .letzte365Tage,
            .benutzerdefiniert(
                start: try! Kalendertag(jahr: 2026, monat: 1, tag: 1),
                ende: try! Kalendertag(jahr: 2026, monat: 3, tag: 1)
            ),
        ]
    )
    func testVorperiodeStimmtMitAuswertungszeitraumUeberein(art: Auswertungszeitraumart) throws {
        let heute = try heute()
        let kontext = AuswertungsFilterkontext(zeitraumArt: art)
        let erwarteterZeitraum = try Auswertungszeitraum(art: art, heute: heute)

        let vorperiodeFilter = try kontext.vorperiodeFilter(heute: heute)

        #expect(vorperiodeFilter.zeitraum == erwarteterZeitraum.vorperiode())
    }

    // MARK: - Abhängige Kategorie-/Unterkategorie-Filter (Entscheidung 15, Invariante 13)

    @Test("Kategoriewechsel setzt eine nicht mehr passende Unterkategorie zurück")
    func testKategoriewechselSetztNichtPassendeUnterkategorieZurueck() {
        let alteUnterkategorie = UUID()
        let neueKategorie = UUID()
        let kontext = AuswertungsFilterkontext(
            zeitraumArt: .aktuellerMonat,
            kategorieID: UUID(),
            unterkategorieID: alteUnterkategorie
        )

        let ergebnis = kontext.mitKategorie(neueKategorie, gueltigeUnterkategorienIDs: [UUID(), UUID()])

        #expect(ergebnis.kategorieID == neueKategorie)
        #expect(ergebnis.unterkategorieID == nil)
    }

    @Test("Kategoriewechsel behält eine weiterhin gültige Unterkategorie")
    func testKategoriewechselBehaeltGueltigeUnterkategorie() {
        let unterkategorie = UUID()
        let neueKategorie = UUID()
        let kontext = AuswertungsFilterkontext(
            zeitraumArt: .aktuellerMonat,
            kategorieID: UUID(),
            unterkategorieID: unterkategorie
        )

        let ergebnis = kontext.mitKategorie(neueKategorie, gueltigeUnterkategorienIDs: [unterkategorie])

        #expect(ergebnis.kategorieID == neueKategorie)
        #expect(ergebnis.unterkategorieID == unterkategorie)
    }

    @Test("Rücksetzen auf alle Kategorien (nil) setzt immer auch die Unterkategorie zurück")
    func testAlleKategorienSetztUnterkategorieImmerZurueck() {
        let unterkategorie = UUID()
        let kontext = AuswertungsFilterkontext(
            zeitraumArt: .aktuellerMonat,
            kategorieID: UUID(),
            unterkategorieID: unterkategorie
        )

        // Selbst wenn die aufrufende Ansicht (fälschlich) die bisherige Unterkategorie als weiterhin
        // gültig meldet, erzwingt kategorieID == nil trotzdem den Reset.
        let ergebnis = kontext.mitKategorie(nil, gueltigeUnterkategorienIDs: [unterkategorie])

        #expect(ergebnis.kategorieID == nil)
        #expect(ergebnis.unterkategorieID == nil)
    }

    @Test("Drill-down und Rücksprung im Kreisdiagramm verwenden denselben Code-Pfad wie ein regulärer Kategoriewechsel")
    func testDrillDownUndRuecksprungVerwendenMitKategorie() {
        let hauptkategorie = UUID()
        let unterkategorie = UUID()
        let kontextOhneAuswahl = AuswertungsFilterkontext(zeitraumArt: .aktuellerMonat)

        // Drill-down: Hauptkategorie wählen, dann Unterkategorie separat setzen (UI-Fluss) – über
        // `mitUnterkategorie(...)`, nicht per direkter Feldmutation (Opus-Review-Befund I-3, P9).
        let nachDrillDown = kontextOhneAuswahl.mitKategorie(
            hauptkategorie, gueltigeUnterkategorienIDs: [unterkategorie]
        ).mitUnterkategorie(unterkategorie)
        #expect(nachDrillDown.kategorieID == hauptkategorie)
        #expect(nachDrillDown.unterkategorieID == unterkategorie)

        // Rücksprung („alle Kategorien“) über denselben mitKategorie(...)-Aufruf.
        let nachRuecksprung = nachDrillDown.mitKategorie(nil, gueltigeUnterkategorienIDs: [unterkategorie])
        #expect(nachRuecksprung.kategorieID == nil)
        #expect(nachRuecksprung.unterkategorieID == nil)
    }

    // MARK: - mitUnterkategorie (Opus-Review-Befund I-3, P9)

    @Test("mitUnterkategorie setzt ausschließlich das Unterkategorie-Feld, alle übrigen Felder bleiben unverändert")
    func testMitUnterkategorieSetztNurDiesesFeld() {
        let kategorieID = UUID()
        let unterkategorieID = UUID()
        let kontext = AuswertungsFilterkontext(
            zeitraumArt: .kalenderjahr,
            kategorieID: kategorieID,
            haendlerID: UUID(),
            herkunft: .manuell,
            volltext: "supermarkt"
        )

        let ergebnis = kontext.mitUnterkategorie(unterkategorieID)

        #expect(ergebnis.unterkategorieID == unterkategorieID)
        #expect(ergebnis.kategorieID == kategorieID)
        #expect(ergebnis.zeitraumArt == kontext.zeitraumArt)
        #expect(ergebnis.haendlerID == kontext.haendlerID)
        #expect(ergebnis.herkunft == kontext.herkunft)
        #expect(ergebnis.volltext == kontext.volltext)

        let zurueckgesetzt = ergebnis.mitUnterkategorie(nil)
        #expect(zurueckgesetzt.unterkategorieID == nil)
        #expect(zurueckgesetzt.kategorieID == kategorieID)
    }
}
