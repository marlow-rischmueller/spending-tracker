import AusgabenDomain
import Foundation
import Testing

@Suite("ImportOrchestrierung")
struct ImportOrchestrierungTests {
    private func leererBestand() -> LokalerBestand {
        LokalerBestand(
            kategorien: [], unterkategorien: [], haendler: [], zahlungsquellen: [], ausgaben: [], grabsteine: [])
    }

    private func leereDatei(tag: Kalendertag, formatVersion: Int = SicherungsDatei.aktuelleFormatVersion)
        -> SicherungsDatei
    {
        SicherungsDatei(
            formatVersion: formatVersion,
            erstelltAm: tag,
            appVersion: "1.0",
            geraeteID: UUID(),
            kategorien: [],
            unterkategorien: [],
            haendler: [],
            zahlungsquellen: [],
            ausgaben: [],
            ausgabenGrabsteine: []
        )
    }

    // MARK: - formatVersion (Invariante 10)

    @Test("Eine unbekannte formatVersion wird vor jeder anderen Verarbeitung abgelehnt")
    func testUnbekannteFormatVersionWirdSofortAbgelehnt() throws {
        let tag = try testTag()
        let datei = leereDatei(tag: tag, formatVersion: SicherungsDatei.aktuelleFormatVersion + 1)
        #expect {
            _ = try ImportOrchestrierung(bestand: leererBestand(), datei: datei)
        } throws: { fehler in
            fehler as? ImportFehler
                == ImportFehler.formatVersionUnbekannt(
                    gefunden: SicherungsDatei.aktuelleFormatVersion + 1,
                    unterstuetzt: SicherungsDatei.aktuelleFormatVersion
                )
        }
    }

    // MARK: - Wirkungsübersicht: vollständig wiederherstellen

    @Test("vollstaendigWiederherstellen-Wirkungsübersicht zählt korrekt je Typ und enthält keine Konfliktangabe")
    func testVollstaendigWiederherstellenUebersicht() throws {
        let tag = try testTag()
        let kategorie = try testKategorie(tag: tag)
        let bestand = LokalerBestand(
            kategorien: [kategorie], unterkategorien: [], haendler: [], zahlungsquellen: [], ausgaben: [],
            grabsteine: []
        )
        let dateiKategorie1 = try testKategorie(name: "A", tag: tag)
        let dateiKategorie2 = try testKategorie(name: "B", tag: tag)
        let datei = SicherungsDatei(
            erstelltAm: tag, appVersion: "1.0", geraeteID: UUID(),
            kategorien: [dateiKategorie1, dateiKategorie2], unterkategorien: [], haendler: [], zahlungsquellen: [],
            ausgaben: [], ausgabenGrabsteine: []
        )
        let orchestrierung = try ImportOrchestrierung(bestand: bestand, datei: datei)
        let uebersicht = orchestrierung.wirkungsUebersicht(modus: .vollstaendigWiederherstellen)
        guard case .vollstaendigWiederherstellen(let details) = uebersicht else {
            Issue.record("Erwartete .vollstaendigWiederherstellen")
            return
        }
        #expect(details.anzahlAktuellJeTyp.kategorien == 1)
        #expect(details.anzahlInDateiJeTyp.kategorien == 2)
        #expect(details.erstelltAmDerDatei == tag)
        #expect(details.formatVersionDerDatei == SicherungsDatei.aktuelleFormatVersion)
    }

    // MARK: - Wirkungsübersicht: zusammenführen

    @Test("zusammenfuehren-Wirkungsübersicht zählt neu/aktualisiert/unveraendert/Konflikte je Typ korrekt")
    func testZusammenfuehrenUebersichtZaehlungJeTyp() throws {
        let tag = try testTag()
        let geraetLokal = UUID()
        let geraetEingehend = UUID()

        let unveraendertID = UUID()
        let lokaleKategorieUnveraendert = try testKategorie(
            id: unveraendertID, name: "Aktuell", revision: 5, geraeteID: geraetLokal, tag: tag
        )
        let eingehendeKategorieVeraltet = try testKategorie(
            id: unveraendertID, name: "Veraltet", revision: 2, geraeteID: geraetEingehend, tag: tag
        )

        let aktualisiertID = UUID()
        let lokaleKategorieAlt = try testKategorie(
            id: aktualisiertID, name: "Alt", revision: 1, geraeteID: geraetLokal, tag: tag
        )
        let eingehendeKategorieNeu = try testKategorie(
            id: aktualisiertID, name: "Neu", revision: 4, geraeteID: geraetEingehend, tag: tag
        )

        let konfliktID = UUID()
        let lokaleKategorieKonflikt = try testKategorie(
            id: konfliktID, name: "Lokal", revision: 3, geraeteID: geraetLokal, tag: tag
        )
        let eingehendeKategorieKonflikt = try testKategorie(
            id: konfliktID, name: "Eingehend", revision: 3, geraeteID: geraetEingehend, tag: tag
        )

        let neueKategorie = try testKategorie(name: "Ganz neu", revision: 1, geraeteID: geraetEingehend, tag: tag)

        let bestand = LokalerBestand(
            kategorien: [lokaleKategorieUnveraendert, lokaleKategorieAlt, lokaleKategorieKonflikt],
            unterkategorien: [], haendler: [], zahlungsquellen: [], ausgaben: [], grabsteine: []
        )
        let datei = SicherungsDatei(
            erstelltAm: tag, appVersion: "1.0", geraeteID: UUID(),
            kategorien: [
                eingehendeKategorieVeraltet, eingehendeKategorieNeu, eingehendeKategorieKonflikt, neueKategorie,
            ],
            unterkategorien: [], haendler: [], zahlungsquellen: [], ausgaben: [], ausgabenGrabsteine: []
        )
        let orchestrierung = try ImportOrchestrierung(bestand: bestand, datei: datei)
        let uebersicht = orchestrierung.wirkungsUebersicht(modus: .zusammenfuehren)
        guard case .zusammenfuehren(let details) = uebersicht else {
            Issue.record("Erwartete .zusammenfuehren")
            return
        }
        #expect(details.kategorien.neu == 1)
        #expect(details.kategorien.aktualisiert == 1)
        #expect(details.kategorien.unveraendert == 1)
        #expect(details.kategorien.konflikte.count == 1)
        #expect(details.anzahlKonflikteGesamt == 1)
    }

    // MARK: - Feste Ablaufreihenfolge (Invariante 2/3)

    @Test("Ein Schreibplan ist erst nach vollständigen Konfliktentscheidungen erreichbar")
    func testSchreibplanOhneVollstaendigeEntscheidungenWirftFehler() throws {
        let tag = try testTag()
        let geraetLokal = UUID()
        let geraetEingehend = UUID()
        let id = UUID()
        let lokal = try testKategorie(id: id, name: "Lokal", revision: 3, geraeteID: geraetLokal, tag: tag)
        let eingehend = try testKategorie(id: id, name: "Eingehend", revision: 3, geraeteID: geraetEingehend, tag: tag)

        let bestand = LokalerBestand(
            kategorien: [lokal], unterkategorien: [], haendler: [], zahlungsquellen: [], ausgaben: [], grabsteine: []
        )
        let datei = SicherungsDatei(
            erstelltAm: tag, appVersion: "1.0", geraeteID: UUID(),
            kategorien: [eingehend], unterkategorien: [], haendler: [], zahlungsquellen: [], ausgaben: [],
            ausgabenGrabsteine: []
        )
        let orchestrierung = try ImportOrchestrierung(bestand: bestand, datei: datei)

        #expect {
            _ = try orchestrierung.schreibplanFuerZusammenfuehren(entscheidungen: KonfliktEntscheidungen(), heute: tag)
        } throws: { fehler in
            fehler as? ImportFehler == ImportFehler.entscheidungenUnvollstaendig
        }
    }

    @Test("beideBehalten erzeugt eine neue Kategorie-UUID mit Namenssuffix, lokale Fassung bleibt unverändert")
    func testBeideBehaltenFuerKategorieErzeugtDuplikatMitNeuerID() throws {
        let tag = try testTag()
        let geraetLokal = UUID()
        let geraetEingehend = UUID()
        let id = UUID()
        let lokal = try testKategorie(id: id, name: "Lokal", revision: 3, geraeteID: geraetLokal, tag: tag)
        let eingehend = try testKategorie(id: id, name: "Eingehend", revision: 3, geraeteID: geraetEingehend, tag: tag)

        let bestand = LokalerBestand(
            kategorien: [lokal], unterkategorien: [], haendler: [], zahlungsquellen: [], ausgaben: [], grabsteine: []
        )
        let datei = SicherungsDatei(
            erstelltAm: tag, appVersion: "1.0", geraeteID: UUID(),
            kategorien: [eingehend], unterkategorien: [], haendler: [], zahlungsquellen: [], ausgaben: [],
            ausgabenGrabsteine: []
        )
        let orchestrierung = try ImportOrchestrierung(bestand: bestand, datei: datei)
        let entscheidungen = KonfliktEntscheidungen(kategorien: [id: .beideBehalten])
        let plan = try orchestrierung.schreibplanFuerZusammenfuehren(entscheidungen: entscheidungen, heute: tag)

        // Das Duplikat landet in `kategorienDuplikate`, nicht in `kategorien` – es ist eine neu
        // entstehende lokale Entität ohne gültige Änderungskennung, keine fremde Fassung
        // (Opus-Review-Befund B-4, gezielte Nachprüfung des P6-Reviews).
        #expect(plan.kategorien.isEmpty)
        #expect(plan.kategorienDuplikate.count == 1)
        let duplikat = try #require(plan.kategorienDuplikate.first)
        #expect(duplikat.metadaten.id != id)
        #expect(duplikat.name == "Eingehend (Import-Duplikat)")
    }

    @Test("eingehendeUebernehmen übernimmt die Fassung mit unveränderter Änderungskennung")
    func testEingehendeUebernehmenBehaeltAenderungskennung() throws {
        let tag = try testTag()
        let geraetLokal = UUID()
        let geraetEingehend = UUID()
        let id = UUID()
        let lokal = try testKategorie(id: id, name: "Lokal", revision: 3, geraeteID: geraetLokal, tag: tag)
        let eingehend = try testKategorie(id: id, name: "Eingehend", revision: 3, geraeteID: geraetEingehend, tag: tag)

        let bestand = LokalerBestand(
            kategorien: [lokal], unterkategorien: [], haendler: [], zahlungsquellen: [], ausgaben: [], grabsteine: []
        )
        let datei = SicherungsDatei(
            erstelltAm: tag, appVersion: "1.0", geraeteID: UUID(),
            kategorien: [eingehend], unterkategorien: [], haendler: [], zahlungsquellen: [], ausgaben: [],
            ausgabenGrabsteine: []
        )
        let orchestrierung = try ImportOrchestrierung(bestand: bestand, datei: datei)
        let entscheidungen = KonfliktEntscheidungen(kategorien: [id: .eingehendeUebernehmen])
        let plan = try orchestrierung.schreibplanFuerZusammenfuehren(entscheidungen: entscheidungen, heute: tag)

        #expect(plan.kategorien == [eingehend])
        #expect(plan.kategorien.first?.metadaten.aenderungskennung == eingehend.metadaten.aenderungskennung)
    }

    @Test("lokaleBehalten erzeugt keinen Schreibvorgang für diese Kategorie")
    func testLokaleBehaltenErzeugtKeinenSchreibvorgang() throws {
        let tag = try testTag()
        let geraetLokal = UUID()
        let geraetEingehend = UUID()
        let id = UUID()
        let lokal = try testKategorie(id: id, name: "Lokal", revision: 3, geraeteID: geraetLokal, tag: tag)
        let eingehend = try testKategorie(id: id, name: "Eingehend", revision: 3, geraeteID: geraetEingehend, tag: tag)

        let bestand = LokalerBestand(
            kategorien: [lokal], unterkategorien: [], haendler: [], zahlungsquellen: [], ausgaben: [], grabsteine: []
        )
        let datei = SicherungsDatei(
            erstelltAm: tag, appVersion: "1.0", geraeteID: UUID(),
            kategorien: [eingehend], unterkategorien: [], haendler: [], zahlungsquellen: [], ausgaben: [],
            ausgabenGrabsteine: []
        )
        let orchestrierung = try ImportOrchestrierung(bestand: bestand, datei: datei)
        let entscheidungen = KonfliktEntscheidungen(kategorien: [id: .lokaleBehalten])
        let plan = try orchestrierung.schreibplanFuerZusammenfuehren(entscheidungen: entscheidungen, heute: tag)

        #expect(plan.kategorien.isEmpty)
    }

    // MARK: - Referentielle Validierung über den finalen Schreibplan (zusammenführen)

    @Test(
        "Ein konfliktbedingt unzulässiger Schreibplan (fehlende Referenz erst nach beideBehalten) wird abgelehnt, vor jeder Sicherung"
    )
    func testReferentiellUngueltigerFinalerBestandWirdAbgelehnt() throws {
        let tag = try testTag()
        let kategorie = try testKategorie(tag: tag)
        let geraetLokal = UUID()
        let geraetEingehend = UUID()
        let ausgabeID = UUID()
        let lokaleAusgabe = try testAusgabe(
            id: ausgabeID, datum: tag, revision: 3, geraeteID: geraetLokal, kategorieID: kategorie.metadaten.id
        )
        // Die eingehende Fassung referenziert eine Kategorie, die im finalen Bestand nicht existiert.
        let fehlendeKategorie = UUID()
        let eingehendeAusgabe = try testAusgabe(
            id: ausgabeID, betragCent: 2000, datum: tag, revision: 3, geraeteID: geraetEingehend,
            kategorieID: fehlendeKategorie
        )

        let bestand = LokalerBestand(
            kategorien: [kategorie], unterkategorien: [], haendler: [], zahlungsquellen: [], ausgaben: [lokaleAusgabe],
            grabsteine: []
        )
        let datei = SicherungsDatei(
            erstelltAm: tag, appVersion: "1.0", geraeteID: UUID(),
            kategorien: [], unterkategorien: [], haendler: [], zahlungsquellen: [], ausgaben: [eingehendeAusgabe],
            ausgabenGrabsteine: []
        )
        let orchestrierung = try ImportOrchestrierung(bestand: bestand, datei: datei)
        let entscheidungen = KonfliktEntscheidungen(ausgaben: [ausgabeID: .eingehendeUebernehmen])

        #expect {
            _ = try orchestrierung.schreibplanFuerZusammenfuehren(entscheidungen: entscheidungen, heute: tag)
        } throws: { fehler in
            guard case ImportFehler.haengendeReferenzen(let liste) = fehler else { return false }
            return liste == [HaengendeReferenz(ausgabeID: ausgabeID, feld: .kategorie, fehlendeID: fehlendeKategorie)]
        }
    }

    // MARK: - Grabstein <-> Ausgabe Löschungen im Schreibplan

    @Test("Ein eingehender, gewinnender Grabstein erzeugt einen Eintrag in ausgabenLoeschen")
    func testGewinnenderGrabsteinErzeugtAusgabenLoeschenEintrag() throws {
        let tag = try testTag()
        let kategorie = try testKategorie(tag: tag)
        let geraetLokal = UUID()
        let geraetEingehend = UUID()
        let id = UUID()
        let lokaleAusgabe = try testAusgabe(
            id: id, datum: tag, revision: 3, geraeteID: geraetLokal, kategorieID: kategorie.metadaten.id
        )
        let eingehenderGrabstein = testGrabstein(id: id, revision: 6, geraeteID: geraetEingehend)

        let bestand = LokalerBestand(
            kategorien: [kategorie], unterkategorien: [], haendler: [], zahlungsquellen: [], ausgaben: [lokaleAusgabe],
            grabsteine: []
        )
        let datei = SicherungsDatei(
            erstelltAm: tag, appVersion: "1.0", geraeteID: UUID(),
            kategorien: [], unterkategorien: [], haendler: [], zahlungsquellen: [], ausgaben: [],
            ausgabenGrabsteine: [eingehenderGrabstein]
        )
        let orchestrierung = try ImportOrchestrierung(bestand: bestand, datei: datei)
        let plan = try orchestrierung.schreibplanFuerZusammenfuehren(
            entscheidungen: KonfliktEntscheidungen(), heute: tag)

        #expect(plan.grabsteine == [eingehenderGrabstein])
        #expect(plan.ausgabenLoeschen == [id])
        #expect(plan.grabsteineLoeschen.isEmpty)
        #expect(plan.ausgaben.isEmpty)
    }

    @Test("Eine eingehende, gewinnende Wiederherstellung erzeugt einen Eintrag in grabsteineLoeschen")
    func testGewinnendeWiederherstellungErzeugtGrabsteineLoeschenEintrag() throws {
        let tag = try testTag()
        let kategorie = try testKategorie(tag: tag)
        let geraetLokal = UUID()
        let geraetEingehend = UUID()
        let id = UUID()
        let lokalerGrabstein = testGrabstein(id: id, revision: 3, geraeteID: geraetLokal)
        let eingehendeWiederherstellung = try testAusgabe(
            id: id, datum: tag, revision: 6, geraeteID: geraetEingehend, kategorieID: kategorie.metadaten.id
        )

        let bestand = LokalerBestand(
            kategorien: [kategorie], unterkategorien: [], haendler: [], zahlungsquellen: [], ausgaben: [],
            grabsteine: [lokalerGrabstein]
        )
        let datei = SicherungsDatei(
            erstelltAm: tag, appVersion: "1.0", geraeteID: UUID(),
            kategorien: [], unterkategorien: [], haendler: [], zahlungsquellen: [],
            ausgaben: [eingehendeWiederherstellung],
            ausgabenGrabsteine: []
        )
        let orchestrierung = try ImportOrchestrierung(bestand: bestand, datei: datei)
        let plan = try orchestrierung.schreibplanFuerZusammenfuehren(
            entscheidungen: KonfliktEntscheidungen(), heute: tag)

        #expect(plan.ausgaben == [eingehendeWiederherstellung])
        #expect(plan.grabsteineLoeschen == [id])
        #expect(plan.ausgabenLoeschen.isEmpty)
        #expect(plan.grabsteine.isEmpty)
    }

    // MARK: - Konfliktbedingter Unterkategorie/Kategorie-Mismatch im finalen Schreibplan

    @Test(
        "Eine konfliktbedingt gewinnende Ausgabe, deren Unterkategorie im finalen Bestand zu einer anderen Kategorie gehört, wird abgelehnt"
    )
    func testKonfliktbedingterUnterkategorieMismatchWirdAbgelehnt() throws {
        let tag = try testTag()
        let geraetLokal = UUID()
        let geraetEingehend = UUID()

        // Zwei Kategorien und eine Unterkategorie, die lokal unverändert bleibt (kein eigener
        // Konflikt) und zu Kategorie A gehört.
        let kategorieA = try testKategorie(name: "A", revision: 1, geraeteID: geraetLokal, tag: tag)
        let kategorieB = try testKategorie(name: "B", revision: 1, geraeteID: geraetLokal, tag: tag)
        let unterkategorie = try testUnterkategorie(
            elternKategorieID: kategorieA.metadaten.id, revision: 1, geraeteID: geraetLokal, tag: tag
        )

        // Die Ausgabe selbst ist ein echter Konflikt (gleiche Revision, unterschiedliche geraeteID):
        // lokal referenziert sie Kategorie A (zusammen mit der Unterkategorie fachlich korrekt),
        // eingehend referenziert dieselbe Ausgabe-ID Kategorie B (mit derselben Unterkategorie – die
        // nach Anwendung dieser Entscheidung nicht mehr zur referenzierten Kategorie passt).
        let ausgabeID = UUID()
        let lokaleAusgabe = try testAusgabe(
            id: ausgabeID, datum: tag, revision: 5, geraeteID: geraetLokal, kategorieID: kategorieA.metadaten.id,
            unterkategorieID: unterkategorie.metadaten.id
        )
        let eingehendeAusgabe = try testAusgabe(
            id: ausgabeID, betragCent: 2000, datum: tag, revision: 5, geraeteID: geraetEingehend,
            kategorieID: kategorieB.metadaten.id, unterkategorieID: unterkategorie.metadaten.id
        )

        let bestand = LokalerBestand(
            kategorien: [kategorieA, kategorieB], unterkategorien: [unterkategorie], haendler: [], zahlungsquellen: [],
            ausgaben: [lokaleAusgabe], grabsteine: []
        )
        let datei = SicherungsDatei(
            erstelltAm: tag, appVersion: "1.0", geraeteID: UUID(),
            kategorien: [], unterkategorien: [], haendler: [], zahlungsquellen: [], ausgaben: [eingehendeAusgabe],
            ausgabenGrabsteine: []
        )
        let orchestrierung = try ImportOrchestrierung(bestand: bestand, datei: datei)

        // Die Ausgabe wird über eine Konfliktentscheidung aufgelöst (eingehende Fassung gewinnt); die
        // Unterkategorie selbst ist kein Konflikt und bleibt unverändert lokal bestehen – beide
        // Entscheidungen sind für sich genommen gültig, ihre Kombination ist es nicht.
        let entscheidungen = KonfliktEntscheidungen(ausgaben: [ausgabeID: .eingehendeUebernehmen])

        #expect {
            _ = try orchestrierung.schreibplanFuerZusammenfuehren(entscheidungen: entscheidungen, heute: tag)
        } throws: { fehler in
            guard case ImportFehler.unterkategorieGehoertNichtZurKategorie(let liste) = fehler else { return false }
            return liste
                == [
                    UnterkategorieKategorieMismatch(
                        ausgabeID: ausgabeID,
                        unterkategorieID: unterkategorie.metadaten.id,
                        erwarteteKategorieID: kategorieB.metadaten.id,
                        tatsaechlicheElternKategorieID: kategorieA.metadaten.id
                    )
                ]
        }
    }

    // MARK: - hoechsteGesehenRevision (ADR-009 §4.4)

    @Test("hoechsteGesehenRevision ist das Maximum über alle eingehenden Revisionen, auch verlierende")
    func testHoechsteGesehenRevisionUeberAlleGesehenenRevisionen() throws {
        let tag = try testTag()
        let geraetLokal = UUID()
        let geraetEingehend = UUID()
        let id = UUID()
        // Lokal gewinnt (hohe lokale Revision), die eingehende, VERLIERENDE Fassung hat trotzdem die
        // höchste Revision in der Datei.
        let lokal = try testKategorie(id: id, name: "Lokal", revision: 100, geraeteID: geraetLokal, tag: tag)
        let eingehend = try testKategorie(id: id, name: "Eingehend", revision: 42, geraeteID: geraetEingehend, tag: tag)

        let bestand = LokalerBestand(
            kategorien: [lokal], unterkategorien: [], haendler: [], zahlungsquellen: [], ausgaben: [], grabsteine: []
        )
        let datei = SicherungsDatei(
            erstelltAm: tag, appVersion: "1.0", geraeteID: UUID(),
            kategorien: [eingehend], unterkategorien: [], haendler: [], zahlungsquellen: [], ausgaben: [],
            ausgabenGrabsteine: []
        )
        let orchestrierung = try ImportOrchestrierung(bestand: bestand, datei: datei)
        let plan = try orchestrierung.schreibplanFuerZusammenfuehren(
            entscheidungen: KonfliktEntscheidungen(), heute: tag)

        #expect(plan.hoechsteGesehenRevision == 42)
    }

    // MARK: - P9.1 (E-1): Händler-Standardkategorie in beiden Importmodi (Opus-Befund B-2)

    /// Modus „vollständig wiederherstellen": Prüfrahmen ist ausschließlich der Dateiinhalt.
    @Test("pruefeDateiReferenziell lehnt einen Händler mit fehlender Standardkategorie ab")
    func testVollstaendigWiederherstellenLehntFehlendeStandardkategorieAb() throws {
        let tag = try testTag()
        let fehlendeID = UUID()
        let haendler = try testHaendler(anzeigename: "Edeka", tag: tag, standardKategorieID: fehlendeID)
        let datei = SicherungsDatei(
            erstelltAm: tag, appVersion: "1.0", geraeteID: UUID(),
            kategorien: [], unterkategorien: [], haendler: [haendler], zahlungsquellen: [],
            ausgaben: [], ausgabenGrabsteine: []
        )
        let orchestrierung = try ImportOrchestrierung(bestand: leererBestand(), datei: datei)

        #expect {
            try orchestrierung.pruefeDateiReferenziell()
        } throws: { fehler in
            guard case ImportFehler.haendlerOhneStandardkategorie(let liste) = fehler else { return false }
            return liste.map(\.anzeigename) == ["Edeka"] && liste.map(\.fehlendeKategorieID) == [fehlendeID]
        }
    }

    @Test("pruefeDateiReferenziell akzeptiert einen Händler, dessen Standardkategorie in der Datei liegt")
    func testVollstaendigWiederherstellenAkzeptiertVorhandeneStandardkategorie() throws {
        let tag = try testTag()
        let kategorie = try testKategorie(tag: tag)
        let haendler = try testHaendler(tag: tag, standardKategorieID: kategorie.metadaten.id)
        let datei = SicherungsDatei(
            erstelltAm: tag, appVersion: "1.0", geraeteID: UUID(),
            kategorien: [kategorie], unterkategorien: [], haendler: [haendler], zahlungsquellen: [],
            ausgaben: [], ausgabenGrabsteine: []
        )
        let orchestrierung = try ImportOrchestrierung(bestand: leererBestand(), datei: datei)
        try orchestrierung.pruefeDateiReferenziell()
    }

    /// Modus „zusammenführen": Prüfrahmen ist der **finale** Bestand nach allen Konfliktentscheidungen.
    /// Ein eingehender Händler ohne passende Kategorie darf auch dann nicht durchrutschen, wenn die
    /// lokale Seite Kategorien hat – nur eben nicht die referenzierte.
    @Test("schreibplanFuerZusammenfuehren lehnt eine fehlende Standardkategorie im Endbestand ab")
    func testZusammenfuehrenLehntFehlendeStandardkategorieAb() throws {
        let tag = try testTag()
        let fehlendeID = UUID()
        let lokaleKategorie = try testKategorie(name: "Lokal", tag: tag)
        let bestand = LokalerBestand(
            kategorien: [lokaleKategorie], unterkategorien: [], haendler: [], zahlungsquellen: [],
            ausgaben: [], grabsteine: []
        )
        let haendler = try testHaendler(anzeigename: "Edeka", tag: tag, standardKategorieID: fehlendeID)
        let datei = SicherungsDatei(
            erstelltAm: tag, appVersion: "1.0", geraeteID: UUID(),
            kategorien: [], unterkategorien: [], haendler: [haendler], zahlungsquellen: [],
            ausgaben: [], ausgabenGrabsteine: []
        )
        let orchestrierung = try ImportOrchestrierung(bestand: bestand, datei: datei)

        #expect {
            _ = try orchestrierung.schreibplanFuerZusammenfuehren(
                entscheidungen: KonfliktEntscheidungen(), heute: tag)
        } throws: { fehler in
            guard case ImportFehler.haendlerOhneStandardkategorie(let liste) = fehler else { return false }
            return liste.map(\.anzeigename) == ["Edeka"]
        }
    }

    /// Der finale Bestand vereinigt lokale und eingehende Fassungen: Liegt die referenzierte Kategorie
    /// **lokal** vor, ist der eingehende Händler gültig, obwohl die Datei selbst sie nicht enthält.
    @Test("schreibplanFuerZusammenfuehren akzeptiert eine lokal vorhandene Standardkategorie")
    func testZusammenfuehrenAkzeptiertLokalVorhandeneStandardkategorie() throws {
        let tag = try testTag()
        let lokaleKategorie = try testKategorie(name: "Lokal", tag: tag)
        let bestand = LokalerBestand(
            kategorien: [lokaleKategorie], unterkategorien: [], haendler: [], zahlungsquellen: [],
            ausgaben: [], grabsteine: []
        )
        let haendler = try testHaendler(tag: tag, standardKategorieID: lokaleKategorie.metadaten.id)
        let datei = SicherungsDatei(
            erstelltAm: tag, appVersion: "1.0", geraeteID: UUID(),
            kategorien: [], unterkategorien: [], haendler: [haendler], zahlungsquellen: [],
            ausgaben: [], ausgabenGrabsteine: []
        )
        let orchestrierung = try ImportOrchestrierung(bestand: bestand, datei: datei)
        let plan = try orchestrierung.schreibplanFuerZusammenfuehren(
            entscheidungen: KonfliktEntscheidungen(), heute: tag)
        #expect(plan.haendler.map(\.metadaten.id) == [haendler.metadaten.id])
    }

    /// „Beide behalten" erzeugt ein Duplikat, das die Standardkategorie der eingehenden Fassung
    /// mitträgt (B-1/B-3). Zeigt sie ins Leere, muss auch dieses Duplikat abgelehnt werden – der
    /// Prüfrahmen ist ausdrücklich der Endbestand **einschließlich** der Duplikate.
    @Test("schreibplanFuerZusammenfuehren prüft auch das beide-behalten-Duplikat")
    func testZusammenfuehrenPrueftAuchDuplikat() throws {
        let tag = try testTag()
        let fehlendeID = UUID()
        let gemeinsameID = UUID()
        let lokalerHaendler = try testHaendler(
            id: gemeinsameID, anzeigename: "Edeka lokal", revision: 2, geraeteID: UUID(), tag: tag)
        let bestand = LokalerBestand(
            kategorien: [], unterkategorien: [], haendler: [lokalerHaendler], zahlungsquellen: [],
            ausgaben: [], grabsteine: []
        )
        let eingehenderHaendler = try testHaendler(
            id: gemeinsameID, anzeigename: "Edeka fremd", revision: 2, geraeteID: UUID(), tag: tag,
            standardKategorieID: fehlendeID
        )
        let datei = SicherungsDatei(
            erstelltAm: tag, appVersion: "1.0", geraeteID: UUID(),
            kategorien: [], unterkategorien: [], haendler: [eingehenderHaendler], zahlungsquellen: [],
            ausgaben: [], ausgabenGrabsteine: []
        )
        let orchestrierung = try ImportOrchestrierung(bestand: bestand, datei: datei)

        #expect {
            _ = try orchestrierung.schreibplanFuerZusammenfuehren(
                entscheidungen: KonfliktEntscheidungen(haendler: [gemeinsameID: .beideBehalten]),
                heute: tag
            )
        } throws: { fehler in
            guard case ImportFehler.haendlerOhneStandardkategorie(let liste) = fehler else { return false }
            return liste.contains { $0.fehlendeKategorieID == fehlendeID }
        }
    }
}
