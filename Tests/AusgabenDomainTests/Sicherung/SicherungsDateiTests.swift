import AusgabenDomain
import Foundation
import Testing

@Suite("SicherungsDatei – Codable, Formatversion")
struct SicherungsDateiTests {
    private func vollstaendigeDatei(formatVersion: Int = SicherungsDatei.aktuelleFormatVersion) throws
        -> SicherungsDatei
    {
        let tag = try testTag()
        let kategorie = try testKategorie(tag: tag)
        let unterkategorie = try testUnterkategorie(elternKategorieID: kategorie.metadaten.id, tag: tag)
        let haendler = try testHaendler(tag: tag)
        let zahlungsquelle = try testZahlungsquelle(tag: tag)
        let ausgabe = try testAusgabe(datum: tag, kategorieID: kategorie.metadaten.id)
        let grabstein = testGrabstein()
        return SicherungsDatei(
            formatVersion: formatVersion,
            erstelltAm: tag,
            appVersion: "1.0",
            geraeteID: UUID(),
            kategorien: [kategorie],
            unterkategorien: [unterkategorie],
            haendler: [haendler],
            zahlungsquellen: [zahlungsquelle],
            ausgaben: [ausgabe],
            ausgabenGrabsteine: [grabstein]
        )
    }

    @Test("Codable-Roundtrip über alle sechs Listen liefert eine identische Datei")
    func testCodableRoundtrip() throws {
        let datei = try vollstaendigeDatei()
        let kodiert = try JSONEncoder().encode(datei)
        let dekodiert = try JSONDecoder().decode(SicherungsDatei.self, from: kodiert)
        #expect(dekodiert == datei)
    }

    @Test("Eine unbekannte (neuere) Formatversion wird beim Decodieren abgelehnt")
    func testUnbekannteFormatVersionWirdAbgelehnt() throws {
        let datei = try vollstaendigeDatei(formatVersion: SicherungsDatei.aktuelleFormatVersion + 1)
        let kodiert = try JSONEncoder().encode(datei)
        #expect(throws: (any Error).self) {
            try JSONDecoder().decode(SicherungsDatei.self, from: kodiert)
        }
    }

    @Test("Die aktuelle Formatversion wird akzeptiert")
    func testAktuelleFormatVersionWirdAkzeptiert() throws {
        let datei = try vollstaendigeDatei()
        let kodiert = try JSONEncoder().encode(datei)
        let dekodiert = try JSONDecoder().decode(SicherungsDatei.self, from: kodiert)
        #expect(dekodiert.formatVersion == SicherungsDatei.aktuelleFormatVersion)
    }

    @Test("hoechsteRevision liefert 0 für eine leere Datei und das Maximum über alle sechs Listen sonst")
    func testHoechsteRevision() throws {
        let tag = try testTag()
        let leer = SicherungsDatei(
            erstelltAm: tag, appVersion: "1.0", geraeteID: UUID(),
            kategorien: [], unterkategorien: [], haendler: [], zahlungsquellen: [], ausgaben: [], ausgabenGrabsteine: []
        )
        #expect(leer.hoechsteRevision() == 0)

        let kategorie = try testKategorie(revision: 3, tag: tag)
        let grabstein = testGrabstein(revision: 9)
        let datei = SicherungsDatei(
            erstelltAm: tag, appVersion: "1.0", geraeteID: UUID(),
            kategorien: [kategorie], unterkategorien: [], haendler: [], zahlungsquellen: [], ausgaben: [],
            ausgabenGrabsteine: [grabstein]
        )
        #expect(datei.hoechsteRevision() == 9)
    }
}
