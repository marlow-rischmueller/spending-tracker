import AusgabenDomain
import Foundation
import Testing

/// Tests für `Aenderungskennungsvergabe`: reine Umsetzung der Vergaberegel aus ADR-009 §4.3.
@Suite("Aenderungskennungsvergabe")
struct AenderungskennungsvergabeTests {

    // MARK: - vergeben(installationszustand:vorherigeRevision:)

    @Test("Erste Vergabe bei leerem Zähler ergibt Revision 1")
    func testErsteVergabeErgibtRevisionEins() {
        let geraeteID = UUID()
        var zustand = Installationszustand(geraeteID: geraeteID)
        let kennung = Aenderungskennungsvergabe.vergeben(installationszustand: &zustand, vorherigeRevision: 0)
        #expect(kennung.revision == 1)
        #expect(kennung.geraeteID == geraeteID)
        #expect(zustand.lokalerZaehler == 1)
    }

    @Test("Wiederholte lokale Änderungen erhöhen die Revision fortlaufend")
    func testWiederholteAenderungenFortlaufend() {
        var zustand = Installationszustand(geraeteID: UUID())
        let erste = Aenderungskennungsvergabe.vergeben(installationszustand: &zustand, vorherigeRevision: 0)
        let zweite = Aenderungskennungsvergabe.vergeben(
            installationszustand: &zustand, vorherigeRevision: erste.revision)
        let dritte = Aenderungskennungsvergabe.vergeben(
            installationszustand: &zustand, vorherigeRevision: zweite.revision)
        #expect(erste.revision == 1)
        #expect(zweite.revision == 2)
        #expect(dritte.revision == 3)
    }

    @Test("Eine zuvor empfangene, höhere Revision hebt den nächsten lokalen Wert über sie")
    func testEmpfangeneHoehereRevisionWirdUeberschritten() {
        // Simuliert: Ein Import hat den Zähler bereits auf 50 gehoben (empfangene fremde Fassung mit
        // Revision 50), aber die zu ändernde Entität selbst trug lokal nur Revision 3.
        var zustand = Installationszustand(geraeteID: UUID(), lokalerZaehler: 50)
        let kennung = Aenderungskennungsvergabe.vergeben(installationszustand: &zustand, vorherigeRevision: 3)
        #expect(kennung.revision == 51)
        #expect(zustand.lokalerZaehler == 51)
    }

    @Test("Eine höhere Entitätsrevision als der Zähler bestimmt das Ergebnis")
    func testHoehereEntitaetsrevisionAlsZaehler() {
        var zustand = Installationszustand(geraeteID: UUID(), lokalerZaehler: 2)
        let kennung = Aenderungskennungsvergabe.vergeben(installationszustand: &zustand, vorherigeRevision: 10)
        #expect(kennung.revision == 11)
        #expect(zustand.lokalerZaehler == 11)
    }

    // MARK: - metadatenFuerSchreiben(id:bestehend:heute:installationszustand:)

    @Test("Neuanlage setzt erstelltAm und geaendertAm auf heute und vergibt Revision 1")
    func testNeuanlageSetztHeuteUndRevisionEins() throws {
        var zustand = Installationszustand(geraeteID: UUID())
        let heute = try Kalendertag(jahr: 2026, monat: 8, tag: 13)
        let id = UUID()
        let metadaten = try Aenderungskennungsvergabe.metadatenFuerSchreiben(
            id: id,
            bestehend: nil,
            heute: heute,
            installationszustand: &zustand
        )
        #expect(metadaten.id == id)
        #expect(metadaten.erstelltAm == heute)
        #expect(metadaten.geaendertAm == heute)
        #expect(metadaten.aenderungskennung.revision == 1)
    }

    @Test("Aktualisierung erhält erstelltAm, aktualisiert geaendertAm und erhöht die Revision")
    func testAktualisierungErhaeltErstelltAm() throws {
        var zustand = Installationszustand(geraeteID: UUID())
        let angelegtAm = try Kalendertag(jahr: 2026, monat: 1, tag: 1)
        let bearbeitetAm = try Kalendertag(jahr: 2026, monat: 8, tag: 13)
        let id = UUID()

        let bestehend = try Aenderungskennungsvergabe.metadatenFuerSchreiben(
            id: id,
            bestehend: nil,
            heute: angelegtAm,
            installationszustand: &zustand
        )
        let aktualisiert = try Aenderungskennungsvergabe.metadatenFuerSchreiben(
            id: id,
            bestehend: bestehend,
            heute: bearbeitetAm,
            installationszustand: &zustand
        )

        #expect(aktualisiert.erstelltAm == angelegtAm)
        #expect(aktualisiert.geaendertAm == bearbeitetAm)
        #expect(aktualisiert.aenderungskennung.revision == bestehend.aenderungskennung.revision + 1)
    }

    @Test("Schreiben mit heute vor dem bestehenden erstelltAm wird abgelehnt")
    func testHeuteVorErstelltAmWirdAbgelehnt() throws {
        var zustand = Installationszustand(geraeteID: UUID())
        let erstelltAm = try Kalendertag(jahr: 2026, monat: 8, tag: 13)
        let vorherigesDatum = try Kalendertag(jahr: 2026, monat: 1, tag: 1)
        let id = UUID()

        let bestehend = try Aenderungskennungsvergabe.metadatenFuerSchreiben(
            id: id,
            bestehend: nil,
            heute: erstelltAm,
            installationszustand: &zustand
        )

        #expect(throws: EntitaetsMetadatenFehler.self) {
            _ = try Aenderungskennungsvergabe.metadatenFuerSchreiben(
                id: id,
                bestehend: bestehend,
                heute: vorherigesDatum,
                installationszustand: &zustand
            )
        }
    }

    @Test("Die geraeteID der Kennung entspricht der geraeteID der Installation")
    func testGeraeteIDDerKennungEntsprichtInstallation() {
        let geraeteID = UUID()
        var zustand = Installationszustand(geraeteID: geraeteID)
        let kennung = Aenderungskennungsvergabe.vergeben(installationszustand: &zustand, vorherigeRevision: 0)
        #expect(kennung.geraeteID == geraeteID)
    }
}
