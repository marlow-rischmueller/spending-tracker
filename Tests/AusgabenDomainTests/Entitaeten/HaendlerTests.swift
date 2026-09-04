import AusgabenDomain
import Foundation
import Testing

/// Tests für `Haendler`: Namensvalidierung, Archivierung und die Normalisierung des Suchwerts (K12) –
/// Kleinschreibung, Diakritika- und Leerraumnormalisierung, ausdrücklich ohne dass daraus je zwei
/// Händler automatisch zusammengeführt werden (das prüft dieser Typ selbst nicht, er liefert nur den
/// Vergleichswert für eine spätere, von der Person bestätigte Vorschlagsauswahl).
@Suite("Haendler")
struct HaendlerTests {

    @Test("Ein Händler mit gültigem Anzeigenamen wird erzeugt")
    func testGueltigerHaendler() throws {
        let haendler = try Haendler(metadaten: testMetadaten(), anzeigename: "Edeka")
        #expect(haendler.anzeigename == "Edeka")
        #expect(haendler.archiviert == false)
    }

    @Test("Ein leerer Anzeigename ist ungültig", arguments: ["", "  "])
    func testLeererNameUngueltig(name: String) throws {
        #expect(throws: HaendlerFehler.self) {
            _ = try Haendler(metadaten: try testMetadaten(), anzeigename: name)
        }
    }

    @Test("archivieren() und entarchivieren() setzen den Archivierungsstatus")
    func testArchivierenUndEntarchivieren() throws {
        let haendler = try Haendler(metadaten: testMetadaten(), anzeigename: "Rewe")
        let archiviert = haendler.archivieren()
        #expect(archiviert.archiviert == true)
        let entarchiviert = archiviert.entarchivieren()
        #expect(entarchiviert.archiviert == false)
    }

    // MARK: - Normalisierung (K12)

    @Test(
        "Groß-/Kleinschreibung liefert denselben normalisierten Suchwert",
        arguments: [("EDEKA", "edeka"), ("Edeka", "edeka"), ("edeka", "edeka")]
    )
    func testGrossKleinschreibung(eingabe: String, erwartet: String) throws {
        let haendler = try Haendler(metadaten: testMetadaten(), anzeigename: eingabe)
        #expect(haendler.normalisierterSuchwert() == erwartet)
    }

    @Test("Diakritika werden für den Suchwert entfernt")
    func testDiakritikaEntfernt() throws {
        let haendler = try Haendler(metadaten: testMetadaten(), anzeigename: "Café Müller")
        #expect(haendler.normalisierterSuchwert() == "cafe muller")
    }

    @Test("Mehrfacher und führender/folgender Leerraum wird normalisiert")
    func testLeerraumNormalisiert() throws {
        let haendler = try Haendler(metadaten: testMetadaten(), anzeigename: "  Rewe   Markt  ")
        #expect(haendler.normalisierterSuchwert() == "rewe markt")
    }

    @Test("Der Suchwert dient nur der Vorschlagssuche und ändert den Anzeigenamen nicht")
    func testSuchwertAendertAnzeigenameNicht() throws {
        let haendler = try Haendler(metadaten: testMetadaten(), anzeigename: "EDEKA")
        _ = haendler.normalisierterSuchwert()
        #expect(haendler.anzeigename == "EDEKA")
    }

    @Test("mitMetadaten ersetzt ausschließlich die Metadaten")
    func testMitMetadatenErsetztNurMetadaten() throws {
        let original = try Haendler(metadaten: try testMetadaten(revision: 1), anzeigename: "EDEKA")
        let neueMetadaten = try testMetadaten(revision: 5)
        let ersetzt = original.mitMetadaten(neueMetadaten)
        #expect(ersetzt.metadaten == neueMetadaten)
        #expect(ersetzt.anzeigename == original.anzeigename)
    }

    @Test("Codable-Roundtrip liefert einen identischen Händler")
    func testCodableRoundtrip() throws {
        let original = try Haendler(
            metadaten: try testMetadaten(revision: 6),
            anzeigename: "Café Müller",
            archiviert: true
        )
        let daten = try JSONEncoder().encode(original)
        let dekodiert = try JSONDecoder().decode(Haendler.self, from: daten)
        #expect(dekodiert == original)
    }

    // MARK: - P9.1: Standardkategorie, Symbol und Logo

    /// T-11 (I-4): Symbol und eigenes Logo schließen einander aus – sonst wäre die Darstellungsreihenfolge
    /// der Fallbackkette (E-7) von der Aufrufstelle abhängig.
    @Test("T-11: Ein Händler mit Symbol UND Logo wird abgelehnt")
    func testSymbolUndLogoGleichzeitigAbgelehnt() throws {
        #expect(throws: HaendlerFehler.symbolUndLogoGleichzeitig) {
            _ = try Haendler(
                metadaten: try testMetadaten(),
                anzeigename: "Edeka",
                symbol: "storefront",
                logo: testLogo()
            )
        }
    }

    @Test("T-11: Symbol allein und Logo allein sind jeweils gültig")
    func testSymbolOderLogoEinzelnGueltig() throws {
        let mitSymbol = try Haendler(metadaten: testMetadaten(), anzeigename: "Edeka", symbol: "storefront")
        #expect(mitSymbol.symbol == "storefront")
        #expect(mitSymbol.logo == nil)

        let mitLogo = try Haendler(metadaten: testMetadaten(), anzeigename: "Edeka", logo: testLogo())
        #expect(mitLogo.symbol == nil)
        #expect(mitLogo.logo == testLogo())
    }

    @Test("T-11: Ein Händler ganz ohne Symbol und Logo bleibt gültig")
    func testWederSymbolNochLogoGueltig() throws {
        let haendler = try Haendler(metadaten: testMetadaten(), anzeigename: "Edeka")
        #expect(haendler.symbol == nil)
        #expect(haendler.logo == nil)
        #expect(haendler.standardKategorieID == nil)
    }

    @Test("archivieren()/entarchivieren() lassen Standardkategorie, Symbol und Logo unverändert")
    func testArchivierenBehaeltNeueFelder() throws {
        let kategorieID = UUID()
        let haendler = try Haendler(
            metadaten: testMetadaten(),
            anzeigename: "Edeka",
            standardKategorieID: kategorieID,
            logo: testLogo()
        )
        let archiviert = haendler.archivieren()
        #expect(archiviert.standardKategorieID == kategorieID)
        #expect(archiviert.logo == testLogo())
        #expect(archiviert.symbol == nil)
        #expect(archiviert.entarchivieren().standardKategorieID == kategorieID)
    }

    @Test("mitMetadaten behält Standardkategorie, Symbol und Logo")
    func testMitMetadatenBehaeltNeueFelder() throws {
        let kategorieID = UUID()
        let original = try Haendler(
            metadaten: try testMetadaten(revision: 1),
            anzeigename: "Edeka",
            standardKategorieID: kategorieID,
            symbol: "cart"
        )
        let ersetzt = original.mitMetadaten(try testMetadaten(revision: 5))
        #expect(ersetzt.standardKategorieID == kategorieID)
        #expect(ersetzt.symbol == "cart")
    }

    @Test("Codable-Roundtrip erhält Standardkategorie und Logo-Deskriptor")
    func testCodableRoundtripMitNeuenFeldern() throws {
        let original = try Haendler(
            metadaten: try testMetadaten(revision: 7),
            anzeigename: "Café Müller",
            standardKategorieID: UUID(),
            logo: testLogo(),
            archiviert: true
        )
        let daten = try JSONEncoder().encode(original)
        #expect(try JSONDecoder().decode(Haendler.self, from: daten) == original)
    }

    /// Rückwärtskompatibilität (E-4, T-22): Eine Sicherungsdatei der Formatversion 1 kennt
    /// `standardKategorieID`, `symbol` und `logo` nicht. Sie muss weiterhin vollständig lesbar sein und
    /// die drei Felder als `nil` liefern – nicht als Dekodierfehler.
    @Test("Ein Händler-JSON ohne die neuen Felder bleibt lesbar (Formatversion 1)")
    func testDecodeOhneNeueFelder() throws {
        let metadaten = try testMetadaten(revision: 3)
        let alt = """
            {
              "metadaten": \(String(data: try JSONEncoder().encode(metadaten), encoding: .utf8)!),
              "anzeigename": "Edeka",
              "archiviert": false
            }
            """
        let dekodiert = try JSONDecoder().decode(Haendler.self, from: Data(alt.utf8))
        #expect(dekodiert.anzeigename == "Edeka")
        #expect(dekodiert.standardKategorieID == nil)
        #expect(dekodiert.symbol == nil)
        #expect(dekodiert.logo == nil)
    }

    private func testLogo() -> HaendlerLogo {
        HaendlerLogo(format: "jpeg", kantenlaenge: 512, byteGroesse: 42_137, pruefsumme: "a1b2c3")
    }

    // MARK: - istSchnellzugriffsKandidat (I-2, P9.1 Schritt 6)

    private func testKategorie(archiviert: Bool = false) throws -> Kategorie {
        try Kategorie(metadaten: try testMetadaten(), name: "Lebensmittel", sortierung: 0, archiviert: archiviert)
    }

    @Test("Ein aktiver Händler mit gültiger, nicht archivierter Standardkategorie ist Kandidat")
    func testKandidatBeiGueltigerStandardkategorie() throws {
        let kategorie = try testKategorie()
        let haendler = try Haendler(
            metadaten: testMetadaten(), anzeigename: "Edeka", standardKategorieID: kategorie.metadaten.id
        )
        #expect(haendler.istSchnellzugriffsKandidat(standardKategorie: kategorie))
    }

    @Test("Ein Händler ohne Standardkategorie ist kein Kandidat")
    func testKeinKandidatOhneStandardkategorie() throws {
        let haendler = try Haendler(metadaten: testMetadaten(), anzeigename: "Edeka")
        #expect(!haendler.istSchnellzugriffsKandidat(standardKategorie: nil))
    }

    @Test("Ein Händler mit einer nicht mehr auflösbaren Standardkategorie ist kein Kandidat")
    func testKeinKandidatBeiFehlenderKategorie() throws {
        let haendler = try Haendler(
            metadaten: testMetadaten(), anzeigename: "Edeka", standardKategorieID: UUID()
        )
        // `standardKategorie: nil` bildet ab, dass der Aufrufer die ID nicht mehr auflösen konnte
        // (z. B. gelöschte Kategorie) – die ID selbst bleibt am Händler gesetzt.
        #expect(!haendler.istSchnellzugriffsKandidat(standardKategorie: nil))
    }

    @Test("Ein Händler mit archivierter Standardkategorie ist kein Kandidat")
    func testKeinKandidatBeiArchivierterKategorie() throws {
        let kategorie = try testKategorie(archiviert: true)
        let haendler = try Haendler(
            metadaten: testMetadaten(), anzeigename: "Edeka", standardKategorieID: kategorie.metadaten.id
        )
        #expect(!haendler.istSchnellzugriffsKandidat(standardKategorie: kategorie))
    }

    @Test("Ein archivierter Händler ist kein Kandidat, auch mit gültiger Standardkategorie")
    func testKeinKandidatBeiArchiviertemHaendler() throws {
        let kategorie = try testKategorie()
        let haendler = try Haendler(
            metadaten: testMetadaten(), anzeigename: "Edeka", standardKategorieID: kategorie.metadaten.id
        ).archivieren()
        #expect(!haendler.istSchnellzugriffsKandidat(standardKategorie: kategorie))
    }
}
