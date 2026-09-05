import AusgabenDomain
import Foundation
import Testing

/// P9.1 Schritt 8: Formatversion 2 der Sicherungsdatei (E-4, **T-22**, **T-29**).
///
/// Der Schwerpunkt liegt auf der Abwärtskompatibilität: Eine Formatversion-1-Datei muss weiterhin
/// vollständig lesbar sein, und zwar **anhand echten JSON-Textes ohne das neue Feld** – ein
/// Codable-Rundlauf über den heutigen Typ könnte das gar nicht belegen, weil er das Feld immer
/// mitschreibt.
@Suite("SicherungsDatei – Formatversion 2")
struct SicherungsDateiFormatVersion2Tests {

    private func logoFassung(haendlerID: UUID, fuellwert: UInt8 = 0xA1, anzahl: Int = 512) -> HaendlerLogoFassung {
        let daten = Data(repeating: fuellwert, count: anzahl)
        return HaendlerLogoFassung(
            haendlerID: haendlerID,
            deskriptor: HaendlerLogo.fuer(daten: daten),
            daten: daten
        )
    }

    private func datei(
        haendler: [Haendler] = [],
        logos: [HaendlerLogoFassung] = [],
        formatVersion: Int = SicherungsDatei.aktuelleFormatVersion
    ) throws -> SicherungsDatei {
        SicherungsDatei(
            formatVersion: formatVersion,
            erstelltAm: try testTag(),
            appVersion: "1.0",
            geraeteID: UUID(),
            kategorien: [],
            unterkategorien: [],
            haendler: haendler,
            zahlungsquellen: [],
            ausgaben: [],
            ausgabenGrabsteine: [],
            haendlerLogos: logos
        )
    }

    // MARK: - Version

    @Test("Die aktuelle Formatversion ist 2")
    func testAktuelleFormatVersion() {
        #expect(SicherungsDatei.aktuelleFormatVersion == 2)
    }

    // MARK: - T-29: Rundlauf

    @Test("T-29: Rundlauf mit Logos erhält jede Fassung bit-genau")
    func testRundlaufMitLogos() throws {
        let ersterHaendler = UUID()
        let zweiterHaendler = UUID()
        let original = try datei(logos: [
            logoFassung(haendlerID: ersterHaendler, fuellwert: 0x01),
            logoFassung(haendlerID: zweiterHaendler, fuellwert: 0x02, anzahl: 1_024),
        ])

        let kodiert = try JSONEncoder().encode(original)
        let gelesen = try JSONDecoder().decode(SicherungsDatei.self, from: kodiert)

        #expect(gelesen == original)
        #expect(gelesen.haendlerLogos.count == 2)
        let ersteBytes = try #require(gelesen.haendlerLogos.first?.daten())
        #expect(ersteBytes == Data(repeating: 0x01, count: 512))
    }

    @Test("T-29: Rundlauf mit leerer Logoliste bleibt gültig")
    func testRundlaufOhneLogos() throws {
        let original = try datei()
        let gelesen = try JSONDecoder().decode(SicherungsDatei.self, from: try JSONEncoder().encode(original))

        #expect(gelesen == original)
        #expect(gelesen.haendlerLogos.isEmpty)
        #expect(gelesen.formatVersion == 2)
    }

    // MARK: - T-22: Formatversion 1

    @Test("T-22: Eine Formatversion-1-Datei ohne das Feld `haendlerLogos` bleibt vollständig lesbar")
    func testFormatVersion1OhneLogofeld() throws {
        // Bewusst als JSON-Text, nicht über den heutigen Encoder: Nur so ist belegt, dass das
        // **fehlende** Feld toleriert wird und nicht bloß ein leeres Array.
        let json = """
            {
              "formatVersion": 1,
              "erstelltAm": { "jahr": 2026, "monat": 8, "tag": 1 },
              "appVersion": "1.0",
              "geraeteID": "\(UUID().uuidString)",
              "kategorien": [],
              "unterkategorien": [],
              "haendler": [],
              "zahlungsquellen": [],
              "ausgaben": [],
              "ausgabenGrabsteine": []
            }
            """

        let gelesen = try JSONDecoder().decode(SicherungsDatei.self, from: Data(json.utf8))

        #expect(gelesen.formatVersion == 1)
        #expect(gelesen.haendlerLogos.isEmpty)
    }

    @Test("T-22: Eine Formatversion-1-Datei mit Händlern liest diese ohne Standardkategorie, Symbol und Logo")
    func testFormatVersion1MitHaendlern() throws {
        let haendlerID = UUID()
        let json = """
            {
              "formatVersion": 1,
              "erstelltAm": { "jahr": 2026, "monat": 8, "tag": 1 },
              "appVersion": "1.0",
              "geraeteID": "\(UUID().uuidString)",
              "kategorien": [],
              "unterkategorien": [],
              "haendler": [
                {
                  "metadaten": {
                    "id": "\(haendlerID.uuidString)",
                    "erstelltAm": { "jahr": 2026, "monat": 8, "tag": 1 },
                    "geaendertAm": { "jahr": 2026, "monat": 8, "tag": 1 },
                    "aenderungskennung": { "revision": 1, "geraeteID": "\(UUID().uuidString)" }
                  },
                  "anzeigename": "Edeka",
                  "archiviert": false
                }
              ],
              "zahlungsquellen": [],
              "ausgaben": [],
              "ausgabenGrabsteine": []
            }
            """

        let gelesen = try JSONDecoder().decode(SicherungsDatei.self, from: Data(json.utf8))
        let haendler = try #require(gelesen.haendler.first)

        #expect(haendler.anzeigename == "Edeka")
        #expect(haendler.standardKategorieID == nil)
        #expect(haendler.symbol == nil)
        #expect(haendler.logo == nil)
        #expect(gelesen.haendlerLogos.isEmpty)
    }

    @Test("Eine Formatversion-2-Datei mit ausdrücklich leerer Logoliste ist gültig")
    func testFormatVersion2MitLeererListe() throws {
        let json = """
            {
              "formatVersion": 2,
              "erstelltAm": { "jahr": 2026, "monat": 8, "tag": 1 },
              "appVersion": "1.0",
              "geraeteID": "\(UUID().uuidString)",
              "kategorien": [],
              "unterkategorien": [],
              "haendler": [],
              "zahlungsquellen": [],
              "ausgaben": [],
              "ausgabenGrabsteine": [],
              "haendlerLogos": []
            }
            """

        let gelesen = try JSONDecoder().decode(SicherungsDatei.self, from: Data(json.utf8))
        #expect(gelesen.formatVersion == 2)
        #expect(gelesen.haendlerLogos.isEmpty)
    }

    // MARK: - Unbekannte Zukunftsversion

    @Test("Formatversion 3 wird weiterhin vor jeder anderen Verarbeitung abgelehnt")
    func testFormatVersion3Abgelehnt() throws {
        let kodiert = try JSONEncoder().encode(try datei(formatVersion: 3))
        #expect(throws: DecodingError.self) {
            _ = try JSONDecoder().decode(SicherungsDatei.self, from: kodiert)
        }
    }

    @Test("Auch `ImportOrchestrierung` lehnt Formatversion 3 eigenständig ab")
    func testOrchestrierungLehntZukunftsversionAb() throws {
        let leererBestand = LokalerBestand(
            kategorien: [], unterkategorien: [], haendler: [], zahlungsquellen: [], ausgaben: [], grabsteine: [])
        #expect(throws: ImportFehler.formatVersionUnbekannt(gefunden: 3, unterstuetzt: 2)) {
            _ = try ImportOrchestrierung(bestand: leererBestand, datei: try datei(formatVersion: 3))
        }
    }

    // MARK: - HaendlerLogoFassung

    @Test("Die Fassung übernimmt Format, Kantenlänge und Prüfsumme aus dem Deskriptor")
    func testFassungAusDeskriptor() {
        let daten = Data(repeating: 0x5A, count: 777)
        let deskriptor = HaendlerLogo.fuer(daten: daten)
        let haendlerID = UUID()
        let fassung = HaendlerLogoFassung(haendlerID: haendlerID, deskriptor: deskriptor, daten: daten)

        #expect(fassung.haendlerID == haendlerID)
        #expect(fassung.format == "jpeg")
        #expect(fassung.kantenlaenge == 512)
        #expect(fassung.pruefsumme == deskriptor.pruefsumme)
        #expect(fassung.daten() == daten)
        #expect(fassung.deskriptor(byteGroesse: daten.count) == deskriptor)
    }

    @Test("Ungültiges Base64 liefert `nil` statt eines Absturzes")
    func testUngueltigesBase64() {
        let fassung = HaendlerLogoFassung(
            haendlerID: UUID(), format: "jpeg", kantenlaenge: 512, pruefsumme: "abc", datenBase64: "!!kein base64!!")
        #expect(fassung.daten() == nil)
    }
}
