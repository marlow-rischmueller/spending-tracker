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
}
