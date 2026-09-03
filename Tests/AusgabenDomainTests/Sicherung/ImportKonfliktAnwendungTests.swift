import AusgabenDomain
import Foundation
import Testing

/// Gezielte Tests für `ImportKonfliktAnwendung.beideBehalten(...)` je Typ (Opus-Review-Befund B-4,
/// gezielte Nachprüfung des P6-Reviews: „beideBehalten erzeugt eine neue UUID mit sichtbarer
/// Markierung je Typ" war zuvor nur für `Kategorie` getestet).
@Suite("ImportKonfliktAnwendung – beideBehalten je Typ")
struct ImportKonfliktAnwendungTests {
    private func heute() throws -> Kalendertag { try testTag() }

    @Test("Kategorie: neue UUID, Namenssuffix, Systemkategorie-Flag wird nie übernommen")
    func testBeideBehaltenKategorie() throws {
        let tag = try heute()
        let eingehend = try testKategorie(name: "Sonstiges", tag: tag)
        let systemEingehend = try Kategorie(
            metadaten: eingehend.metadaten, name: "Sonstiges", sortierung: 0, istSystemkategorie: true
        )
        let duplikat = try ImportKonfliktAnwendung.beideBehalten(kategorie: systemEingehend, heute: tag)

        #expect(duplikat.metadaten.id != systemEingehend.metadaten.id)
        #expect(duplikat.name == "Sonstiges (Import-Duplikat)")
        #expect(!duplikat.istSystemkategorie, "Eine Kopie der Systemkategorie darf selbst keine Systemkategorie sein.")
    }

    @Test("Unterkategorie: neue UUID, Namenssuffix, elternKategorieID bleibt erhalten")
    func testBeideBehaltenUnterkategorie() throws {
        let tag = try heute()
        let elternID = UUID()
        let eingehend = try testUnterkategorie(elternKategorieID: elternID, name: "Kino", tag: tag)
        let duplikat = try ImportKonfliktAnwendung.beideBehalten(unterkategorie: eingehend, heute: tag)

        #expect(duplikat.metadaten.id != eingehend.metadaten.id)
        #expect(duplikat.name == "Kino (Import-Duplikat)")
        #expect(duplikat.elternKategorieID == elternID)
    }

    @Test("Haendler: neue UUID, Namenssuffix am Anzeigenamen")
    func testBeideBehaltenHaendler() throws {
        let tag = try heute()
        let eingehend = try testHaendler(anzeigename: "Edeka", tag: tag)
        let duplikat = try ImportKonfliktAnwendung.beideBehalten(haendler: eingehend, heute: tag)

        #expect(duplikat.metadaten.id != eingehend.metadaten.id)
        #expect(duplikat.anzeigename == "Edeka (Import-Duplikat)")
    }

    @Test("Zahlungsquelle: neue UUID, Namenssuffix")
    func testBeideBehaltenZahlungsquelle() throws {
        let tag = try heute()
        let eingehend = try testZahlungsquelle(name: "Girokonto", tag: tag)
        let duplikat = try ImportKonfliktAnwendung.beideBehalten(zahlungsquelle: eingehend, heute: tag)

        #expect(duplikat.metadaten.id != eingehend.metadaten.id)
        #expect(duplikat.name == "Girokonto (Import-Duplikat)")
    }

    @Test("Ausgabe mit gesetzter Notiz: Markierung wird angehängt, übrige Felder bleiben erhalten")
    func testBeideBehaltenAusgabeMitNotiz() throws {
        let tag = try heute()
        let kategorieID = UUID()
        let unterkategorieID = UUID()
        let haendlerID = UUID()
        let zahlungsquelleID = UUID()
        let eingehend = try testAusgabe(
            betragCent: 1234, datum: tag, kategorieID: kategorieID, unterkategorieID: unterkategorieID,
            haendlerID: haendlerID, zahlungsquelleID: zahlungsquelleID, notiz: "Geburtstag"
        )
        let duplikat = try ImportKonfliktAnwendung.beideBehalten(ausgabe: eingehend, heute: tag)

        #expect(duplikat.metadaten.id != eingehend.metadaten.id)
        #expect(duplikat.notiz == "Geburtstag [Import-Duplikat]")
        #expect(duplikat.betrag == eingehend.betrag)
        #expect(duplikat.datum == eingehend.datum)
        #expect(duplikat.kategorieID == kategorieID)
        #expect(duplikat.unterkategorieID == unterkategorieID)
        #expect(duplikat.haendlerID == haendlerID)
        #expect(duplikat.zahlungsquelleID == zahlungsquelleID)
    }

    @Test("Ausgabe ohne Notiz (nil): Die Markierung selbst wird zur Notiz")
    func testBeideBehaltenAusgabeOhneNotiz() throws {
        let tag = try heute()
        let eingehend = try testAusgabe(datum: tag, kategorieID: UUID(), notiz: nil)
        let duplikat = try ImportKonfliktAnwendung.beideBehalten(ausgabe: eingehend, heute: tag)
        #expect(duplikat.notiz == "[Import-Duplikat]")
    }

    @Test("Ausgabe mit nur aus Leerraum bestehender Notiz: Die Markierung selbst wird zur Notiz")
    func testBeideBehaltenAusgabeMitLeerraumNotiz() throws {
        let tag = try heute()
        let eingehend = try testAusgabe(datum: tag, kategorieID: UUID(), notiz: "   ")
        let duplikat = try ImportKonfliktAnwendung.beideBehalten(ausgabe: eingehend, heute: tag)
        #expect(duplikat.notiz == "[Import-Duplikat]")
    }

    @Test("Ausgabe im Papierkorb: geloeschtAm bleibt im Duplikat erhalten")
    func testBeideBehaltenAusgabeImPapierkorbBleibtImPapierkorb() throws {
        let tag = try heute()
        let eingehend = try testAusgabe(datum: tag, kategorieID: UUID(), geloeschtAm: tag)
        let duplikat = try ImportKonfliktAnwendung.beideBehalten(ausgabe: eingehend, heute: tag)
        #expect(duplikat.geloeschtAm == tag)
    }

    // MARK: - P9.1: Duplikatsemantik der neuen Felder (Opus-Befund B-3)

    /// B-1/B-3: Das Duplikat behält seine eigene, neue Identität, übernimmt aber **alle** Fachfelder der
    /// eingehenden Fassung – insbesondere die Standardkategorie.
    @Test("Haendler-Duplikat: neue ID, Standardkategorie bleibt erhalten")
    func testBeideBehaltenHaendlerBehaeltStandardkategorie() throws {
        let tag = try heute()
        let kategorieID = UUID()
        let eingehend = try testHaendler(anzeigename: "Edeka", tag: tag, standardKategorieID: kategorieID)
        let duplikat = try ImportKonfliktAnwendung.beideBehalten(haendler: eingehend, heute: tag)

        #expect(duplikat.metadaten.id != eingehend.metadaten.id)
        #expect(duplikat.standardKategorieID == kategorieID)
        #expect(duplikat.anzeigename == "Edeka (Import-Duplikat)")
    }

    @Test("Haendler-Duplikat: eine Symbol-Fassung bleibt eine Symbol-Fassung")
    func testBeideBehaltenHaendlerBehaeltSymbol() throws {
        let tag = try heute()
        let eingehend = try testHaendler(anzeigename: "Edeka", tag: tag, symbol: "storefront")
        let duplikat = try ImportKonfliktAnwendung.beideBehalten(haendler: eingehend, heute: tag)

        #expect(duplikat.symbol == "storefront")
        #expect(duplikat.logo == nil, "I-4: Aus einer Symbol-Fassung darf nie ein Logo entstehen.")
    }

    /// **B-1, der eigentliche Befund.** E-7: Ein Logo-Deskriptor wird nie stillschweigend auf `nil`
    /// gesetzt – er ist der Anker, an dem ein erneuter Import die Datei wiederherstellt (E-9, I-10).
    /// Dass die Datei unter der neuen ID noch nicht existiert, ist ein wohldefinierter Zustand, kein
    /// Grund zum Verwerfen. Die Dateikopie selbst gehört in Schritt 7/8.
    @Test("Haendler-Duplikat: der vollständige Logo-Deskriptor reist unverändert mit")
    func testBeideBehaltenHaendlerBehaeltLogoDeskriptor() throws {
        let tag = try heute()
        let logo = testLogoDeskriptor()
        let eingehend = try testHaendler(anzeigename: "Edeka", tag: tag, logo: logo)
        let duplikat = try ImportKonfliktAnwendung.beideBehalten(haendler: eingehend, heute: tag)

        #expect(duplikat.logo == logo)
        #expect(duplikat.logo?.pruefsumme == "a1b2c3d4")
        #expect(duplikat.symbol == nil)
        #expect(duplikat.metadaten.id != eingehend.metadaten.id)
    }

    @Test("Haendler-Duplikat: Standardkategorie, Logo und Archivierungsstatus gemeinsam")
    func testBeideBehaltenHaendlerBehaeltAlleFelder() throws {
        let tag = try heute()
        let kategorieID = UUID()
        let logo = testLogoDeskriptor(pruefsumme: "ff00ff00")
        let eingehend = try Haendler(
            metadaten: try testFassungMetadaten(revision: 3, geraeteID: UUID(), tag: tag),
            anzeigename: "Kiosk",
            standardKategorieID: kategorieID,
            logo: logo,
            archiviert: true
        )
        let duplikat = try ImportKonfliktAnwendung.beideBehalten(haendler: eingehend, heute: tag)

        #expect(duplikat.standardKategorieID == kategorieID)
        #expect(duplikat.logo == logo)
        #expect(duplikat.archiviert)
    }

    /// E-10 Regel 2: „Das Anlegen einer Zahlungsquelle setzt niemals selbst eine Standardmarkierung."
    /// Das Duplikat ist per Konstruktion eine neu entstehende lokale Quelle.
    @Test("Zahlungsquellen-Duplikat: nicht Standard, übrige Felder bleiben erhalten")
    func testBeideBehaltenZahlungsquelleIstNichtStandard() throws {
        let tag = try heute()
        let eingehend = try Zahlungsquelle(
            metadaten: try testFassungMetadaten(revision: 2, geraeteID: UUID(), tag: tag),
            name: "Girokonto",
            symbol: "creditcard",
            sortierung: 7,
            istStandard: true,
            archiviert: true
        )
        let duplikat = try ImportKonfliktAnwendung.beideBehalten(zahlungsquelle: eingehend, heute: tag)

        #expect(!duplikat.istStandard)
        #expect(duplikat.name == "Girokonto (Import-Duplikat)")
        #expect(duplikat.symbol == "creditcard")
        #expect(duplikat.sortierung == 7)
        #expect(duplikat.archiviert)
        #expect(duplikat.metadaten.id != eingehend.metadaten.id)
    }

    @Test("Zahlungsquellen-Duplikat einer unmarkierten Quelle bleibt ebenfalls unmarkiert")
    func testBeideBehaltenZahlungsquelleOhneMarkierungBleibtOhne() throws {
        let tag = try heute()
        let eingehend = try testZahlungsquelle(name: "Bargeld", tag: tag)
        #expect(!(try ImportKonfliktAnwendung.beideBehalten(zahlungsquelle: eingehend, heute: tag)).istStandard)
    }
}
