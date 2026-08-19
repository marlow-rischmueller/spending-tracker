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
}
