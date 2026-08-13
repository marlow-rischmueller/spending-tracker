import AusgabenDomain
import Foundation
import Testing

/// Tests für `Ausgabe`: Zukunftsprüfung bei Neuanlage vs. deren ausdrückliches Fehlen beim Decodieren
/// von Bestandsdaten (K10), unabhängige Optionalität der Detailfelder (F-02) sowie Herkunft und
/// Papierkorb-Markierung.
@Suite("Ausgabe")
struct AusgabeTests {

    private func gueltigerBetrag() throws -> Geldbetrag {
        try Geldbetrag(cent: 1_999)
    }

    // MARK: - Zukunftsprüfung (F-02, Kapitel 5)

    @Test("Ausgabedatum gleich heute ist gültig")
    func testDatumGleichHeuteGueltig() throws {
        let heute = try Kalendertag(jahr: 2026, monat: 8, tag: 13)
        let ausgabe = try Ausgabe(
            metadaten: testMetadaten(),
            betrag: gueltigerBetrag(),
            datum: heute,
            heute: heute,
            kategorieID: UUID()
        )
        #expect(ausgabe.datum == heute)
    }

    @Test("Ausgabedatum in der Vergangenheit ist gültig")
    func testDatumInVergangenheitGueltig() throws {
        let heute = try Kalendertag(jahr: 2026, monat: 8, tag: 13)
        let datum = try Kalendertag(jahr: 2026, monat: 1, tag: 1)
        let ausgabe = try Ausgabe(
            metadaten: testMetadaten(),
            betrag: gueltigerBetrag(),
            datum: datum,
            heute: heute,
            kategorieID: UUID()
        )
        #expect(ausgabe.datum == datum)
    }

    @Test("Ausgabedatum in der Zukunft ist bei Neuanlage ungültig")
    func testDatumInZukunftUngueltig() throws {
        let heute = try Kalendertag(jahr: 2026, monat: 8, tag: 13)
        let datum = try Kalendertag(jahr: 2026, monat: 8, tag: 14)
        #expect(throws: AusgabeFehler.self) {
            _ = try Ausgabe(
                metadaten: try testMetadaten(),
                betrag: try gueltigerBetrag(),
                datum: datum,
                heute: heute,
                kategorieID: UUID()
            )
        }
    }

    // MARK: - Bestandsdaten sind von der Zukunftsprüfung ausgenommen (K10)

    @Test("Codable akzeptiert einen Bestandsdatensatz, dessen Datum inzwischen in der Zukunft liegt")
    func testCodableAkzeptiertZukuenftigWirkendenBestandsdatensatz() throws {
        // Simuliert eine rückwärts gestellte Geräteuhr: Der Datensatz wurde gültig mit "heute" =
        // 2026-08-13 angelegt, aber die aktuelle Systemzeit läge nach dem Ausgabedatum. K10 verlangt,
        // dass ein solcher Bestandsdatensatz beim reinen Laden trotzdem akzeptiert wird.
        let datum = try Kalendertag(jahr: 2026, monat: 8, tag: 13)
        let ausgabe = try Ausgabe(
            metadaten: try testMetadaten(),
            betrag: try gueltigerBetrag(),
            datum: datum,
            heute: datum,
            kategorieID: UUID()
        )
        let daten = try JSONEncoder().encode(ausgabe)
        let dekodiert = try JSONDecoder().decode(Ausgabe.self, from: daten)
        #expect(dekodiert == ausgabe)
    }

    // MARK: - Optionale Felder

    @Test("Alle Detailfelder sind unabhängig voneinander optional")
    func testDetailfelderUnabhaengigOptional() throws {
        let heute = try Kalendertag(jahr: 2026, monat: 8, tag: 13)
        let ausgabe = try Ausgabe(
            metadaten: try testMetadaten(),
            betrag: try gueltigerBetrag(),
            datum: heute,
            heute: heute,
            kategorieID: UUID(),
            unterkategorieID: nil,
            haendlerID: UUID(),
            zahlungsquelleID: nil,
            notiz: nil
        )
        #expect(ausgabe.unterkategorieID == nil)
        #expect(ausgabe.haendlerID != nil)
        #expect(ausgabe.zahlungsquelleID == nil)
        #expect(ausgabe.notiz == nil)
    }

    // MARK: - Herkunft und Papierkorb

    @Test("Herkunft unterscheidet manuell und wiederkehrend", arguments: [Herkunft.manuell, Herkunft.wiederkehrend])
    func testHerkunftWirdUebernommen(herkunft: Herkunft) throws {
        let heute = try Kalendertag(jahr: 2026, monat: 8, tag: 13)
        let ausgabe = try Ausgabe(
            metadaten: try testMetadaten(),
            betrag: try gueltigerBetrag(),
            datum: heute,
            heute: heute,
            kategorieID: UUID(),
            herkunft: herkunft
        )
        #expect(ausgabe.herkunft == herkunft)
    }

    @Test("Ohne Löschung ist geloeschtAm nil")
    func testOhneLoeschungGeloeschtAmNil() throws {
        let heute = try Kalendertag(jahr: 2026, monat: 8, tag: 13)
        let ausgabe = try Ausgabe(
            metadaten: try testMetadaten(),
            betrag: try gueltigerBetrag(),
            datum: heute,
            heute: heute,
            kategorieID: UUID()
        )
        #expect(ausgabe.geloeschtAm == nil)
    }

    @Test("Papierkorb-Markierung wird übernommen")
    func testPapierkorbMarkierungUebernommen() throws {
        let heute = try Kalendertag(jahr: 2026, monat: 8, tag: 13)
        let ausgabe = try Ausgabe(
            metadaten: try testMetadaten(),
            betrag: try gueltigerBetrag(),
            datum: heute,
            heute: heute,
            kategorieID: UUID(),
            geloeschtAm: heute
        )
        #expect(ausgabe.geloeschtAm == heute)
    }

    // MARK: - Papierkorb-Wither (F-10, UC-08)

    @Test("geloescht(am:) setzt geloeschtAm, alle Fachfelder bleiben unverändert")
    func testGeloeschtSetztGeloeschtAm() throws {
        let heute = try Kalendertag(jahr: 2026, monat: 8, tag: 13)
        let original = try Ausgabe(
            metadaten: try testMetadaten(),
            betrag: try gueltigerBetrag(),
            datum: heute,
            heute: heute,
            kategorieID: UUID(),
            notiz: "Testnotiz"
        )
        let geloescht = original.geloescht(am: heute)
        #expect(geloescht.geloeschtAm == heute)
        #expect(geloescht.betrag == original.betrag)
        #expect(geloescht.datum == original.datum)
        #expect(geloescht.kategorieID == original.kategorieID)
        #expect(geloescht.notiz == original.notiz)
        #expect(geloescht.metadaten == original.metadaten)
    }

    @Test("wiederhergestellt() setzt geloeschtAm auf nil")
    func testWiederhergestelltSetztGeloeschtAmNil() throws {
        let heute = try Kalendertag(jahr: 2026, monat: 8, tag: 13)
        let original = try Ausgabe(
            metadaten: try testMetadaten(),
            betrag: try gueltigerBetrag(),
            datum: heute,
            heute: heute,
            kategorieID: UUID(),
            geloeschtAm: heute
        )
        let wiederhergestellt = original.wiederhergestellt()
        #expect(wiederhergestellt.geloeschtAm == nil)
        #expect(wiederhergestellt.betrag == original.betrag)
        #expect(wiederhergestellt.datum == original.datum)
    }

    @Test("geloescht(am:) gefolgt von wiederhergestellt() ergibt wieder die ursprüngliche Ausgabe")
    func testGeloeschtUndWiederhergestelltRoundtrip() throws {
        let heute = try Kalendertag(jahr: 2026, monat: 8, tag: 13)
        let original = try Ausgabe(
            metadaten: try testMetadaten(),
            betrag: try gueltigerBetrag(),
            datum: heute,
            heute: heute,
            kategorieID: UUID()
        )
        let roundtrip = original.geloescht(am: heute).wiederhergestellt()
        #expect(roundtrip == original)
    }

    // MARK: - mitMetadaten (EntitaetMitMetadaten)

    @Test("mitMetadaten ersetzt ausschließlich die Metadaten")
    func testMitMetadatenErsetztNurMetadaten() throws {
        let heute = try Kalendertag(jahr: 2026, monat: 8, tag: 13)
        let original = try Ausgabe(
            metadaten: try testMetadaten(revision: 1),
            betrag: try gueltigerBetrag(),
            datum: heute,
            heute: heute,
            kategorieID: UUID(),
            notiz: "Testnotiz"
        )
        let neueMetadaten = try testMetadaten(revision: 7)
        let ersetzt = original.mitMetadaten(neueMetadaten)
        #expect(ersetzt.metadaten == neueMetadaten)
        #expect(ersetzt.betrag == original.betrag)
        #expect(ersetzt.datum == original.datum)
        #expect(ersetzt.kategorieID == original.kategorieID)
        #expect(ersetzt.notiz == original.notiz)
    }

    // MARK: - Codable

    @Test("Codable-Roundtrip liefert eine identische Ausgabe")
    func testCodableRoundtrip() throws {
        let heute = try Kalendertag(jahr: 2026, monat: 8, tag: 13)
        let original = try Ausgabe(
            metadaten: try testMetadaten(revision: 3),
            betrag: try gueltigerBetrag(),
            datum: heute,
            heute: heute,
            kategorieID: UUID(),
            unterkategorieID: UUID(),
            haendlerID: UUID(),
            zahlungsquelleID: UUID(),
            notiz: "Wocheneinkauf",
            herkunft: .wiederkehrend,
            geloeschtAm: nil
        )
        let daten = try JSONEncoder().encode(original)
        let dekodiert = try JSONDecoder().decode(Ausgabe.self, from: daten)
        #expect(dekodiert == original)
    }
}
