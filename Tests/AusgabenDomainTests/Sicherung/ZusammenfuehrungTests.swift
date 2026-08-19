import AusgabenDomain
import Foundation
import Testing

/// Deckt die vollständige ADR-009-§4.5-Vergleichstabelle ab, generisch für eine Stammdaten-Fassung
/// (`Kategorie`) sowie für `AusgabeFassung` (letztere zusätzlich mit den drei Grabstein-Pflichtfällen
/// aus ADR-009 §4.8, siehe `AusgabeFassungGrabsteinTests`).
@Suite("Zusammenfuehrung – ADR-009 §4.5-Tabelle")
struct ZusammenfuehrungTests {
    private let geraetA = UUID()
    private let geraetB = UUID()

    // MARK: - Vorrang (reine Funktion)

    @Test("Höhere Revision gewinnt, unabhängig von geraeteID")
    func testVorrangHoehereRevisionGewinnt() throws {
        let a = Aenderungskennung(revision: 5, geraeteID: geraetA)
        let b = Aenderungskennung(revision: 3, geraeteID: geraetB)
        #expect(vorrang(lokal: a, eingehend: b) == .lokal)
        #expect(vorrang(lokal: b, eingehend: a) == .eingehend)
    }

    @Test("Gleiche Revision, gleiche geraeteID -> gleich")
    func testVorrangGleicheRevisionGleichesGeraet() throws {
        let a = Aenderungskennung(revision: 5, geraeteID: geraetA)
        let b = Aenderungskennung(revision: 5, geraeteID: geraetA)
        #expect(vorrang(lokal: a, eingehend: b) == .gleich)
    }

    @Test("Gleiche Revision, unterschiedliche geraeteID -> Konflikt, in beiden Richtungen identisch")
    func testVorrangGleicheRevisionUnterschiedlichesGeraet() throws {
        let a = Aenderungskennung(revision: 5, geraeteID: geraetA)
        let b = Aenderungskennung(revision: 5, geraeteID: geraetB)
        #expect(vorrang(lokal: a, eingehend: b) == .konflikt)
        #expect(vorrang(lokal: b, eingehend: a) == .konflikt)
    }

    // MARK: - Zusammenfuehrung (Kategorie als Stellvertreter für die vier Stammdatentypen)

    @Test("Nur in eingehend vorhanden -> neu")
    func testNeu() throws {
        let tag = try testTag()
        let eingehend = try testKategorie(name: "Freizeit", revision: 1, geraeteID: geraetA, tag: tag)
        let ergebnis = Zusammenfuehrung.zusammenfuehren(lokal: [Kategorie](), eingehend: [eingehend])
        #expect(ergebnis.neu == [eingehend])
        #expect(ergebnis.aktualisiert.isEmpty)
        #expect(ergebnis.unveraendert.isEmpty)
        #expect(ergebnis.konflikte.isEmpty)
    }

    @Test("Eingehend gewinnt -> aktualisiert, mit unveränderter Änderungskennung")
    func testAktualisiertWennEingehendGewinnt() throws {
        let tag = try testTag()
        let id = UUID()
        let lokal = try testKategorie(id: id, name: "Alt", revision: 2, geraeteID: geraetA, tag: tag)
        let eingehend = try testKategorie(id: id, name: "Neu", revision: 5, geraeteID: geraetB, tag: tag)
        let ergebnis = Zusammenfuehrung.zusammenfuehren(lokal: [lokal], eingehend: [eingehend])
        #expect(ergebnis.aktualisiert == [eingehend])
        #expect(ergebnis.aktualisiert.first?.aenderungskennung == eingehend.aenderungskennung)
        #expect(ergebnis.neu.isEmpty)
        #expect(ergebnis.unveraendert.isEmpty)
        #expect(ergebnis.konflikte.isEmpty)
    }

    @Test("Lokal gewinnt -> unveraendert")
    func testUnveraendertWennLokalGewinnt() throws {
        let tag = try testTag()
        let id = UUID()
        let lokal = try testKategorie(id: id, name: "Aktuell", revision: 7, geraeteID: geraetA, tag: tag)
        let eingehend = try testKategorie(id: id, name: "Veraltet", revision: 3, geraeteID: geraetB, tag: tag)
        let ergebnis = Zusammenfuehrung.zusammenfuehren(lokal: [lokal], eingehend: [eingehend])
        #expect(ergebnis.unveraendert == [lokal])
        #expect(ergebnis.aktualisiert.isEmpty)
        #expect(ergebnis.konflikte.isEmpty)
    }

    @Test("Gleiche Revision und geraeteID, identischer Inhalt -> unveraendert, kein Konflikt")
    func testGleicheRevisionIdentischerInhaltIstUnveraendert() throws {
        let tag = try testTag()
        let id = UUID()
        let lokal = try testKategorie(id: id, name: "Freizeit", revision: 4, geraeteID: geraetA, tag: tag)
        let eingehend = try testKategorie(id: id, name: "Freizeit", revision: 4, geraeteID: geraetA, tag: tag)
        let ergebnis = Zusammenfuehrung.zusammenfuehren(lokal: [lokal], eingehend: [eingehend])
        #expect(ergebnis.unveraendert == [lokal])
        #expect(ergebnis.konflikte.isEmpty)
    }

    @Test("Gleiche Revision und geraeteID, aber abweichender Inhalt -> Datenfehler, als Konflikt behandelt")
    func testGleicheRevisionGleichesGeraetAberAbweichenderInhaltIstKonflikt() throws {
        let tag = try testTag()
        let id = UUID()
        let lokal = try testKategorie(id: id, name: "Freizeit", revision: 4, geraeteID: geraetA, tag: tag)
        let eingehend = try testKategorie(id: id, name: "Anders", revision: 4, geraeteID: geraetA, tag: tag)
        let ergebnis = Zusammenfuehrung.zusammenfuehren(lokal: [lokal], eingehend: [eingehend])
        #expect(ergebnis.konflikte == [Konflikt(lokal: lokal, eingehend: eingehend)])
        #expect(ergebnis.unveraendert.isEmpty)
    }

    @Test("Gleiche Revision, unterschiedliche geraeteID -> echter Konflikt, in beiden Richtungen identisch")
    func testEchterKonfliktInBeidenRichtungen() throws {
        let tag = try testTag()
        let id = UUID()
        let a = try testKategorie(id: id, name: "Fassung A", revision: 4, geraeteID: geraetA, tag: tag)
        let b = try testKategorie(id: id, name: "Fassung B", revision: 4, geraeteID: geraetB, tag: tag)

        let ergebnisAB = Zusammenfuehrung.zusammenfuehren(lokal: [a], eingehend: [b])
        #expect(ergebnisAB.konflikte == [Konflikt(lokal: a, eingehend: b)])

        let ergebnisBA = Zusammenfuehrung.zusammenfuehren(lokal: [b], eingehend: [a])
        #expect(ergebnisBA.konflikte == [Konflikt(lokal: b, eingehend: a)])
    }

    @Test("Lokale, vom Import unberührte Datensätze tauchen im Ergebnis nicht auf")
    func testLokalUnberuehrteDatensaetzeTauchenNichtAuf() throws {
        let tag = try testTag()
        let nurLokal = try testKategorie(name: "Nur lokal", revision: 1, geraeteID: geraetA, tag: tag)
        let ergebnis = Zusammenfuehrung.zusammenfuehren(lokal: [nurLokal], eingehend: [Kategorie]())
        #expect(ergebnis.neu.isEmpty)
        #expect(ergebnis.aktualisiert.isEmpty)
        #expect(ergebnis.unveraendert.isEmpty)
        #expect(ergebnis.konflikte.isEmpty)
    }

    // MARK: - Konvergenz bei wechselseitigem Import

    @Test("Wechselseitiger Import konvergiert: ein zweiter Durchlauf ändert nichts mehr")
    func testKonvergenzBeiWechselseitigemImport() throws {
        let tag = try testTag()
        let id = UUID()
        // Gerät A hat Revision 3, Gerät B importiert von A.
        let fassungA = try testKategorie(id: id, name: "Von A", revision: 3, geraeteID: geraetA, tag: tag)
        let bLokalLeer = [Kategorie]()
        let ersterImportBeiB = Zusammenfuehrung.zusammenfuehren(lokal: bLokalLeer, eingehend: [fassungA])
        #expect(ersterImportBeiB.neu == [fassungA])

        // B übernimmt die Fassung unverändert (ADR-009 §4.4: keine neue Revision beim Übernehmen).
        let bBestandNachImport = [fassungA]

        // Ein zweiter Import derselben Datei bei B ergibt „unverändert", keine Duplikate.
        let zweiterImportBeiB = Zusammenfuehrung.zusammenfuehren(lokal: bBestandNachImport, eingehend: [fassungA])
        #expect(zweiterImportBeiB.unveraendert == [fassungA])
        #expect(zweiterImportBeiB.neu.isEmpty)
        #expect(zweiterImportBeiB.aktualisiert.isEmpty)
        #expect(zweiterImportBeiB.konflikte.isEmpty)

        // A importiert im Gegenzug von B zurück: A hat exakt dieselbe Fassung -> unverändert, kein
        // dritter Durchlauf in irgendeine Richtung ändert noch etwas.
        let rueckImportBeiA = Zusammenfuehrung.zusammenfuehren(lokal: [fassungA], eingehend: bBestandNachImport)
        #expect(rueckImportBeiA.unveraendert == [fassungA])
        #expect(rueckImportBeiA.konflikte.isEmpty)
    }
}
