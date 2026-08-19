import AusgabenDomain
import Foundation
import Testing

/// Die drei Pflichtfälle aus ADR-009 §4.8, jeweils in beiden Vergleichsrichtungen, sowie der
/// Standardfall zweier konkurrierender `Ausgabe`-Änderungen über `AusgabeFassung`.
@Suite("AusgabeFassung – Grabstein-Vergleich (ADR-009 §4.8)")
struct AusgabeFassungGrabsteinTests {
    private let geraetA = UUID()
    private let geraetB = UUID()

    private func kategorieID() -> UUID { UUID() }

    // MARK: - a) Grabstein gegen ältere Änderung -> Grabstein gewinnt

    @Test("Grabstein mit höherer Revision überstimmt eine ältere Ausgabe-Änderung (eingehender Grabstein)")
    func testGrabsteinGewinntGegenAeltereAenderungEingehend() throws {
        let tag = try testTag()
        let id = UUID()
        let kategorie = kategorieID()
        let lokaleAusgabe = try testAusgabe(id: id, datum: tag, revision: 3, geraeteID: geraetA, kategorieID: kategorie)
        let eingehenderGrabstein = testGrabstein(id: id, revision: 6, geraeteID: geraetB)

        let lokal: [AusgabeFassung] = [.ausgabe(lokaleAusgabe)]
        let eingehend: [AusgabeFassung] = [.grabstein(eingehenderGrabstein)]
        let ergebnis = Zusammenfuehrung.zusammenfuehren(lokal: lokal, eingehend: eingehend)
        #expect(ergebnis.aktualisiert == [AusgabeFassung.grabstein(eingehenderGrabstein)])
        #expect(ergebnis.unveraendert.isEmpty)
        #expect(ergebnis.konflikte.isEmpty)
    }

    @Test("Grabstein mit höherer Revision überstimmt eine ältere Ausgabe-Änderung (lokaler Grabstein)")
    func testGrabsteinGewinntGegenAeltereAenderungLokal() throws {
        let tag = try testTag()
        let id = UUID()
        let kategorie = kategorieID()
        let lokalerGrabstein = testGrabstein(id: id, revision: 6, geraeteID: geraetA)
        let eingehendeAusgabe = try testAusgabe(
            id: id, datum: tag, revision: 3, geraeteID: geraetB, kategorieID: kategorie)

        let lokal: [AusgabeFassung] = [.grabstein(lokalerGrabstein)]
        let eingehend: [AusgabeFassung] = [.ausgabe(eingehendeAusgabe)]
        let ergebnis = Zusammenfuehrung.zusammenfuehren(lokal: lokal, eingehend: eingehend)
        #expect(ergebnis.unveraendert == [AusgabeFassung.grabstein(lokalerGrabstein)])
        #expect(ergebnis.aktualisiert.isEmpty)
        #expect(ergebnis.konflikte.isEmpty)
    }

    // MARK: - b) Grabstein gegen neuere Wiederherstellung -> Wiederherstellung gewinnt

    @Test("Eine neuere Wiederherstellung überstimmt einen älteren lokalen Grabstein (eingehende Ausgabe)")
    func testNeuereWiederherstellungGewinntGegenAelterenGrabsteinLokal() throws {
        let tag = try testTag()
        let id = UUID()
        let kategorie = kategorieID()
        let lokalerGrabstein = testGrabstein(id: id, revision: 3, geraeteID: geraetA)
        let eingehendeWiederherstellung = try testAusgabe(
            id: id, datum: tag, revision: 6, geraeteID: geraetB, kategorieID: kategorie
        )

        let lokal: [AusgabeFassung] = [.grabstein(lokalerGrabstein)]
        let eingehend: [AusgabeFassung] = [.ausgabe(eingehendeWiederherstellung)]
        let ergebnis = Zusammenfuehrung.zusammenfuehren(lokal: lokal, eingehend: eingehend)
        #expect(ergebnis.aktualisiert == [AusgabeFassung.ausgabe(eingehendeWiederherstellung)])
        #expect(ergebnis.unveraendert.isEmpty)
        #expect(ergebnis.konflikte.isEmpty)
    }

    @Test(
        "Ein eingehender, älterer Grabstein löscht eine bereits wiederhergestellte/aktuellere lokale Ausgabe nicht erneut"
    )
    func testAelterEingehenderGrabsteinLoeschtAktuelleLokaleAusgabeNicht() throws {
        let tag = try testTag()
        let id = UUID()
        let kategorie = kategorieID()
        let lokaleWiederherstellung = try testAusgabe(
            id: id, datum: tag, revision: 6, geraeteID: geraetA, kategorieID: kategorie
        )
        let eingehenderAlterGrabstein = testGrabstein(id: id, revision: 3, geraeteID: geraetB)

        let lokal: [AusgabeFassung] = [.ausgabe(lokaleWiederherstellung)]
        let eingehend: [AusgabeFassung] = [.grabstein(eingehenderAlterGrabstein)]
        let ergebnis = Zusammenfuehrung.zusammenfuehren(lokal: lokal, eingehend: eingehend)
        #expect(ergebnis.unveraendert == [AusgabeFassung.ausgabe(lokaleWiederherstellung)])
        #expect(ergebnis.aktualisiert.isEmpty)
        #expect(ergebnis.konflikte.isEmpty)
    }

    // MARK: - c) Grabstein gegen gleichrangige Wiederherstellung -> Konflikt

    @Test("Grabstein und Wiederherstellung mit gleicher Revision aus unterschiedlichen Geräten sind ein Konflikt")
    func testGleichrangigerGrabsteinGegenWiederherstellungIstKonflikt() throws {
        let tag = try testTag()
        let id = UUID()
        let kategorie = kategorieID()
        let grabstein = testGrabstein(id: id, revision: 4, geraeteID: geraetA)
        let wiederherstellung = try testAusgabe(
            id: id, datum: tag, revision: 4, geraeteID: geraetB, kategorieID: kategorie)

        let grabsteinLokal: [AusgabeFassung] = [.grabstein(grabstein)]
        let wiederherstellungEingehend: [AusgabeFassung] = [.ausgabe(wiederherstellung)]
        let ergebnisGrabsteinLokal = Zusammenfuehrung.zusammenfuehren(
            lokal: grabsteinLokal,
            eingehend: wiederherstellungEingehend
        )
        #expect(
            ergebnisGrabsteinLokal.konflikte
                == [
                    Konflikt(
                        lokal: AusgabeFassung.grabstein(grabstein), eingehend: AusgabeFassung.ausgabe(wiederherstellung)
                    )
                ]
        )

        let wiederherstellungLokal: [AusgabeFassung] = [.ausgabe(wiederherstellung)]
        let grabsteinEingehend: [AusgabeFassung] = [.grabstein(grabstein)]
        let ergebnisAusgabeLokal = Zusammenfuehrung.zusammenfuehren(
            lokal: wiederherstellungLokal,
            eingehend: grabsteinEingehend
        )
        #expect(
            ergebnisAusgabeLokal.konflikte
                == [
                    Konflikt(
                        lokal: AusgabeFassung.ausgabe(wiederherstellung), eingehend: AusgabeFassung.grabstein(grabstein)
                    )
                ]
        )
    }

    // MARK: - Standardfall: zwei konkurrierende Ausgabe-Änderungen

    @Test(
        "Löschung (Papierkorb) gegen inhaltliche Änderung bei gleicher Revision ist ein Konflikt, keine stille Löschung"
    )
    func testPapierkorbMarkierungGegenAenderungBeiGleicherRevisionIstKonflikt() throws {
        let tag = try testTag()
        let id = UUID()
        let kategorie = kategorieID()
        let lokalGeloescht = try testAusgabe(
            id: id, datum: tag, revision: 4, geraeteID: geraetA, kategorieID: kategorie, geloeschtAm: tag
        )
        let eingehendGeaendert = try testAusgabe(
            id: id, betragCent: 2000, datum: tag, revision: 4, geraeteID: geraetB, kategorieID: kategorie
        )
        let lokal: [AusgabeFassung] = [.ausgabe(lokalGeloescht)]
        let eingehend: [AusgabeFassung] = [.ausgabe(eingehendGeaendert)]
        let ergebnis = Zusammenfuehrung.zusammenfuehren(lokal: lokal, eingehend: eingehend)
        #expect(
            ergebnis.konflikte
                == [
                    Konflikt(
                        lokal: AusgabeFassung.ausgabe(lokalGeloescht),
                        eingehend: AusgabeFassung.ausgabe(eingehendGeaendert))
                ]
        )
    }
}
