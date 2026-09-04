import AusgabenDomain
import Foundation
import Testing

/// P9.1 Schritt 7: die zentrale Fallbackkette der Händlerdarstellung (E-7, I-7).
///
/// Die Reihenfolge Logo → Symbol → `storefront` ist hier vollständig ausgeprägt, damit sie nicht nur
/// über die Oberfläche belegt ist. Ausdrücklich mitgeprüft: Ein Deskriptor ohne verwendbare Datei
/// führt zum Rückfall, **ohne** dass daraus eine Datenänderung folgt – dieser Test hält den Wert
/// `haendler.logo` vor und nach der Ermittlung fest.
@Suite("HaendlerAnzeige – Fallbackkette")
struct HaendlerAnzeigeTests {
    private func logo() -> HaendlerLogo {
        HaendlerLogo.fuer(daten: Data(repeating: 0x11, count: 128))
    }

    private func haendlerMitLogo() throws -> Haendler {
        try Haendler(metadaten: testMetadaten(), anzeigename: "Edeka", logo: logo())
    }

    private func haendlerMitSymbol() throws -> Haendler {
        try Haendler(metadaten: testMetadaten(), anzeigename: "Rewe", symbol: "cart")
    }

    private func haendlerOhneBeides() throws -> Haendler {
        try Haendler(metadaten: testMetadaten(), anzeigename: "Kiosk")
    }

    @Test("Stufe 1: Ein gültiges Logo wird angezeigt")
    func testGueltigesLogo() throws {
        let haendler = try haendlerMitLogo()
        #expect(HaendlerAnzeige.ermitteln(haendler: haendler, logoBefund: .gueltig) == .logo)
    }

    @Test(
        "Stufe 2: Ein nicht verwendbares Logo fällt auf das Symbol zurück",
        arguments: [LogoBefund.fehlt, .pruefsummeAbweichend, .nichtLesbar]
    )
    func testRueckfallAufSymbol(befund: LogoBefund) throws {
        // Symbol und Logo schließen sich aus (I-4) – ein Händler mit unlesbarem Logo hat deshalb nie
        // gleichzeitig ein Symbol. Der Fall entsteht dennoch, sobald das Logo entfernt und ein Symbol
        // gewählt wurde, während die Datei noch herumliegt; die Regel muss ihn tragen.
        let haendler = try Haendler(metadaten: testMetadaten(), anzeigename: "Rewe", symbol: "cart")
        #expect(HaendlerAnzeige.ermitteln(haendler: haendler, logoBefund: befund) == .symbol("cart"))
    }

    @Test(
        "Stufe 3: Ohne verwendbares Logo und ohne Symbol gilt das feste Ersatzsymbol",
        arguments: [LogoBefund.fehlt, .pruefsummeAbweichend, .nichtLesbar]
    )
    func testRueckfallAufErsatzsymbol(befund: LogoBefund) throws {
        let haendler = try haendlerMitLogo()
        let anzeige = HaendlerAnzeige.ermitteln(haendler: haendler, logoBefund: befund)
        #expect(anzeige == .ersatzsymbol)
        #expect(anzeige.symbolname == "storefront")
    }

    @Test("Ohne Logo und ohne Symbol gilt ebenfalls das Ersatzsymbol")
    func testWederLogoNochSymbol() throws {
        let haendler = try haendlerOhneBeides()
        #expect(HaendlerAnzeige.ermitteln(haendler: haendler, logoBefund: nil) == .ersatzsymbol)
    }

    @Test("Ein Symbol ohne Logo wird unabhängig vom Befund angezeigt")
    func testSymbolOhneLogo() throws {
        let haendler = try haendlerMitSymbol()
        #expect(HaendlerAnzeige.ermitteln(haendler: haendler, logoBefund: nil) == .symbol("cart"))
        #expect(HaendlerAnzeige.ermitteln(haendler: haendler, logoBefund: .fehlt) == .symbol("cart"))
    }

    @Test("Ein noch nicht vorliegender Befund zeigt nie ein Logo, ändert aber nichts am Datensatz")
    func testBefundNochNichtErmittelt() throws {
        let haendler = try haendlerMitLogo()
        let deskriptorVorher = haendler.logo

        #expect(HaendlerAnzeige.ermitteln(haendler: haendler, logoBefund: nil) == .ersatzsymbol)

        // I-7: Die Ermittlung ist rein – sie kann den Deskriptor gar nicht anfassen. Der Vergleich
        // hält das ausdrücklich fest, weil genau dieses stille Nullsetzen der Datenverlust wäre,
        // den E-9 ausschließt.
        #expect(haendler.logo == deskriptorVorher)
        #expect(haendler.logo != nil)
    }

    // MARK: - Sichtbarer Zustand „Logo nicht lesbar“

    @Test(
        "„Logo nicht lesbar“ gilt genau bei Deskriptor plus unbrauchbarem Befund",
        arguments: [LogoBefund.fehlt, .pruefsummeAbweichend, .nichtLesbar]
    )
    func testLogoNichtLesbar(befund: LogoBefund) throws {
        let haendler = try haendlerMitLogo()
        #expect(HaendlerAnzeige.logoNichtLesbar(haendler: haendler, logoBefund: befund))
    }

    @Test("„Logo nicht lesbar“ gilt weder bei gültigem Logo noch ohne Deskriptor noch ohne Befund")
    func testLogoNichtLesbarNegativfaelle() throws {
        let mitLogo = try haendlerMitLogo()
        let ohneLogo = try haendlerMitSymbol()

        #expect(!HaendlerAnzeige.logoNichtLesbar(haendler: mitLogo, logoBefund: .gueltig))
        #expect(!HaendlerAnzeige.logoNichtLesbar(haendler: mitLogo, logoBefund: nil))
        #expect(!HaendlerAnzeige.logoNichtLesbar(haendler: ohneLogo, logoBefund: .fehlt))
    }
}

/// Deskriptor- und Prüfsummenbildung (E-3).
@Suite("HaendlerLogo – Deskriptor und Prüfsumme")
struct HaendlerLogoDeskriptorTests {

    @Test("Die Prüfsumme ist der bekannte SHA-256-Wert der leeren Byte-Folge")
    func testBekannterSHA256Wert() {
        #expect(
            HaendlerLogo.pruefsumme(fuer: Data())
                == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
        )
    }

    @Test("Gleiche Bytes ergeben dieselbe, andere Bytes eine andere Prüfsumme")
    func testPruefsummeUnterscheidet() {
        let a = Data(repeating: 0x01, count: 512)
        let b = Data(repeating: 0x02, count: 512)
        #expect(HaendlerLogo.pruefsumme(fuer: a) == HaendlerLogo.pruefsumme(fuer: a))
        #expect(HaendlerLogo.pruefsumme(fuer: a) != HaendlerLogo.pruefsumme(fuer: b))
    }

    @Test("Der abgeleitete Deskriptor trägt Format, Kantenlänge, Größe und Prüfsumme der Bytes")
    func testDeskriptorAusDaten() {
        let daten = Data(repeating: 0x7F, count: 3_141)
        let deskriptor = HaendlerLogo.fuer(daten: daten)

        #expect(deskriptor.format == "jpeg")
        #expect(deskriptor.kantenlaenge == 512)
        #expect(deskriptor.byteGroesse == 3_141)
        #expect(deskriptor.pruefsumme == HaendlerLogo.pruefsumme(fuer: daten))
        #expect(deskriptor.passtZu(daten: daten))
    }

    @Test("Ein Deskriptor passt nicht zu abweichenden Bytes – auch nicht bei gleicher Länge")
    func testDeskriptorErkenntAbweichung() {
        let daten = Data(repeating: 0x01, count: 1_024)
        let deskriptor = HaendlerLogo.fuer(daten: daten)

        #expect(!deskriptor.passtZu(daten: Data(repeating: 0x02, count: 1_024)))
        #expect(!deskriptor.passtZu(daten: Data(repeating: 0x01, count: 1_023)))
    }
}
