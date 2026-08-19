import AusgabenDomain
import Foundation
import Testing

/// Tests für `EindeutigkeitsValidierung` (Opus-Review-Befund B-1: eine Sicherungsdatei mit doppelt
/// vergebenen IDs brachte `Dictionary(uniqueKeysWithValues:)` in `ReferentielleValidierung`/
/// `Zusammenfuehrung`/`ImportOrchestrierung` zum Absturz, statt mit einer deutschen Meldung
/// abgelehnt zu werden).
@Suite("EindeutigkeitsValidierung")
struct EindeutigkeitsValidierungTests {
    @Test("Ein vollständiger Bestand ohne doppelte IDs wird akzeptiert")
    func testKeineDoppelten() throws {
        let tag = try testTag()
        try EindeutigkeitsValidierung.pruefen(
            kategorien: [try testKategorie(tag: tag)],
            unterkategorien: [try testUnterkategorie(elternKategorieID: UUID(), tag: tag)],
            haendler: [try testHaendler(tag: tag)],
            zahlungsquellen: [try testZahlungsquelle(tag: tag)],
            ausgaben: [try testAusgabe(datum: tag, kategorieID: UUID())],
            ausgabenGrabsteine: [testGrabstein()]
        )
    }

    @Test("Eine doppelte Kategorie-ID wird abgelehnt")
    func testDoppelteKategorieID() throws {
        let tag = try testTag()
        let id = UUID()
        let a = try testKategorie(id: id, name: "A", tag: tag)
        let b = try testKategorie(id: id, name: "B", tag: tag)
        #expect {
            try EindeutigkeitsValidierung.pruefen(
                kategorien: [a, b], unterkategorien: [], haendler: [], zahlungsquellen: [], ausgaben: [],
                ausgabenGrabsteine: []
            )
        } throws: { fehler in
            guard case ImportFehler.doppelteIDs(let ids) = fehler else { return false }
            return ids == [id]
        }
    }

    @Test("Eine doppelte Unterkategorie-ID wird abgelehnt")
    func testDoppelteUnterkategorieID() throws {
        let tag = try testTag()
        let id = UUID()
        let a = try testUnterkategorie(id: id, elternKategorieID: UUID(), name: "A", tag: tag)
        let b = try testUnterkategorie(id: id, elternKategorieID: UUID(), name: "B", tag: tag)
        #expect(throws: ImportFehler.self) {
            try EindeutigkeitsValidierung.pruefen(
                kategorien: [], unterkategorien: [a, b], haendler: [], zahlungsquellen: [], ausgaben: [],
                ausgabenGrabsteine: []
            )
        }
    }

    @Test("Eine doppelte Händler-ID wird abgelehnt")
    func testDoppelteHaendlerID() throws {
        let tag = try testTag()
        let id = UUID()
        let a = try testHaendler(id: id, anzeigename: "A", tag: tag)
        let b = try testHaendler(id: id, anzeigename: "B", tag: tag)
        #expect(throws: ImportFehler.self) {
            try EindeutigkeitsValidierung.pruefen(
                kategorien: [], unterkategorien: [], haendler: [a, b], zahlungsquellen: [], ausgaben: [],
                ausgabenGrabsteine: []
            )
        }
    }

    @Test("Eine doppelte Zahlungsquelle-ID wird abgelehnt")
    func testDoppelteZahlungsquelleID() throws {
        let tag = try testTag()
        let id = UUID()
        let a = try testZahlungsquelle(id: id, name: "A", tag: tag)
        let b = try testZahlungsquelle(id: id, name: "B", tag: tag)
        #expect(throws: ImportFehler.self) {
            try EindeutigkeitsValidierung.pruefen(
                kategorien: [], unterkategorien: [], haendler: [], zahlungsquellen: [a, b], ausgaben: [],
                ausgabenGrabsteine: []
            )
        }
    }

    @Test("Eine doppelte Ausgabe-ID wird abgelehnt")
    func testDoppelteAusgabeID() throws {
        let tag = try testTag()
        let id = UUID()
        let a = try testAusgabe(id: id, betragCent: 100, datum: tag, kategorieID: UUID())
        let b = try testAusgabe(id: id, betragCent: 200, datum: tag, kategorieID: UUID())
        #expect(throws: ImportFehler.self) {
            try EindeutigkeitsValidierung.pruefen(
                kategorien: [], unterkategorien: [], haendler: [], zahlungsquellen: [], ausgaben: [a, b],
                ausgabenGrabsteine: []
            )
        }
    }

    @Test("Eine Ausgabe und ein Grabstein mit identischer ID werden abgelehnt (gemeinsamer ID-Raum)")
    func testAusgabeUndGrabsteinTeilenSichDenselbenIDRaum() throws {
        let tag = try testTag()
        let id = UUID()
        let ausgabe = try testAusgabe(id: id, datum: tag, kategorieID: UUID())
        let grabstein = testGrabstein(id: id)
        #expect(throws: ImportFehler.self) {
            try EindeutigkeitsValidierung.pruefen(
                kategorien: [], unterkategorien: [], haendler: [], zahlungsquellen: [], ausgaben: [ausgabe],
                ausgabenGrabsteine: [grabstein]
            )
        }
    }

    @Test("ImportOrchestrierung.init lehnt eine Datei mit doppelten IDs ab, statt abzustürzen")
    func testImportOrchestrierungInitLehntDoppelteIDsAb() throws {
        let tag = try testTag()
        let id = UUID()
        let a = try testUnterkategorie(id: id, elternKategorieID: UUID(), name: "A", tag: tag)
        let b = try testUnterkategorie(id: id, elternKategorieID: UUID(), name: "B", tag: tag)
        let datei = SicherungsDatei(
            erstelltAm: tag, appVersion: "1.0", geraeteID: UUID(),
            kategorien: [], unterkategorien: [a, b], haendler: [], zahlungsquellen: [], ausgaben: [],
            ausgabenGrabsteine: []
        )
        let bestand = LokalerBestand(
            kategorien: [], unterkategorien: [], haendler: [], zahlungsquellen: [], ausgaben: [], grabsteine: []
        )
        #expect(throws: ImportFehler.self) {
            _ = try ImportOrchestrierung(bestand: bestand, datei: datei)
        }
    }
}
