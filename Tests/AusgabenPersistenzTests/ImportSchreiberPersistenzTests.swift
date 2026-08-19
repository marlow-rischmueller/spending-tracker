import AusgabenDomain
import Foundation
import Testing

@testable import AusgabenPersistenz

@Suite("ImportSchreiber – Persistenz")
struct ImportSchreiberPersistenzTests {
    private func heute() throws -> Kalendertag { try Kalendertag(jahr: 2026, monat: 8, tag: 30) }

    private func vollstaendigeDatei(tag: Kalendertag, geraeteID: UUID = UUID()) throws -> SicherungsDatei {
        let kategorie = try testKategorie(geraeteID: geraeteID, tag: tag)
        let unterkategorie = try testUnterkategorie(
            elternKategorieID: kategorie.metadaten.id, geraeteID: geraeteID, tag: tag)
        let haendler = try testHaendler(geraeteID: geraeteID, tag: tag)
        let zahlungsquelle = try testZahlungsquelle(geraeteID: geraeteID, tag: tag)
        let ausgabe = try testAusgabe(
            datum: tag, geraeteID: geraeteID, kategorieID: kategorie.metadaten.id,
            unterkategorieID: unterkategorie.metadaten.id, haendlerID: haendler.metadaten.id,
            zahlungsquelleID: zahlungsquelle.metadaten.id
        )
        let papierkorbAusgabe = try testAusgabe(
            betragCent: 250, datum: tag, revision: 20, geraeteID: geraeteID, kategorieID: kategorie.metadaten.id,
            geloeschtAm: tag
        )
        let grabstein = testGrabstein(revision: 30, geraeteID: geraeteID)
        return SicherungsDatei(
            erstelltAm: tag,
            appVersion: "1.0",
            geraeteID: geraeteID,
            kategorien: [kategorie],
            unterkategorien: [unterkategorie],
            haendler: [haendler],
            zahlungsquellen: [zahlungsquelle],
            ausgaben: [ausgabe, papierkorbAusgabe],
            ausgabenGrabsteine: [grabstein]
        )
    }

    // MARK: - vollstaendigWiederherstellen

    @Test(
        "vollstaendigWiederherstellen: Roundtrip aller sechs Typen, geraeteID unverändert, lokalerZaehler korrekt angehoben"
    )
    func testVollstaendigWiederherstellenRoundtrip() async throws {
        let speicher = try neuerSpeicher()
        let tag = try heute()
        let eigeneGeraeteID = try await speicher.lesen().geraeteID

        let datei = try vollstaendigeDatei(tag: tag)
        let importSchreiber: any ImportSchreiber = speicher
        try await importSchreiber.vollstaendigWiederherstellen(datei, heute: tag)

        let kategorieRepository: any KategorieRepository = speicher
        let unterkategorieRepository: any UnterkategorieRepository = speicher
        let haendlerRepository: any HaendlerRepository = speicher
        let zahlungsquelleRepository: any ZahlungsquelleRepository = speicher
        let ausgabeRepository: any AusgabeRepository = speicher
        let grabsteinRepository: any GrabsteinRepository = speicher

        #expect(try await kategorieRepository.finden(id: datei.kategorien[0].metadaten.id) == datei.kategorien[0])
        #expect(
            try await unterkategorieRepository.finden(id: datei.unterkategorien[0].metadaten.id)
                == datei.unterkategorien[0]
        )
        #expect(try await haendlerRepository.finden(id: datei.haendler[0].metadaten.id) == datei.haendler[0])
        #expect(
            try await zahlungsquelleRepository.finden(id: datei.zahlungsquellen[0].metadaten.id)
                == datei.zahlungsquellen[0]
        )
        for ausgabe in datei.ausgaben {
            #expect(try await ausgabeRepository.finden(id: ausgabe.metadaten.id) == ausgabe)
        }
        #expect(try await grabsteinRepository.finden(id: datei.ausgabenGrabsteine[0].id) == datei.ausgabenGrabsteine[0])

        let zustandNachher = try await speicher.lesen()
        #expect(zustandNachher.geraeteID == eigeneGeraeteID, "geraeteID darf von keinem Import überschrieben werden.")
        #expect(zustandNachher.lokalerZaehler == datei.hoechsteRevision())
    }

    @Test(
        "vollstaendigWiederherstellen ersetzt einen vorhandenen Bestand vollständig, inklusive Papierkorb und Grabsteinen"
    )
    func testVollstaendigWiederherstellenErsetztVorhandenenBestandVollstaendig() async throws {
        let speicher = try neuerSpeicher()
        let tag = try heute()
        let kategorieRepository: any KategorieRepository = speicher
        let ausgabeRepository: any AusgabeRepository = speicher

        // Vorhandener lokaler Bestand inklusive Papierkorb + Grabstein-artigem Zustand.
        let alteKategorie = try await kategorieRepository.speichern(
            Kategorie(metadaten: .neuAngelegt(heute: tag), name: "Alt", sortierung: 0), heute: tag
        )
        let alteAusgabe = try await ausgabeRepository.speichern(
            Ausgabe(
                metadaten: .neuAngelegt(heute: tag), betrag: try Geldbetrag(cent: 100), datum: tag, heute: tag,
                kategorieID: alteKategorie.metadaten.id
            ), heute: tag
        )
        let alteAusgabeImPapierkorb = try await ausgabeRepository.speichern(alteAusgabe.geloescht(am: tag), heute: tag)
        let alterGrabstein = try await ausgabeRepository.endgueltigLoeschen(
            ausgabeID: alteAusgabeImPapierkorb.metadaten.id, heute: tag
        )

        let neueDatei = try vollstaendigeDatei(tag: tag)
        let importSchreiber: any ImportSchreiber = speicher
        try await importSchreiber.vollstaendigWiederherstellen(neueDatei, heute: tag)

        #expect(try await kategorieRepository.finden(id: alteKategorie.metadaten.id) == nil)
        let grabsteinRepository: any GrabsteinRepository = speicher
        #expect(try await grabsteinRepository.finden(id: alterGrabstein.id) == nil)
        #expect(try await kategorieRepository.finden(id: neueDatei.kategorien[0].metadaten.id) != nil)
    }

    @Test("Ein injizierter Speicherfehler bei vollstaendigWiederherstellen ändert weder Entitäten noch den Zähler")
    func testFehlerinjektionBeiVollstaendigWiederherstellen() async throws {
        let container = try AusgabenModelContainer.erzeugeInMemory()
        let speicher = SwiftDataSpeicher(container: container)
        let tag = try heute()
        let kategorieRepository: any KategorieRepository = speicher
        let vorhandeneKategorie = try await kategorieRepository.speichern(
            Kategorie(metadaten: .neuAngelegt(heute: tag), name: "Bestehend", sortierung: 0), heute: tag
        )
        let zustandVorher = try await speicher.lesen()

        struct InjizierterTestFehler: Error, Equatable {}
        await speicher.setzeNaechstenTestFehlerBeimSpeichern(InjizierterTestFehler())

        let datei = try vollstaendigeDatei(tag: tag)
        let importSchreiber: any ImportSchreiber = speicher
        await #expect(throws: InjizierterTestFehler.self) {
            try await importSchreiber.vollstaendigWiederherstellen(datei, heute: tag)
        }

        #expect(try await kategorieRepository.finden(id: vorhandeneKategorie.metadaten.id) != nil)
        #expect(try await kategorieRepository.finden(id: datei.kategorien[0].metadaten.id) == nil)
        let zustandNachher = try await speicher.lesen()
        #expect(zustandNachher.lokalerZaehler == zustandVorher.lokalerZaehler)

        let frischerSpeicher = SwiftDataSpeicher(container: container)
        let frischesRepo: any KategorieRepository = frischerSpeicher
        #expect(try await frischesRepo.finden(id: vorhandeneKategorie.metadaten.id) != nil)
        #expect(try await frischesRepo.finden(id: datei.kategorien[0].metadaten.id) == nil)
    }

    // MARK: - zusammenfuehrenSchreiben

    @Test("zusammenfuehrenSchreiben wendet Upserts, Löschungen und Grabstein-Upserts korrekt an")
    func testZusammenfuehrenSchreibenWendetPlanAn() async throws {
        let speicher = try neuerSpeicher()
        let tag = try heute()
        let kategorieRepository: any KategorieRepository = speicher
        let ausgabeRepository: any AusgabeRepository = speicher
        let grabsteinRepository: any GrabsteinRepository = speicher

        let kategorie = try await kategorieRepository.speichern(
            Kategorie(metadaten: .neuAngelegt(heute: tag), name: "Lebensmittel", sortierung: 0), heute: tag
        )
        // Eine lokale Ausgabe, die per Plan durch eine gewinnende Grabstein-Fassung ersetzt wird.
        let zuErsetzendeAusgabe = try await ausgabeRepository.speichern(
            Ausgabe(
                metadaten: .neuAngelegt(heute: tag), betrag: try Geldbetrag(cent: 500), datum: tag, heute: tag,
                kategorieID: kategorie.metadaten.id
            ), heute: tag
        )
        let neueKategorie = try testKategorie(name: "Import-Kategorie", revision: 99, tag: tag)
        let neueAusgabe = try testAusgabe(datum: tag, revision: 99, kategorieID: kategorie.metadaten.id)
        let neuerGrabstein = Grabstein(
            id: zuErsetzendeAusgabe.metadaten.id, entitaetsTyp: .ausgabe,
            aenderungskennung: Aenderungskennung(revision: 99, geraeteID: UUID())
        )

        let plan = ZusammenfuehrungsSchreibplan(
            kategorien: [neueKategorie], unterkategorien: [], haendler: [], zahlungsquellen: [],
            ausgaben: [neueAusgabe], ausgabenLoeschen: [zuErsetzendeAusgabe.metadaten.id],
            grabsteine: [neuerGrabstein], grabsteineLoeschen: [], hoechsteGesehenRevision: 99
        )

        let importSchreiber: any ImportSchreiber = speicher
        try await importSchreiber.zusammenfuehrenSchreiben(plan, heute: tag)

        #expect(try await kategorieRepository.finden(id: neueKategorie.metadaten.id) == neueKategorie)
        #expect(try await ausgabeRepository.finden(id: neueAusgabe.metadaten.id) == neueAusgabe)
        #expect(try await ausgabeRepository.finden(id: zuErsetzendeAusgabe.metadaten.id) == nil)
        #expect(try await grabsteinRepository.finden(id: neuerGrabstein.id) == neuerGrabstein)

        let zustand = try await speicher.lesen()
        #expect(zustand.lokalerZaehler >= 99)
    }

    @Test(
        "zusammenfuehrenSchreiben wendet grabsteineLoeschen an, wenn eine Wiederherstellung einen lokalen Grabstein ersetzt"
    )
    func testZusammenfuehrenSchreibenWendetGrabsteineLoeschenAn() async throws {
        let speicher = try neuerSpeicher()
        let tag = try heute()
        let kategorieRepository: any KategorieRepository = speicher
        let ausgabeRepository: any AusgabeRepository = speicher
        let grabsteinRepository: any GrabsteinRepository = speicher

        let kategorie = try await kategorieRepository.speichern(
            Kategorie(metadaten: .neuAngelegt(heute: tag), name: "Lebensmittel", sortierung: 0), heute: tag
        )
        let auszuloeschendeAusgabe = try await ausgabeRepository.speichern(
            Ausgabe(
                metadaten: .neuAngelegt(heute: tag), betrag: try Geldbetrag(cent: 500), datum: tag, heute: tag,
                kategorieID: kategorie.metadaten.id
            ), heute: tag
        )
        let ausgabeImPapierkorb = try await ausgabeRepository.speichern(
            auszuloeschendeAusgabe.geloescht(am: tag), heute: tag)
        let lokalerGrabstein = try await ausgabeRepository.endgueltigLoeschen(
            ausgabeID: ausgabeImPapierkorb.metadaten.id, heute: tag
        )

        let wiederhergestellteAusgabe = try testAusgabe(
            id: lokalerGrabstein.id, datum: tag, revision: 200, kategorieID: kategorie.metadaten.id
        )
        let plan = ZusammenfuehrungsSchreibplan(
            kategorien: [], unterkategorien: [], haendler: [], zahlungsquellen: [],
            ausgaben: [wiederhergestellteAusgabe], ausgabenLoeschen: [],
            grabsteine: [], grabsteineLoeschen: [lokalerGrabstein.id], hoechsteGesehenRevision: 200
        )

        let importSchreiber: any ImportSchreiber = speicher
        try await importSchreiber.zusammenfuehrenSchreiben(plan, heute: tag)

        #expect(try await grabsteinRepository.finden(id: lokalerGrabstein.id) == nil)
        #expect(
            try await ausgabeRepository.finden(id: wiederhergestellteAusgabe.metadaten.id) == wiederhergestellteAusgabe)
    }

    @Test(
        "zusammenfuehrenSchreiben hebt lokalerZaehler auf hoechsteGesehenRevision an, auch über verlierende Revisionen hinweg"
    )
    func testZusammenfuehrenSchreibenHebtZaehlerUeberGesehenAn() async throws {
        let speicher = try neuerSpeicher()
        let tag = try heute()
        // Kein Upsert, aber eine hohe „gesehene" Revision – muss den Zähler dennoch anheben
        // (ADR-009 §4.4: „für jede gesehene fremde Fassung – auch für die, die den Vergleich verliert").
        let plan = ZusammenfuehrungsSchreibplan(
            kategorien: [], unterkategorien: [], haendler: [], zahlungsquellen: [], ausgaben: [], ausgabenLoeschen: [],
            grabsteine: [], grabsteineLoeschen: [], hoechsteGesehenRevision: 555
        )
        let importSchreiber: any ImportSchreiber = speicher
        try await importSchreiber.zusammenfuehrenSchreiben(plan, heute: tag)
        let zustand = try await speicher.lesen()
        #expect(zustand.lokalerZaehler == 555)
    }

    @Test("Ein injizierter Speicherfehler bei zusammenfuehrenSchreiben hinterlässt keinen Teilzustand")
    func testFehlerinjektionBeiZusammenfuehrenSchreiben() async throws {
        let container = try AusgabenModelContainer.erzeugeInMemory()
        let speicher = SwiftDataSpeicher(container: container)
        let tag = try heute()
        let zustandVorher = try await speicher.lesen()

        let neueKategorie = try testKategorie(name: "Import", revision: 50, tag: tag)
        let plan = ZusammenfuehrungsSchreibplan(
            kategorien: [neueKategorie], unterkategorien: [], haendler: [], zahlungsquellen: [], ausgaben: [],
            ausgabenLoeschen: [], grabsteine: [], grabsteineLoeschen: [], hoechsteGesehenRevision: 50
        )

        struct InjizierterTestFehler: Error, Equatable {}
        await speicher.setzeNaechstenTestFehlerBeimSpeichern(InjizierterTestFehler())

        let importSchreiber: any ImportSchreiber = speicher
        await #expect(throws: InjizierterTestFehler.self) {
            try await importSchreiber.zusammenfuehrenSchreiben(plan, heute: tag)
        }

        let kategorieRepository: any KategorieRepository = speicher
        #expect(try await kategorieRepository.finden(id: neueKategorie.metadaten.id) == nil)
        let zustandNachher = try await speicher.lesen()
        #expect(zustandNachher.lokalerZaehler == zustandVorher.lokalerZaehler)

        let frischerSpeicher = SwiftDataSpeicher(container: container)
        let frischesRepo: any KategorieRepository = frischerSpeicher
        #expect(try await frischesRepo.finden(id: neueKategorie.metadaten.id) == nil)
    }

    // MARK: - „Beide behalten"-Duplikate erhalten eine echte, lokal vergebene Änderungskennung (B-4)

    @Test(
        "Ein Duplikat aus kategorienDuplikate erhält beim Schreiben eine echte, lokal vergebene Änderungskennung, nicht die Platzhalter-Kennung von ImportKonfliktAnwendung"
    )
    func testDuplikatErhaeltEchteLokalVergebeneAenderungskennung() async throws {
        let speicher = try neuerSpeicher()
        let tag = try heute()
        let kategorieRepository: any KategorieRepository = speicher
        let eigeneGeraeteID = try await speicher.lesen().geraeteID

        // Ein bereits vorhandener lokaler Datensatz, damit der Installationszustand-Zähler vor dem
        // Duplikat bereits > 0 steht (realistischerer Ausgangszustand als ein komplett leerer Speicher).
        _ = try await kategorieRepository.speichern(
            Kategorie(metadaten: .neuAngelegt(heute: tag), name: "Bestehend", sortierung: 0), heute: tag
        )
        let zustandVorDuplikat = try await speicher.lesen()

        // `ImportKonfliktAnwendung.beideBehalten(...)` liefert bewusst nur eine Platzhalter-Kennung
        // (revision: 0, zufällige geraeteID) – exakt der Zustand, den `ImportOrchestrierung` in
        // `plan.kategorienDuplikate` einliefert.
        let eingehend = try testKategorie(name: "Import", revision: 9, geraeteID: UUID(), tag: tag)
        let duplikat = try ImportKonfliktAnwendung.beideBehalten(kategorie: eingehend, heute: tag)
        #expect(duplikat.metadaten.aenderungskennung.revision == 0)
        #expect(duplikat.metadaten.aenderungskennung.geraeteID != eigeneGeraeteID)

        let plan = ZusammenfuehrungsSchreibplan(
            kategorien: [], unterkategorien: [], haendler: [], zahlungsquellen: [], ausgaben: [],
            kategorienDuplikate: [duplikat],
            ausgabenLoeschen: [], grabsteine: [], grabsteineLoeschen: [], hoechsteGesehenRevision: 0
        )
        let importSchreiber: any ImportSchreiber = speicher
        try await importSchreiber.zusammenfuehrenSchreiben(plan, heute: tag)

        let persistiert = try #require(await kategorieRepository.finden(id: duplikat.metadaten.id))
        #expect(
            persistiert.metadaten.aenderungskennung.geraeteID == eigeneGeraeteID,
            "Das Duplikat muss die geraeteID dieser Installation tragen, nicht die Platzhalter-geraeteID."
        )
        #expect(
            persistiert.metadaten.aenderungskennung.revision > zustandVorDuplikat.lokalerZaehler,
            "Das Duplikat muss eine echte, lokal vergebene Revision oberhalb des bisherigen Zählers erhalten."
        )

        let zustandNachher = try await speicher.lesen()
        #expect(zustandNachher.lokalerZaehler == persistiert.metadaten.aenderungskennung.revision)
    }

    // MARK: - Zweimaliger Import derselben Datei konvergiert (Opus-Review-Befund B-5)

    private func aktuellerBestand(
        _ speicher: SwiftDataSpeicher,
        kategorieRepository: any KategorieRepository,
        unterkategorieRepository: any UnterkategorieRepository,
        haendlerRepository: any HaendlerRepository,
        zahlungsquelleRepository: any ZahlungsquelleRepository,
        ausgabeRepository: any AusgabeRepository,
        grabsteinRepository: any GrabsteinRepository
    ) async throws -> LokalerBestand {
        async let kategorien = kategorieRepository.alle(einschliesslichArchivierter: true)
        async let haendler = haendlerRepository.alle(einschliesslichArchivierter: true)
        async let zahlungsquellen = zahlungsquelleRepository.alle(einschliesslichArchivierter: true)
        async let aktive = ausgabeRepository.suchen(AusgabenFilter(nurPapierkorb: false))
        async let papierkorb = ausgabeRepository.suchen(AusgabenFilter(nurPapierkorb: true))
        async let grabsteine = grabsteinRepository.alle()

        let geladeneKategorien = try await kategorien
        var unterkategorien: [Unterkategorie] = []
        for kategorie in geladeneKategorien {
            unterkategorien +=
                try await unterkategorieRepository.fuerKategorie(
                    kategorie.metadaten.id, einschliesslichArchivierter: true
                )
        }

        return try await LokalerBestand(
            kategorien: geladeneKategorien, unterkategorien: unterkategorien, haendler: haendler,
            zahlungsquellen: zahlungsquellen, ausgaben: aktive + papierkorb, grabsteine: grabsteine
        )
    }

    @Test(
        "Ein zweiter Import derselben Datei ergibt für alle Datensätze unveraendert, keine Duplikate, lokalerZaehler unverändert"
    )
    func testZweimaligerImportDerselbenDateiKonvergiert() async throws {
        let speicher = try neuerSpeicher()
        let tag = try heute()
        let kategorieRepository: any KategorieRepository = speicher
        let unterkategorieRepository: any UnterkategorieRepository = speicher
        let haendlerRepository: any HaendlerRepository = speicher
        let zahlungsquelleRepository: any ZahlungsquelleRepository = speicher
        let ausgabeRepository: any AusgabeRepository = speicher
        let grabsteinRepository: any GrabsteinRepository = speicher
        let importSchreiber: any ImportSchreiber = speicher

        let datei = try vollstaendigeDatei(tag: tag)
        let leererBestand = LokalerBestand(
            kategorien: [], unterkategorien: [], haendler: [], zahlungsquellen: [], ausgaben: [], grabsteine: []
        )

        // Erster Import: leerer lokaler Bestand -> alles „neu".
        let orchestrierung1 = try ImportOrchestrierung(bestand: leererBestand, datei: datei)
        let plan1 = try orchestrierung1.schreibplanFuerZusammenfuehren(
            entscheidungen: KonfliktEntscheidungen(), heute: tag)
        try await importSchreiber.zusammenfuehrenSchreiben(plan1, heute: tag)

        let zustandNachErstemImport = try await speicher.lesen()
        let bestandNachErstemImport = try await aktuellerBestand(
            speicher, kategorieRepository: kategorieRepository, unterkategorieRepository: unterkategorieRepository,
            haendlerRepository: haendlerRepository, zahlungsquelleRepository: zahlungsquelleRepository,
            ausgabeRepository: ausgabeRepository, grabsteinRepository: grabsteinRepository
        )

        // Zweiter Import derselben Datei: der lokale Bestand entspricht jetzt exakt der Datei – jeder
        // Vergleich muss „unveraendert" ergeben, kein einziger Schreibvorgang.
        let orchestrierung2 = try ImportOrchestrierung(bestand: bestandNachErstemImport, datei: datei)
        let plan2 = try orchestrierung2.schreibplanFuerZusammenfuehren(
            entscheidungen: KonfliktEntscheidungen(), heute: tag)

        #expect(plan2.kategorien.isEmpty)
        #expect(plan2.unterkategorien.isEmpty)
        #expect(plan2.haendler.isEmpty)
        #expect(plan2.zahlungsquellen.isEmpty)
        #expect(plan2.ausgaben.isEmpty)
        #expect(plan2.kategorienDuplikate.isEmpty)
        #expect(plan2.unterkategorienDuplikate.isEmpty)
        #expect(plan2.haendlerDuplikate.isEmpty)
        #expect(plan2.zahlungsquellenDuplikate.isEmpty)
        #expect(plan2.ausgabenDuplikate.isEmpty)
        #expect(plan2.grabsteine.isEmpty)
        #expect(plan2.ausgabenLoeschen.isEmpty)
        #expect(plan2.grabsteineLoeschen.isEmpty)

        try await importSchreiber.zusammenfuehrenSchreiben(plan2, heute: tag)

        let zustandNachZweitemImport = try await speicher.lesen()
        #expect(
            zustandNachZweitemImport.lokalerZaehler == zustandNachErstemImport.lokalerZaehler,
            "Ein zweiter, identischer Import darf lokalerZaehler nicht weiter anheben."
        )

        let bestandNachZweitemImport = try await aktuellerBestand(
            speicher, kategorieRepository: kategorieRepository, unterkategorieRepository: unterkategorieRepository,
            haendlerRepository: haendlerRepository, zahlungsquelleRepository: zahlungsquelleRepository,
            ausgabeRepository: ausgabeRepository, grabsteinRepository: grabsteinRepository
        )
        #expect(bestandNachZweitemImport.kategorien == bestandNachErstemImport.kategorien)
        #expect(bestandNachZweitemImport.unterkategorien == bestandNachErstemImport.unterkategorien)
        #expect(bestandNachZweitemImport.haendler == bestandNachErstemImport.haendler)
        #expect(bestandNachZweitemImport.zahlungsquellen == bestandNachErstemImport.zahlungsquellen)
        #expect(bestandNachZweitemImport.ausgaben == bestandNachErstemImport.ausgaben)
        #expect(bestandNachZweitemImport.grabsteine == bestandNachErstemImport.grabsteine)
    }

    // MARK: - Referentiell abgelehnter Schreibplan erreicht ImportSchreiber nie

    @Test("Ein von ImportOrchestrierung referentiell abgelehnter Schreibplan löst keinen Schreibvorgang aus")
    func testReferentiellAbgelehnterSchreibplanErreichtImportSchreiberNie() async throws {
        let speicher = try neuerSpeicher()
        let tag = try heute()
        let aufrufeVorher = await speicher.anzahlSpeichernAufrufe

        let kategorie = try testKategorie(tag: tag)
        let fehlendeKategorie = UUID()
        let ausgabeMitHaengenderReferenz = try testAusgabe(datum: tag, kategorieID: fehlendeKategorie)

        let bestand = LokalerBestand(
            kategorien: [], unterkategorien: [], haendler: [], zahlungsquellen: [], ausgaben: [], grabsteine: []
        )
        let datei = SicherungsDatei(
            erstelltAm: tag, appVersion: "1.0", geraeteID: UUID(),
            kategorien: [kategorie], unterkategorien: [], haendler: [], zahlungsquellen: [],
            ausgaben: [ausgabeMitHaengenderReferenz], ausgabenGrabsteine: []
        )
        let orchestrierung = try ImportOrchestrierung(bestand: bestand, datei: datei)

        #expect(throws: (any Error).self) {
            try orchestrierung.schreibplanFuerZusammenfuehren(entscheidungen: KonfliktEntscheidungen(), heute: tag)
        }

        let aufrufeNachher = await speicher.anzahlSpeichernAufrufe
        #expect(aufrufeNachher == aufrufeVorher, "Ein abgelehnter Schreibplan darf keinen Speichervorgang auslösen.")
    }
}
