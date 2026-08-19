import AusgabenDomain
import Foundation
import Testing

@Suite("DateibasierteSicherungsVerwaltung – Aufbewahrungsregel (Invariante 12)")
struct SicherungsVerwaltungTests {
    private func neueVerwaltung() throws -> DateibasierteSicherungsVerwaltung {
        let verzeichnis = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        return try DateibasierteSicherungsVerwaltung(verzeichnis: verzeichnis)
    }

    private func heute() throws -> Kalendertag { try Kalendertag(jahr: 2026, monat: 8, tag: 30) }

    @Test("Ein Stand mit grund .vorImport wird automatisch angeheftet")
    func testVorImportWirdAutomatischAngeheftet() async throws {
        let verwaltung = try neueVerwaltung()
        let eintrag = try await verwaltung.anlegen(
            daten: Data("{}".utf8), grund: .vorImport, formatVersion: 1, heute: heute())
        #expect(eintrag.angeheftet)
    }

    @Test("Ein manueller Stand ist standardmäßig nicht angeheftet")
    func testManuellerStandIstStandardmaessigNichtAngeheftet() async throws {
        let verwaltung = try neueVerwaltung()
        let eintrag = try await verwaltung.anlegen(
            daten: Data("{}".utf8), grund: .manuell, formatVersion: 1, heute: heute())
        #expect(!eintrag.angeheftet)
    }

    @Test("Anheften und Lösen ändern den Status; ein unbekanntes id wirft nichtGefunden")
    func testAnheftenUndLoesen() async throws {
        let verwaltung = try neueVerwaltung()
        let eintrag = try await verwaltung.anlegen(
            daten: Data("{}".utf8), grund: .manuell, formatVersion: 1, heute: heute())
        try await verwaltung.anheften(id: eintrag.id)
        var alle = try await verwaltung.alle()
        #expect(alle.first?.angeheftet == true)

        try await verwaltung.loesen(id: eintrag.id)
        alle = try await verwaltung.alle()
        #expect(alle.first?.angeheftet == false)

        await #expect(throws: SicherungsVerwaltungFehler.nichtGefunden) {
            try await verwaltung.anheften(id: UUID())
        }
    }

    @Test("daten(fuer:) liefert den ursprünglich geschriebenen Inhalt zurück")
    func testDatenRoundtrip() async throws {
        let verwaltung = try neueVerwaltung()
        let inhalt = Data("Sicherungsinhalt".utf8)
        let eintrag = try await verwaltung.anlegen(daten: inhalt, grund: .manuell, formatVersion: 1, heute: heute())
        let gelesen = try await verwaltung.daten(fuer: eintrag)
        #expect(gelesen == inhalt)
    }

    @Test("11. Stand verdrängt den ältesten nicht-angehefteten Stand")
    func test11TerStandVerdraengtAeltestenNichtAngehefteten() async throws {
        let verwaltung = try neueVerwaltung()
        let tag = try heute()
        var erster: SicherungsEintrag?
        for i in 0..<10 {
            let eintrag = try await verwaltung.anlegen(
                daten: Data("\(i)".utf8), grund: .manuell, formatVersion: 1, heute: tag
            )
            if i == 0 { erster = eintrag }
        }
        #expect(try await verwaltung.alle().count == 10)

        _ = try await verwaltung.anlegen(daten: Data("elfter".utf8), grund: .manuell, formatVersion: 1, heute: tag)

        let alle = try await verwaltung.alle()
        #expect(alle.count == 10, "Der 11. Stand verdrängt den ältesten, die Gesamtzahl bleibt bei 10.")
        let ersterNochVorhanden = alle.contains { $0.id == erster?.id }
        #expect(!ersterNochVorhanden, "Der älteste (erste) Stand muss verdrängt worden sein.")
    }

    @Test("Eine angeheftete Sicherung übersteht die 10-Stände-Grenze")
    func testAngehefteteSicherungUebersteht10StaendeGrenze() async throws {
        let verwaltung = try neueVerwaltung()
        let tag = try heute()
        let angeheftet = try await verwaltung.anlegen(
            daten: Data("angeheftet".utf8), grund: .vorImport, formatVersion: 1, heute: tag)
        for i in 0..<10 {
            _ = try await verwaltung.anlegen(daten: Data("\(i)".utf8), grund: .manuell, formatVersion: 1, heute: tag)
        }
        let alle = try await verwaltung.alle()
        #expect(
            alle.contains { $0.id == angeheftet.id }, "Der angeheftete Stand darf nie automatisch bereinigt werden.")
    }

    @Test(
        "Ein nicht angehefteter Stand älter als 30 Tage wird bereinigt, 30 Tage exakt (Grenzfall) wird nicht bereinigt")
    func test30TageGrenzeNichtAngeheftet() async throws {
        let verwaltung = try neueVerwaltung()
        let heute = try heute()
        let genau30TageAlt = heute.plus(tage: -30)
        let eintrag = try await verwaltung.anlegen(
            daten: Data("alt".utf8), grund: .manuell, formatVersion: 1, heute: genau30TageAlt)

        // Ein zweiter Anlagevorgang löst die Aufbewahrungsregel für `heute` erneut aus.
        _ = try await verwaltung.anlegen(daten: Data("neu".utf8), grund: .manuell, formatVersion: 1, heute: heute)

        let alle = try await verwaltung.alle()
        #expect(alle.contains { $0.id == eintrag.id }, "Exakt 30 Tage alt ist noch nicht „älter als 30 Tage“.")
    }

    @Test("Ein nicht angehefteter Stand älter als 30 Tage wird tatsächlich bereinigt (Opus-Review-Befund B-6)")
    func test30TageGrenzeEntferntTatsaechlichAeltereStaende() async throws {
        let verwaltung = try neueVerwaltung()
        let heute = try heute()
        let einunddreissigTageAlt = heute.plus(tage: -31)
        let eintrag = try await verwaltung.anlegen(
            daten: Data("alt".utf8), grund: .manuell, formatVersion: 1, heute: einunddreissigTageAlt
        )

        // Ein zweiter Anlagevorgang löst die Aufbewahrungsregel für `heute` erneut aus.
        _ = try await verwaltung.anlegen(daten: Data("neu".utf8), grund: .manuell, formatVersion: 1, heute: heute)

        let alle = try await verwaltung.alle()
        #expect(
            !alle.contains { $0.id == eintrag.id },
            "Ein nicht angehefteter, 31 Tage alter Stand muss durch die Aufbewahrungsregel entfernt werden."
        )
    }

    @Test("Eine angeheftete Sicherung übersteht die 30-Tage-Grenze")
    func testAngehefteteSicherungUebersteht30TageGrenze() async throws {
        let verwaltung = try neueVerwaltung()
        let heute = try heute()
        let weitZurueck = heute.plus(tage: -100)
        let angeheftet = try await verwaltung.anlegen(
            daten: Data("alt".utf8), grund: .vorImport, formatVersion: 1, heute: weitZurueck
        )
        _ = try await verwaltung.anlegen(daten: Data("neu".utf8), grund: .manuell, formatVersion: 1, heute: heute)

        let alle = try await verwaltung.alle()
        #expect(alle.contains { $0.id == angeheftet.id })
    }

    @Test("Stabile Reihenfolge bei Gleichstand-Tag über sequenz")
    func testStabileReihenfolgeUeberSequenz() async throws {
        let verwaltung = try neueVerwaltung()
        let tag = try heute()
        let erster = try await verwaltung.anlegen(daten: Data("1".utf8), grund: .manuell, formatVersion: 1, heute: tag)
        let zweiter = try await verwaltung.anlegen(daten: Data("2".utf8), grund: .manuell, formatVersion: 1, heute: tag)
        #expect(erster.sequenz < zweiter.sequenz)

        // `alle()` liefert neueste zuerst; bei Gleichstand im Tag entscheidet die höhere sequenz.
        let alle = try await verwaltung.alle()
        #expect(alle.first?.id == zweiter.id)
    }

    @Test("loeschen entfernt einen Stand endgültig, ein unbekanntes id wirft nichtGefunden")
    func testLoeschen() async throws {
        let verwaltung = try neueVerwaltung()
        let eintrag = try await verwaltung.anlegen(
            daten: Data("x".utf8), grund: .manuell, formatVersion: 1, heute: heute())
        try await verwaltung.loeschen(id: eintrag.id)
        #expect(try await verwaltung.alle().isEmpty)

        await #expect(throws: SicherungsVerwaltungFehler.nichtGefunden) {
            try await verwaltung.loeschen(id: UUID())
        }
    }
}
