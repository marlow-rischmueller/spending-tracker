import AusgabenDomain
import Foundation
import SwiftData
import Testing

@testable import AusgabenPersistenz

/// P9.1 Schritt 3: Persistenzverträge rund um die neuen Händlerfelder (E-1, E-3).
///
/// Deckt T-12 bis T-15 der P9.1-Akzeptanzmatrix ab. Der Logo-Deskriptor wird hier ausschließlich als
/// **Wert** geprüft – Dateioperationen (`HaendlerLogoSpeicher`, E-9) gehören zu einem späteren
/// Arbeitspaket und sind hier ausdrücklich nicht Gegenstand.
@Suite("Händler – Standardkategorie und Logo-Deskriptor")
struct HaendlerStandardkategorieUndLogoPersistenzTests {
    private func heute() throws -> Kalendertag { try Kalendertag(jahr: 2026, monat: 9, tag: 3) }

    private func testLogo() -> HaendlerLogo {
        HaendlerLogo(format: "jpeg", kantenlaenge: 512, byteGroesse: 42_137, pruefsumme: "a1b2c3d4")
    }

    private func kategorie(name: String, tag: Kalendertag) throws -> Kategorie {
        try Kategorie(metadaten: try testMetadaten(tag: tag), name: name, sortierung: 0)
    }

    // MARK: - T-12: Deskriptor-Mapping hin und zurück

    @Test("T-12: Ein vollständiger Logo-Deskriptor überlebt Schreiben und Lesen unverändert")
    func testLogoDeskriptorRundlauf() async throws {
        let speicher = try neuerSpeicher()
        let repo: any HaendlerRepository = speicher
        let tag = try heute()

        let haendler = try Haendler(
            metadaten: try testMetadaten(tag: tag),
            anzeigename: "Edeka",
            logo: testLogo()
        )
        let gespeichert = try await repo.speichern(haendler, heute: tag)
        let gelesen = try #require(await repo.finden(id: gespeichert.metadaten.id))

        #expect(gelesen.logo == testLogo())
        #expect(gelesen.symbol == nil)
        #expect(gelesen.standardKategorieID == nil)
    }

    @Test("T-12: Ein Händler mit Symbol statt Logo liefert beim Lesen kein Logo")
    func testSymbolRundlauf() async throws {
        let speicher = try neuerSpeicher()
        let repo: any HaendlerRepository = speicher
        let tag = try heute()

        let haendler = try Haendler(
            metadaten: try testMetadaten(tag: tag),
            anzeigename: "Rewe",
            symbol: "storefront"
        )
        try await repo.speichern(haendler, heute: tag)
        let gelesen = try #require(await repo.finden(id: haendler.metadaten.id))

        #expect(gelesen.symbol == "storefront")
        #expect(gelesen.logo == nil)
    }

    /// Ein Logo zu entfernen muss **alle vier** Deskriptorfelder löschen – bliebe eines stehen, entstünde
    /// genau die Mischform, die `domaene(_:)` als Lesefehler meldet (T-13).
    @Test("T-12: Das Entfernen des Logos löscht alle vier Deskriptorfelder")
    func testLogoEntfernenLoeschtAlleFelder() async throws {
        let container = try AusgabenModelContainer.erzeugeInMemory()
        let speicher = SwiftDataSpeicher(container: container)
        let pruefkontext = ModelContext(container)
        let repo: any HaendlerRepository = speicher
        let tag = try heute()

        let mitLogo = try Haendler(metadaten: try testMetadaten(tag: tag), anzeigename: "Edeka", logo: testLogo())
        try await repo.speichern(mitLogo, heute: tag)

        let ohneLogo = try Haendler(metadaten: mitLogo.metadaten, anzeigename: "Edeka", logo: nil)
        try await repo.speichern(ohneLogo, heute: tag)

        let zeile = try #require(try pruefkontext.fetch(FetchDescriptor<SDHaendler>()).first)
        #expect(zeile.logoFormat == nil)
        #expect(zeile.logoKantenlaenge == nil)
        #expect(zeile.logoByteGroesse == nil)
        #expect(zeile.logoPruefsumme == nil)
        #expect(try await repo.finden(id: mitLogo.metadaten.id)?.logo == nil)
    }

    // MARK: - T-13: unvollständige Deskriptor-Kombination

    /// Eine Mischform kann über die Repository-Schreibpfade nicht entstehen (`schreibeFachfelder` setzt
    /// die vier Felder stets gemeinsam) – nur eine beschädigte Datenbank oder eine fehlerhafte künftige
    /// Migration führt dorthin. Hier über eine direkt erzeugte Zeile nachgebildet, analog zu
    /// `AusgabeMappingFehlerTests`.
    @Test(
        "T-13: Jede partielle Logo-Feldkombination wird als Lesefehler gemeldet, nicht still verworfen",
        arguments: [
            ("jpeg", nil, nil, nil),
            (nil, 512, nil, nil),
            (nil, nil, 42_137, nil),
            (nil, nil, nil, "a1b2c3d4"),
            ("jpeg", 512, 42_137, nil),
            ("jpeg", 512, nil, "a1b2c3d4"),
            ("jpeg", nil, 42_137, "a1b2c3d4"),
            (nil, 512, 42_137, "a1b2c3d4"),
        ] as [(String?, Int?, Int?, String?)]
    )
    func testUnvollstaendigerLogoDeskriptorWirdGemeldet(
        felder: (format: String?, kantenlaenge: Int?, byteGroesse: Int?, pruefsumme: String?)
    ) async throws {
        let container = try AusgabenModelContainer.erzeugeInMemory()
        let context = ModelContext(container)
        let tag = try heute().alsUTCDatum()
        let id = UUID()
        let zeile = SDHaendler(
            id: id,
            erstelltAm: tag,
            geaendertAm: tag,
            revision: 1,
            geraeteID: UUID(),
            anzeigename: "Edeka",
            standardKategorieID: nil,
            symbol: nil,
            logoFormat: felder.format,
            logoKantenlaenge: felder.kantenlaenge,
            logoByteGroesse: felder.byteGroesse,
            logoPruefsumme: felder.pruefsumme,
            archiviert: false
        )
        context.insert(zeile)
        try context.save()

        #expect(throws: HaendlerMappingFehler.unvollstaendigerLogoDeskriptor(haendlerID: id)) {
            try domaene(zeile)
        }
    }

    @Test("T-13: Alle vier Felder nil bedeutet schlicht: kein Logo")
    func testAlleFelderNilIstKeinLogo() async throws {
        let container = try AusgabenModelContainer.erzeugeInMemory()
        let context = ModelContext(container)
        let tag = try heute().alsUTCDatum()
        let zeile = SDHaendler(
            id: UUID(),
            erstelltAm: tag,
            geaendertAm: tag,
            revision: 1,
            geraeteID: UUID(),
            anzeigename: "Edeka",
            standardKategorieID: nil,
            symbol: nil,
            logoFormat: nil,
            logoKantenlaenge: nil,
            logoByteGroesse: nil,
            logoPruefsumme: nil,
            archiviert: false
        )
        context.insert(zeile)
        try context.save()

        #expect(try domaene(zeile).logo == nil)
    }

    // MARK: - T-14: Standardkategorie ist Vorbelegung, keine Bindung (I-1)

    @Test("T-14: Das Ändern der Händler-Standardkategorie lässt jede bestehende Ausgabe unverändert")
    func testStandardkategorieAendernLaesstAusgabenUnveraendert() async throws {
        let speicher = try neuerSpeicher()
        let kategorieRepo: any KategorieRepository = speicher
        let haendlerRepo: any HaendlerRepository = speicher
        let ausgabeRepo: any AusgabeRepository = speicher
        let erfassung: any AusgabeErfassung = speicher
        let tag = try heute()

        let lebensmittel = try await kategorieRepo.speichern(kategorie(name: "Lebensmittel", tag: tag), heute: tag)
        let freizeit = try await kategorieRepo.speichern(kategorie(name: "Freizeit", tag: tag), heute: tag)
        let haendler = try await haendlerRepo.speichern(
            Haendler(
                metadaten: try testMetadaten(tag: tag),
                anzeigename: "Edeka",
                standardKategorieID: lebensmittel.metadaten.id
            ),
            heute: tag
        )

        // Zwei Ausgaben: eine aktive und eine im Papierkorb, beide mit diesem Händler.
        for (betrag, geloescht) in [(1234, false), (999, true)] {
            let ausgabe = try Ausgabe(
                metadaten: try testMetadaten(tag: tag),
                betrag: try Geldbetrag(cent: Int64(betrag)),
                datum: tag,
                heute: tag,
                kategorieID: lebensmittel.metadaten.id,
                haendlerID: haendler.metadaten.id
            )
            let gespeichert = try await erfassung.speichern(ausgabe, neuerHaendler: nil, heute: tag)
            if geloescht {
                try await ausgabeRepo.speichern(gespeichert.geloescht(am: tag), heute: tag)
            }
        }

        let vorher = try await alleAusgabenSortiert(ausgabeRepo)
        #expect(vorher.count == 2)

        // Standardkategorie umsetzen – der eigentliche Prüfvorgang.
        try await haendlerRepo.speichern(
            Haendler(
                metadaten: haendler.metadaten,
                anzeigename: haendler.anzeigename,
                standardKategorieID: freizeit.metadaten.id
            ),
            heute: tag
        )

        let nachher = try await alleAusgabenSortiert(ausgabeRepo)
        // Vollwertvergleich inklusive Metadaten: Weder Kategoriezuordnung noch Revision einer
        // bestehenden Ausgabe darf sich verändert haben (I-1).
        #expect(nachher == vorher)
        #expect(try await haendlerRepo.finden(id: haendler.metadaten.id)?.standardKategorieID == freizeit.metadaten.id)
    }

    private func alleAusgabenSortiert(_ repo: any AusgabeRepository) async throws -> [Ausgabe] {
        let aktive = try await repo.suchen(AusgabenFilter(nurPapierkorb: false))
        let papierkorb = try await repo.suchen(AusgabenFilter(nurPapierkorb: true))
        return (aktive + papierkorb).sorted { $0.metadaten.id.uuidString < $1.metadaten.id.uuidString }
    }

    // MARK: - T-15: unbekannte Standardkategorie

    @Test("T-15: speichern lehnt eine unbekannte Standardkategorie ab")
    func testUnbekannteStandardkategorieAbgelehnt() async throws {
        let speicher = try neuerSpeicher()
        let repo: any HaendlerRepository = speicher
        let tag = try heute()

        let haendler = try Haendler(
            metadaten: try testMetadaten(tag: tag),
            anzeigename: "Edeka",
            standardKategorieID: UUID()
        )
        await #expect(throws: HaendlerSpeichernFehler.standardKategorieUnbekannt) {
            try await repo.speichern(haendler, heute: tag)
        }
        #expect(try await repo.finden(id: haendler.metadaten.id) == nil)
    }

    /// Die Ablehnung erfolgt vor jeder Kontextmutation – der Installationszustand darf davon unberührt
    /// bleiben, sonst hinterließe ein rein fachlicher Fehler eine Lücke in der Revisionsfolge.
    @Test("T-15: Eine abgelehnte Standardkategorie berührt den Installationszustand nicht")
    func testAblehnungBeruehrtInstallationszustandNicht() async throws {
        let speicher = try neuerSpeicher()
        let repo: any HaendlerRepository = speicher
        let tag = try heute()
        try await repo.speichern(Haendler(metadaten: try testMetadaten(tag: tag), anzeigename: "Rewe"), heute: tag)
        let zaehlerVorher = try await speicher.lesen().lokalerZaehler

        await #expect(throws: HaendlerSpeichernFehler.standardKategorieUnbekannt) {
            try await repo.speichern(
                Haendler(
                    metadaten: try testMetadaten(tag: tag),
                    anzeigename: "Edeka",
                    standardKategorieID: UUID()
                ),
                heute: tag
            )
        }
        #expect(try await speicher.lesen().lokalerZaehler == zaehlerVorher)
    }

    @Test("T-15: Eine vorhandene Standardkategorie wird angenommen – auch eine archivierte")
    func testVorhandeneStandardkategorieAngenommen() async throws {
        let speicher = try neuerSpeicher()
        let kategorieRepo: any KategorieRepository = speicher
        let haendlerRepo: any HaendlerRepository = speicher
        let tag = try heute()

        let angelegt = try await kategorieRepo.speichern(kategorie(name: "Lebensmittel", tag: tag), heute: tag)
        let archiviert = try await kategorieRepo.speichern(angelegt.archivieren(), heute: tag)

        let haendler = try Haendler(
            metadaten: try testMetadaten(tag: tag),
            anzeigename: "Edeka",
            standardKategorieID: archiviert.metadaten.id
        )
        try await haendlerRepo.speichern(haendler, heute: tag)
        // Archivieren macht den Händler lediglich schnellzugriffs-untauglich (I-2), es macht die
        // Zuordnung nicht ungültig (E-1).
        #expect(
            try await haendlerRepo.finden(id: haendler.metadaten.id)?.standardKategorieID
                == archiviert.metadaten.id)
    }

    /// E-1: „Eine als Standardkategorie referenzierte Kategorie ist nicht löschbar" – dieselbe Regel wie
    /// für Ausgaben- und Unterkategorieverweise.
    @Test("Eine als Standardkategorie referenzierte Kategorie lässt sich nicht löschen")
    func testReferenzierteKategorieNichtLoeschbar() async throws {
        let speicher = try neuerSpeicher()
        let kategorieRepo: any KategorieRepository = speicher
        let haendlerRepo: any HaendlerRepository = speicher
        let tag = try heute()

        let lebensmittel = try await kategorieRepo.speichern(kategorie(name: "Lebensmittel", tag: tag), heute: tag)
        let haendler = try await haendlerRepo.speichern(
            Haendler(
                metadaten: try testMetadaten(tag: tag),
                anzeigename: "Edeka",
                standardKategorieID: lebensmittel.metadaten.id
            ),
            heute: tag
        )

        await #expect(throws: StammdatenLoeschFehler.nochReferenziert) {
            try await kategorieRepo.loeschen(kategorieID: lebensmittel.metadaten.id)
        }
        #expect(try await kategorieRepo.finden(id: lebensmittel.metadaten.id) != nil)

        // Nach dem Lösen des Verweises ist sie löschbar.
        try await haendlerRepo.speichern(
            Haendler(metadaten: haendler.metadaten, anzeigename: haendler.anzeigename, standardKategorieID: nil),
            heute: tag
        )
        try await kategorieRepo.loeschen(kategorieID: lebensmittel.metadaten.id)
        #expect(try await kategorieRepo.finden(id: lebensmittel.metadaten.id) == nil)
    }

    // MARK: - B-7: zweite Fehlerklasse beim Lesen einer beschädigten Zeile

    /// Neben der Mischform (T-13) kann `domaene(_:)` seit P9.1 auch `HaendlerFehler.symbolUndLogoGleichzeitig`
    /// werfen – wenn eine Zeile ein Symbol **und** einen vollständigen Deskriptor trägt (I-4). Über die
    /// Repository-Schreibpfade unerreichbar (der validierende Initialisierer verhindert es), aber eine
    /// beschädigte oder fehlerhaft migrierte Zeile kommt dorthin. Wie bei der Mischform macht ein
    /// einziger solcher Datensatz den gesamten `alle(...)`-Aufruf unbrauchbar – deshalb geprüft.
    @Test("B-7: Eine Zeile mit Symbol UND vollständigem Logo-Deskriptor wird als Lesefehler gemeldet")
    func testSymbolUndVollstaendigerDeskriptorWirdGemeldet() async throws {
        let container = try AusgabenModelContainer.erzeugeInMemory()
        let context = ModelContext(container)
        let tag = try heute().alsUTCDatum()
        let zeile = SDHaendler(
            id: UUID(),
            erstelltAm: tag,
            geaendertAm: tag,
            revision: 1,
            geraeteID: UUID(),
            anzeigename: "Edeka",
            standardKategorieID: nil,
            symbol: "storefront",
            logoFormat: "jpeg",
            logoKantenlaenge: 512,
            logoByteGroesse: 42_137,
            logoPruefsumme: "a1b2c3d4",
            archiviert: false
        )
        context.insert(zeile)
        try context.save()

        #expect(throws: HaendlerFehler.symbolUndLogoGleichzeitig) {
            try domaene(zeile)
        }
    }

    // MARK: - B-6: zweiter Schreibpfad (AusgabeErfassung)

    /// `AusgabeErfassung.speichern(_:neuerHaendler:heute:)` ist der zweite Weg, auf dem eine
    /// `SDHaendler`-Zeile entsteht. Ohne dieselbe E-1-Prüfung wäre die Zusicherung über diesen Pfad
    /// umgehbar – relevant ab E-2, wo der neu angelegte Händler die Formularkategorie übernimmt.
    @Test("B-6: Erfassung mit unbekannter Standardkategorie hinterlässt weder Ausgabe noch Händler")
    func testErfassungLehntUnbekannteStandardkategorieAb() async throws {
        let speicher = try neuerSpeicher()
        let kategorieRepo: any KategorieRepository = speicher
        let haendlerRepo: any HaendlerRepository = speicher
        let ausgabeRepo: any AusgabeRepository = speicher
        let erfassung: any AusgabeErfassung = speicher
        let tag = try heute()

        let kategorie = try await kategorieRepo.speichern(kategorie(name: "Lebensmittel", tag: tag), heute: tag)
        let zaehlerVorher = try await speicher.lesen().lokalerZaehler

        let neuerHaendler = try Haendler(
            metadaten: try testMetadaten(tag: tag),
            anzeigename: "Edeka",
            standardKategorieID: UUID()
        )
        let ausgabe = try Ausgabe(
            metadaten: try testMetadaten(tag: tag),
            betrag: try Geldbetrag(cent: 1234),
            datum: tag,
            heute: tag,
            kategorieID: kategorie.metadaten.id,
            haendlerID: neuerHaendler.metadaten.id
        )

        await #expect(throws: HaendlerSpeichernFehler.standardKategorieUnbekannt) {
            try await erfassung.speichern(ausgabe, neuerHaendler: neuerHaendler, heute: tag)
        }

        #expect(try await ausgabeRepo.finden(id: ausgabe.metadaten.id) == nil, "Keine neue Ausgabe.")
        #expect(try await haendlerRepo.finden(id: neuerHaendler.metadaten.id) == nil, "Kein neuer Händler.")
        #expect(try await ausgabeRepo.suchen(AusgabenFilter(nurPapierkorb: false)).isEmpty)
        #expect(
            try await speicher.lesen().lokalerZaehler == zaehlerVorher,
            "Die Prüfung liegt vor jeder Metadatenvergabe – der Zähler darf nicht fortgeschrieben werden."
        )
    }

    @Test("B-6: Erfassung mit vorhandener Standardkategorie speichert Händler und Ausgabe gemeinsam")
    func testErfassungMitVorhandenerStandardkategorie() async throws {
        let speicher = try neuerSpeicher()
        let kategorieRepo: any KategorieRepository = speicher
        let haendlerRepo: any HaendlerRepository = speicher
        let ausgabeRepo: any AusgabeRepository = speicher
        let erfassung: any AusgabeErfassung = speicher
        let tag = try heute()

        let kategorie = try await kategorieRepo.speichern(kategorie(name: "Lebensmittel", tag: tag), heute: tag)
        let neuerHaendler = try Haendler(
            metadaten: try testMetadaten(tag: tag),
            anzeigename: "Edeka",
            standardKategorieID: kategorie.metadaten.id
        )
        let ausgabe = try Ausgabe(
            metadaten: try testMetadaten(tag: tag),
            betrag: try Geldbetrag(cent: 1234),
            datum: tag,
            heute: tag,
            kategorieID: kategorie.metadaten.id,
            haendlerID: neuerHaendler.metadaten.id
        )
        try await erfassung.speichern(ausgabe, neuerHaendler: neuerHaendler, heute: tag)

        #expect(
            try await haendlerRepo.finden(id: neuerHaendler.metadaten.id)?.standardKategorieID
                == kategorie.metadaten.id)
        #expect(try await ausgabeRepo.finden(id: ausgabe.metadaten.id) != nil)
    }

    @Test("B-6: Erfassung ohne Standardkategorie bleibt unverändert möglich")
    func testErfassungOhneStandardkategorieUnveraendert() async throws {
        let speicher = try neuerSpeicher()
        let kategorieRepo: any KategorieRepository = speicher
        let haendlerRepo: any HaendlerRepository = speicher
        let erfassung: any AusgabeErfassung = speicher
        let tag = try heute()

        let kategorie = try await kategorieRepo.speichern(kategorie(name: "Lebensmittel", tag: tag), heute: tag)
        let neuerHaendler = try Haendler(metadaten: try testMetadaten(tag: tag), anzeigename: "Edeka")
        let ausgabe = try Ausgabe(
            metadaten: try testMetadaten(tag: tag),
            betrag: try Geldbetrag(cent: 500),
            datum: tag,
            heute: tag,
            kategorieID: kategorie.metadaten.id,
            haendlerID: neuerHaendler.metadaten.id
        )
        try await erfassung.speichern(ausgabe, neuerHaendler: neuerHaendler, heute: tag)
        #expect(try await haendlerRepo.finden(id: neuerHaendler.metadaten.id)?.standardKategorieID == nil)
    }
}
