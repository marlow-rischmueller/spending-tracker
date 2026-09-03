import AusgabenDomain
import Foundation
import Testing

@Suite("ReferentielleValidierung (Invariante 11)")
struct ReferentielleValidierungTests {
    @Test("Ein vollständiger, referentiell korrekter Bestand wird akzeptiert")
    func testVollstaendigerBestandWirdAkzeptiert() throws {
        let tag = try testTag()
        let kategorie = try testKategorie(tag: tag)
        let unterkategorie = try testUnterkategorie(elternKategorieID: kategorie.metadaten.id, tag: tag)
        let haendler = try testHaendler(tag: tag)
        let zahlungsquelle = try testZahlungsquelle(tag: tag)
        let ausgabe = try testAusgabe(
            datum: tag,
            kategorieID: kategorie.metadaten.id,
            unterkategorieID: unterkategorie.metadaten.id,
            haendlerID: haendler.metadaten.id,
            zahlungsquelleID: zahlungsquelle.metadaten.id
        )
        try ReferentielleValidierung.pruefen(
            kategorien: [kategorie],
            unterkategorien: [unterkategorie],
            haendler: [haendler],
            zahlungsquellen: [zahlungsquelle],
            ausgaben: [ausgabe]
        )
    }

    @Test("Eine fehlende kategorieID wirft haengendeReferenzen mit korrekten IDs")
    func testFehlendeKategorieID() throws {
        let tag = try testTag()
        let fehlendeID = UUID()
        let ausgabe = try testAusgabe(datum: tag, kategorieID: fehlendeID)
        #expect {
            try ReferentielleValidierung.pruefen(
                kategorien: [], unterkategorien: [], haendler: [], zahlungsquellen: [], ausgaben: [ausgabe]
            )
        } throws: { fehler in
            guard case ImportFehler.haengendeReferenzen(let liste) = fehler else { return false }
            return liste == [
                HaengendeReferenz(ausgabeID: ausgabe.metadaten.id, feld: .kategorie, fehlendeID: fehlendeID)
            ]
        }
    }

    @Test("Eine fehlende unterkategorieID wirft haengendeReferenzen")
    func testFehlendeUnterkategorieID() throws {
        let tag = try testTag()
        let kategorie = try testKategorie(tag: tag)
        let fehlendeID = UUID()
        let ausgabe = try testAusgabe(datum: tag, kategorieID: kategorie.metadaten.id, unterkategorieID: fehlendeID)
        #expect {
            try ReferentielleValidierung.pruefen(
                kategorien: [kategorie], unterkategorien: [], haendler: [], zahlungsquellen: [], ausgaben: [ausgabe]
            )
        } throws: { fehler in
            guard case ImportFehler.haengendeReferenzen(let liste) = fehler else { return false }
            return liste
                == [HaengendeReferenz(ausgabeID: ausgabe.metadaten.id, feld: .unterkategorie, fehlendeID: fehlendeID)]
        }
    }

    @Test("Eine fehlende haendlerID wirft haengendeReferenzen")
    func testFehlendeHaendlerID() throws {
        let tag = try testTag()
        let kategorie = try testKategorie(tag: tag)
        let fehlendeID = UUID()
        let ausgabe = try testAusgabe(datum: tag, kategorieID: kategorie.metadaten.id, haendlerID: fehlendeID)
        #expect {
            try ReferentielleValidierung.pruefen(
                kategorien: [kategorie], unterkategorien: [], haendler: [], zahlungsquellen: [], ausgaben: [ausgabe]
            )
        } throws: { fehler in
            guard case ImportFehler.haengendeReferenzen(let liste) = fehler else { return false }
            return liste == [
                HaengendeReferenz(ausgabeID: ausgabe.metadaten.id, feld: .haendler, fehlendeID: fehlendeID)
            ]
        }
    }

    @Test("Eine fehlende zahlungsquelleID wirft haengendeReferenzen")
    func testFehlendeZahlungsquelleID() throws {
        let tag = try testTag()
        let kategorie = try testKategorie(tag: tag)
        let fehlendeID = UUID()
        let ausgabe = try testAusgabe(datum: tag, kategorieID: kategorie.metadaten.id, zahlungsquelleID: fehlendeID)
        #expect {
            try ReferentielleValidierung.pruefen(
                kategorien: [kategorie], unterkategorien: [], haendler: [], zahlungsquellen: [], ausgaben: [ausgabe]
            )
        } throws: { fehler in
            guard case ImportFehler.haengendeReferenzen(let liste) = fehler else { return false }
            return liste
                == [HaengendeReferenz(ausgabeID: ausgabe.metadaten.id, feld: .zahlungsquelle, fehlendeID: fehlendeID)]
        }
    }

    @Test("Mehrere gleichzeitige Hänger werden vollständig aufgelistet, nicht nur der erste")
    func testMehrereGleichzeitigeHaenger() throws {
        let tag = try testTag()
        let fehlendeKategorie = UUID()
        let fehlenderHaendler = UUID()
        let ausgabe1 = try testAusgabe(datum: tag, kategorieID: fehlendeKategorie)
        let kategorie = try testKategorie(tag: tag)
        let ausgabe2 = try testAusgabe(datum: tag, kategorieID: kategorie.metadaten.id, haendlerID: fehlenderHaendler)
        #expect {
            try ReferentielleValidierung.pruefen(
                kategorien: [kategorie], unterkategorien: [], haendler: [], zahlungsquellen: [],
                ausgaben: [ausgabe1, ausgabe2]
            )
        } throws: { fehler in
            guard case ImportFehler.haengendeReferenzen(let liste) = fehler else { return false }
            return liste.count == 2
                && liste.contains(
                    HaengendeReferenz(ausgabeID: ausgabe1.metadaten.id, feld: .kategorie, fehlendeID: fehlendeKategorie)
                )
                && liste.contains(
                    HaengendeReferenz(ausgabeID: ausgabe2.metadaten.id, feld: .haendler, fehlendeID: fehlenderHaendler)
                )
        }
    }

    @Test("Eine Unterkategorie mit abweichender Elternkategorie wirft unterkategorieGehoertNichtZurKategorie")
    func testUnterkategorieGehoertNichtZurKategorie() throws {
        let tag = try testTag()
        let kategorieA = try testKategorie(name: "A", tag: tag)
        let kategorieB = try testKategorie(name: "B", tag: tag)
        let unterkategorie = try testUnterkategorie(elternKategorieID: kategorieB.metadaten.id, tag: tag)
        let ausgabe = try testAusgabe(
            datum: tag, kategorieID: kategorieA.metadaten.id, unterkategorieID: unterkategorie.metadaten.id
        )
        #expect {
            try ReferentielleValidierung.pruefen(
                kategorien: [kategorieA, kategorieB], unterkategorien: [unterkategorie], haendler: [],
                zahlungsquellen: [],
                ausgaben: [ausgabe]
            )
        } throws: { fehler in
            guard case ImportFehler.unterkategorieGehoertNichtZurKategorie(let liste) = fehler else { return false }
            return liste
                == [
                    UnterkategorieKategorieMismatch(
                        ausgabeID: ausgabe.metadaten.id,
                        unterkategorieID: unterkategorie.metadaten.id,
                        erwarteteKategorieID: kategorieA.metadaten.id,
                        tatsaechlicheElternKategorieID: kategorieB.metadaten.id
                    )
                ]
        }
    }

    @Test("Eine korrekt zugeordnete Unterkategorie wird nicht fälschlich abgelehnt")
    func testKorrektZugeordneteUnterkategorieWirdAkzeptiert() throws {
        let tag = try testTag()
        let kategorie = try testKategorie(tag: tag)
        let unterkategorie = try testUnterkategorie(elternKategorieID: kategorie.metadaten.id, tag: tag)
        let ausgabe = try testAusgabe(
            datum: tag, kategorieID: kategorie.metadaten.id, unterkategorieID: unterkategorie.metadaten.id
        )
        try ReferentielleValidierung.pruefen(
            kategorien: [kategorie], unterkategorien: [unterkategorie], haendler: [], zahlungsquellen: [],
            ausgaben: [ausgabe]
        )
    }

    @Test(
        "Eine Unterkategorie ohne referenzierende Ausgabe, aber ohne vorhandene Elternkategorie, wirft unterkategorieOhneKategorie"
    )
    func testVerwaisteUnterkategorieOhneReferenzierendeAusgabe() throws {
        let tag = try testTag()
        let fehlendeElternID = UUID()
        let unterkategorie = try testUnterkategorie(elternKategorieID: fehlendeElternID, tag: tag)
        #expect {
            try ReferentielleValidierung.pruefen(
                kategorien: [], unterkategorien: [unterkategorie], haendler: [], zahlungsquellen: [], ausgaben: []
            )
        } throws: { fehler in
            guard case ImportFehler.unterkategorieOhneKategorie(let liste) = fehler else { return false }
            return liste == [unterkategorie.metadaten.id]
        }
    }

    @Test(
        "Eine von keiner Ausgabe referenzierte, aber korrekt zugeordnete Unterkategorie wird nicht fälschlich abgelehnt"
    )
    func testVerwaisteAberKorrektZugeordneteUnterkategorieWirdAkzeptiert() throws {
        let tag = try testTag()
        let kategorie = try testKategorie(tag: tag)
        let unterkategorie = try testUnterkategorie(elternKategorieID: kategorie.metadaten.id, tag: tag)
        try ReferentielleValidierung.pruefen(
            kategorien: [kategorie], unterkategorien: [unterkategorie], haendler: [], zahlungsquellen: [], ausgaben: []
        )
    }

    // MARK: - P9.1 (E-1): Händler-Standardkategorie (Opus-Befund B-2)

    @Test("Ein Händler ohne Standardkategorie ist gültig")
    func testHaendlerOhneStandardkategorieIstGueltig() throws {
        let tag = try testTag()
        let kategorie = try testKategorie(tag: tag)
        let haendler = try testHaendler(tag: tag, standardKategorieID: nil)
        try ReferentielleValidierung.pruefen(
            kategorien: [kategorie],
            unterkategorien: [],
            haendler: [haendler],
            zahlungsquellen: [],
            ausgaben: []
        )
    }

    @Test("Ein Händler mit vorhandener Standardkategorie ist gültig")
    func testHaendlerMitVorhandenerStandardkategorieIstGueltig() throws {
        let tag = try testTag()
        let kategorie = try testKategorie(tag: tag)
        let haendler = try testHaendler(tag: tag, standardKategorieID: kategorie.metadaten.id)
        try ReferentielleValidierung.pruefen(
            kategorien: [kategorie],
            unterkategorien: [],
            haendler: [haendler],
            zahlungsquellen: [],
            ausgaben: []
        )
    }

    @Test("Eine fehlende Standardkategorie wird abgelehnt und benennt Händler und fehlende ID")
    func testFehlendeStandardkategorieWirdAbgelehnt() throws {
        let tag = try testTag()
        let fehlendeID = UUID()
        let haendler = try testHaendler(anzeigename: "Edeka", tag: tag, standardKategorieID: fehlendeID)
        #expect {
            try ReferentielleValidierung.pruefen(
                kategorien: [], unterkategorien: [], haendler: [haendler], zahlungsquellen: [], ausgaben: []
            )
        } throws: { fehler in
            guard case ImportFehler.haendlerOhneStandardkategorie(let liste) = fehler else { return false }
            return liste == [
                HaendlerStandardkategorieHaenger(
                    haendlerID: haendler.metadaten.id,
                    anzeigename: "Edeka",
                    fehlendeKategorieID: fehlendeID
                )
            ]
        }
    }

    /// Wie die übrigen Prüfungen sammelt auch diese **alle** Treffer, statt beim ersten abzubrechen –
    /// sonst müsste die Person die Datei mehrfach importieren, um alle Ursachen zu sehen.
    @Test("Mehrere Händler mit fehlender Standardkategorie werden vollständig aufgelistet")
    func testMehrereFehlendeStandardkategorienWerdenVollstaendigAufgelistet() throws {
        let tag = try testTag()
        let ersteFehlende = UUID()
        let zweiteFehlende = UUID()
        let kategorie = try testKategorie(tag: tag)
        let haendlerA = try testHaendler(anzeigename: "Edeka", tag: tag, standardKategorieID: ersteFehlende)
        let haendlerB = try testHaendler(anzeigename: "Rewe", tag: tag, standardKategorieID: zweiteFehlende)
        let haendlerOk = try testHaendler(
            anzeigename: "Kiosk", tag: tag, standardKategorieID: kategorie.metadaten.id)

        #expect {
            try ReferentielleValidierung.pruefen(
                kategorien: [kategorie],
                unterkategorien: [],
                haendler: [haendlerA, haendlerOk, haendlerB],
                zahlungsquellen: [],
                ausgaben: []
            )
        } throws: { fehler in
            guard case ImportFehler.haendlerOhneStandardkategorie(let liste) = fehler else { return false }
            return liste.count == 2
                && Set(liste.map(\.anzeigename)) == ["Edeka", "Rewe"]
                && Set(liste.map(\.fehlendeKategorieID)) == [ersteFehlende, zweiteFehlende]
        }
    }

    @Test("Die deutsche Fehlermeldung benennt die betroffenen Händler namentlich")
    func testFehlermeldungBenenntHaendler() throws {
        let fehler = ImportFehler.haendlerOhneStandardkategorie([
            HaendlerStandardkategorieHaenger(
                haendlerID: UUID(), anzeigename: "Edeka", fehlendeKategorieID: UUID()),
            HaendlerStandardkategorieHaenger(
                haendlerID: UUID(), anzeigename: "Rewe", fehlendeKategorieID: UUID()),
        ])
        let meldung = try #require(fehler.errorDescription)
        #expect(meldung.contains("Edeka"))
        #expect(meldung.contains("Rewe"))
        #expect(meldung.contains("Der Import wurde nicht durchgeführt."))
    }

    /// Eine archivierte Kategorie ist ein gültiges Ziel (E-1: Archivieren macht den Händler lediglich
    /// schnellzugriffs-untauglich, es macht die Zuordnung nicht ungültig).
    @Test("Eine archivierte Standardkategorie ist ein gültiges Ziel")
    func testArchivierteStandardkategorieIstGueltig() throws {
        let tag = try testTag()
        let kategorie = try testKategorie(tag: tag).archivieren()
        let haendler = try testHaendler(tag: tag, standardKategorieID: kategorie.metadaten.id)
        try ReferentielleValidierung.pruefen(
            kategorien: [kategorie],
            unterkategorien: [],
            haendler: [haendler],
            zahlungsquellen: [],
            ausgaben: []
        )
    }
}
