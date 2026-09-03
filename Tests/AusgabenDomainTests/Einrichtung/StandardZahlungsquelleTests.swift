import AusgabenDomain
import Foundation
import Testing

/// T-06 und T-06a: die reinen Regeln der Standard-Zahlungsquelle (P9.1, E-10).
@Suite("StandardZahlungsquelle – Ermittlung und Normalisierung")
struct StandardZahlungsquelleTests {

    private func quelle(
        id: UUID = UUID(),
        name: String,
        sortierung: Int = 0,
        istStandard: Bool = false,
        archiviert: Bool = false
    ) throws -> Zahlungsquelle {
        let tag = try Kalendertag(jahr: 2026, monat: 1, tag: 1)
        return try Zahlungsquelle(
            metadaten: try EntitaetsMetadaten(
                id: id,
                erstelltAm: tag,
                geaendertAm: tag,
                aenderungskennung: Aenderungskennung(revision: 1, geraeteID: UUID())
            ),
            name: name,
            sortierung: sortierung,
            istStandard: istStandard,
            archiviert: archiviert
        )
    }

    /// Zwei UUIDs mit garantierter Ordnung, damit der Tie-Break-Test nicht vom Zufall abhängt.
    private func geordneteIDs() throws -> (kleiner: UUID, groesser: UUID) {
        let ersteID = try #require(UUID(uuidString: "00000000-0000-4000-8000-000000000001"))
        let zweiteID = try #require(UUID(uuidString: "FFFFFFFF-0000-4000-8000-000000000002"))
        #expect(ersteID.uuidString < zweiteID.uuidString)
        return (ersteID, zweiteID)
    }

    // MARK: - T-06: ermitteln

    @Test("Genau eine aktive markierte Quelle ist die wirksame Standardquelle")
    func testEineMarkierteQuelle() throws {
        let bar = try quelle(name: "Bar", sortierung: 0)
        let karte = try quelle(name: "Karte", sortierung: 1, istStandard: true)
        let ermittelt = StandardZahlungsquelle.ermitteln([bar, karte])
        #expect(ermittelt == karte)
    }

    @Test("Ohne Markierung ist eine einzige aktive Quelle die wirksame Standardquelle")
    func testEinzigeAktiveQuelleOhneMarkierung() throws {
        let bar = try quelle(name: "Bar")
        let archivierte = try quelle(name: "Altes Konto", sortierung: 1, archiviert: true)
        #expect(StandardZahlungsquelle.ermitteln([bar, archivierte]) == bar)
    }

    @Test("Ohne aktive Quelle gibt es keine wirksame Standardquelle")
    func testKeineAktiveQuelle() throws {
        #expect(StandardZahlungsquelle.ermitteln([]) == nil)
        let nurArchivierte = try quelle(name: "Altes Konto", archiviert: true)
        #expect(StandardZahlungsquelle.ermitteln([nurArchivierte]) == nil)
    }

    @Test("Mehrere aktive Quellen ohne Markierung ergeben keine wirksame Standardquelle")
    func testMehrereAktiveOhneMarkierung() throws {
        let bar = try quelle(name: "Bar", sortierung: 0)
        let karte = try quelle(name: "Karte", sortierung: 1)
        #expect(StandardZahlungsquelle.ermitteln([bar, karte]) == nil)
    }

    @Test("Mehrere markierte aktive Quellen: kleinste sortierung gewinnt, unabhängig von der Reihenfolge")
    func testMehrereMarkierteNachSortierung() throws {
        let frueh = try quelle(name: "Bar", sortierung: 0, istStandard: true)
        let spaet = try quelle(name: "Karte", sortierung: 5, istStandard: true)
        #expect(StandardZahlungsquelle.ermitteln([frueh, spaet]) == frueh)
        #expect(StandardZahlungsquelle.ermitteln([spaet, frueh]) == frueh)
    }

    @Test("Gleichstand in sortierung wird über die UUID deterministisch aufgelöst")
    func testGleichstandUeberUUID() throws {
        let ids = try geordneteIDs()
        let kleinere = try quelle(id: ids.kleiner, name: "Bar", sortierung: 3, istStandard: true)
        let groessere = try quelle(id: ids.groesser, name: "Karte", sortierung: 3, istStandard: true)
        #expect(StandardZahlungsquelle.ermitteln([kleinere, groessere]) == kleinere)
        #expect(StandardZahlungsquelle.ermitteln([groessere, kleinere]) == kleinere)
    }

    @Test("Eine markierte, aber archivierte Quelle ist nie die wirksame Standardquelle (I-6)")
    func testArchivierteMarkierteQuelle() throws {
        let archivierteMarkierte = try quelle(name: "Altes Konto", sortierung: 0, istStandard: true, archiviert: true)
        let bar = try quelle(name: "Bar", sortierung: 1)
        let karte = try quelle(name: "Karte", sortierung: 2)

        // Regel 2 greift, weil nur eine aktive Quelle existiert.
        #expect(StandardZahlungsquelle.ermitteln([archivierteMarkierte, bar]) == bar)
        // Bei zwei aktiven, unmarkierten Quellen bleibt es bei „keine" – die archivierte Markierung
        // wird nicht als Ersatz herangezogen.
        #expect(StandardZahlungsquelle.ermitteln([archivierteMarkierte, bar, karte]) == nil)
    }

    // MARK: - T-06a: normalisieren

    @Test("Mehrere Markierungen werden auf genau eine reduziert")
    func testNormalisierungReduziertAufEine() throws {
        let frueh = try quelle(name: "Bar", sortierung: 0, istStandard: true)
        let mitte = try quelle(name: "Karte", sortierung: 1, istStandard: true)
        let spaet = try quelle(name: "Konto", sortierung: 2, istStandard: true)

        let normalisierung = StandardZahlungsquelle.normalisieren([spaet, frueh, mitte])
        #expect(normalisierung.markierungBleibt == frueh.metadaten.id)
        #expect(normalisierung.markierungenLoeschen.map(\.metadaten.id) == [mitte.metadaten.id, spaet.metadaten.id])
        #expect(normalisierung.istUnveraendert == false)
    }

    @Test("Die Markierung einer archivierten Quelle wird gelöscht")
    func testNormalisierungLoeschtArchivierteMarkierung() throws {
        let archivierte = try quelle(name: "Altes Konto", sortierung: 0, istStandard: true, archiviert: true)
        let bar = try quelle(name: "Bar", sortierung: 1, istStandard: true)

        let normalisierung = StandardZahlungsquelle.normalisieren([archivierte, bar])
        #expect(normalisierung.markierungBleibt == bar.metadaten.id)
        #expect(normalisierung.markierungenLoeschen.map(\.metadaten.id) == [archivierte.metadaten.id])
    }

    @Test("Trägt nur eine archivierte Quelle die Markierung, bleibt danach keine übrig")
    func testNormalisierungOhneAktivenGewinner() throws {
        let archivierte = try quelle(name: "Altes Konto", sortierung: 0, istStandard: true, archiviert: true)
        let bar = try quelle(name: "Bar", sortierung: 1)

        let normalisierung = StandardZahlungsquelle.normalisieren([archivierte, bar])
        #expect(normalisierung.markierungBleibt == nil)
        #expect(normalisierung.markierungenLoeschen.map(\.metadaten.id) == [archivierte.metadaten.id])
    }

    @Test("Ohne jede Markierung verändert die Normalisierung nichts – sie vergibt nie eine neue")
    func testNormalisierungVergibtKeineMarkierung() throws {
        let bar = try quelle(name: "Bar", sortierung: 0)
        let karte = try quelle(name: "Karte", sortierung: 1)

        let normalisierung = StandardZahlungsquelle.normalisieren([bar, karte])
        #expect(normalisierung.markierungBleibt == nil)
        #expect(normalisierung.istUnveraendert)

        // Auch bei genau einer aktiven Quelle wird nichts geschrieben: Die Ableitungsregel 2 liefert
        // bereits eine wirksame Standardquelle, ohne den Bestand zu verändern.
        let einzelne = StandardZahlungsquelle.normalisieren([bar])
        #expect(einzelne.istUnveraendert)
        #expect(StandardZahlungsquelle.ermitteln([bar]) == bar)
    }

    @Test("Eine einzelne gültige Markierung bleibt unangetastet")
    func testNormalisierungLaesstGueltigenBestandInRuhe() throws {
        let bar = try quelle(name: "Bar", sortierung: 0, istStandard: true)
        let karte = try quelle(name: "Karte", sortierung: 1)

        let normalisierung = StandardZahlungsquelle.normalisieren([bar, karte])
        #expect(normalisierung.markierungBleibt == bar.metadaten.id)
        #expect(normalisierung.istUnveraendert)
    }

    @Test("Ermittlung liefert vor und nach der Normalisierung dasselbe Ergebnis")
    func testErmittlungStimmtMitNormalisierungUeberein() throws {
        let archivierte = try quelle(name: "Altes Konto", sortierung: 0, istStandard: true, archiviert: true)
        let frueh = try quelle(name: "Bar", sortierung: 1, istStandard: true)
        let spaet = try quelle(name: "Karte", sortierung: 2, istStandard: true)
        let bestand = [spaet, archivierte, frueh]

        let normalisierung = StandardZahlungsquelle.normalisieren(bestand)
        let zuLoeschen = Set(normalisierung.markierungenLoeschen.map(\.metadaten.id))
        let bereinigt = try bestand.map { vorher in
            try Zahlungsquelle(
                metadaten: vorher.metadaten,
                name: vorher.name,
                symbol: vorher.symbol,
                sortierung: vorher.sortierung,
                istStandard: vorher.istStandard && !zuLoeschen.contains(vorher.metadaten.id),
                archiviert: vorher.archiviert
            )
        }
        #expect(StandardZahlungsquelle.ermitteln(bestand)?.metadaten.id == frueh.metadaten.id)
        #expect(StandardZahlungsquelle.ermitteln(bereinigt)?.metadaten.id == frueh.metadaten.id)
    }
}
