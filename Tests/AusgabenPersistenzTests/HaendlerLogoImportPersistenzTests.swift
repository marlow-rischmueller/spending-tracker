import AusgabenDomain
import Foundation
import Testing

@testable import AusgabenPersistenz

/// P9.1 Schritt 8: der Vier-Phasen-Ablauf für Händlerlogos gegen **echte** Datenbank und **echtes**
/// Dateisystem (E-9, I-9, I-10; **T-23**, **T-24**, **T-24a**, **T-24b**, **T-32**).
///
/// Jeder Fall prüft vier Dinge getrennt: den Dateisystemzustand, den Datenbankzustand, den Bericht
/// und – wo es um Reparatur geht – die tatsächliche Wirkung eines erneuten Imports. Kein Test leitet
/// Ende-zu-Ende-Sicherheit daraus ab, dass dieselbe interne Funktion zweimal aufgerufen wurde: Der
/// Import läuft stets über den echten `ImportSchreiber` und den echten `HaendlerLogoSpeicher`.
@Suite("Händlerlogos – Import und Sicherung")
struct HaendlerLogoImportPersistenzTests {

    // MARK: - Umgebung

    /// Eine vollständige, isolierte Installation: eigene Datenbank, eigenes Logo-Basisverzeichnis.
    private struct Installation {
        let speicher: SwiftDataSpeicher
        let logos: DateibasierterHaendlerLogoSpeicher
        let basis: URL

        var liveVerzeichnis: URL {
            basis.appendingPathComponent(DateibasierterHaendlerLogoSpeicher.liveVerzeichnisname)
        }
        var vorherigVerzeichnis: URL {
            basis.appendingPathComponent(DateibasierterHaendlerLogoSpeicher.vorherigVerzeichnisname)
        }
        var eingehendVerzeichnis: URL {
            basis.appendingPathComponent(DateibasierterHaendlerLogoSpeicher.eingehendVerzeichnisname)
        }
        func liveURL(_ id: UUID) -> URL { liveVerzeichnis.appendingPathComponent("\(id.uuidString).jpg") }
        func vorherigURL(_ id: UUID) -> URL { vorherigVerzeichnis.appendingPathComponent("\(id.uuidString).jpg") }
    }

    private func neueInstallation() throws -> Installation {
        let basis = FileManager.default.temporaryDirectory
            .appendingPathComponent("logoimport-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: basis, withIntermediateDirectories: true)
        return Installation(
            speicher: try neuerSpeicher(),
            logos: try DateibasierterHaendlerLogoSpeicher(basisverzeichnis: basis),
            basis: basis
        )
    }

    private func heute() throws -> Kalendertag { try testTag(2026, 9, 4) }

    private func bytes(_ fuellwert: UInt8, _ anzahl: Int = 2_048) -> Data {
        Data(repeating: fuellwert, count: anzahl)
    }

    private func existiert(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }

    private func schreibschutz(_ verzeichnis: URL, aktiv: Bool) throws {
        try FileManager.default.setAttributes(
            [.posixPermissions: aktiv ? 0o555 : 0o755], ofItemAtPath: verzeichnis.path)
    }

    /// Legt einen Händler mit echter Logodatei an: erst die Datei, dann der daraus abgeleitete
    /// Deskriptor – dieselbe Reihenfolge wie die Oberfläche.
    @discardableResult
    private func haendlerMitLogo(
        in installation: Installation,
        id: UUID = UUID(),
        name: String,
        daten: Data,
        standardKategorieID: UUID? = nil,
        revision: Int64 = 1,
        geraeteID: UUID = UUID()
    ) async throws -> Haendler {
        let deskriptor = try await installation.logos.schreiben(haendlerID: id, daten: daten, kantenlaenge: 512)
        let repo: any HaendlerRepository = installation.speicher
        return try await repo.speichern(
            try Haendler(
                metadaten: try testFassungMetadaten(
                    id: id, revision: revision, geraeteID: geraeteID, tag: try heute()),
                anzeigename: name,
                standardKategorieID: standardKategorieID,
                logo: deskriptor
            ),
            heute: try heute()
        )
    }

    private func exportieren(_ installation: Installation) async throws -> ExportErgebnis {
        try await ExportErzeugung().erzeugen(
            kategorieRepository: installation.speicher,
            unterkategorieRepository: installation.speicher,
            haendlerRepository: installation.speicher,
            zahlungsquelleRepository: installation.speicher,
            ausgabeRepository: installation.speicher,
            grabsteinRepository: installation.speicher,
            installationszustandSpeicher: installation.speicher,
            haendlerLogoSpeicher: installation.logos,
            appVersion: "1.0",
            heute: try heute()
        )
    }

    /// Führt einen vollständigen Import einschließlich der vier Logo-Phasen aus – über den echten
    /// `ImportSchreiber`, nicht über eine Attrappe.
    @discardableResult
    private func importieren(
        _ datei: SicherungsDatei,
        in ziel: Installation,
        modus: HaendlerLogoImportAblauf.Modus,
        datenbankFehler: (any Error)? = nil
    ) async throws -> HaendlerLogoImportAblauf.Bericht {
        try await HaendlerLogoImportAblauf().ausfuehren(
            modus: modus,
            logos: datei.haendlerLogos,
            bekannteHaendlerIDs: Set(datei.haendler.map(\.metadaten.id)),
            logoSpeicher: ziel.logos,
            datenbankSchreiben: {
                if let datenbankFehler { throw datenbankFehler }
                let schreiber: any ImportSchreiber = ziel.speicher
                switch modus {
                case .vollstaendigWiederherstellen:
                    try await schreiber.vollstaendigWiederherstellen(datei, heute: try heute())
                case .zusammenfuehren:
                    let bestand = try await lokalerBestand(ziel)
                    let orchestrierung = try ImportOrchestrierung(bestand: bestand, datei: datei)
                    let plan = try orchestrierung.schreibplanFuerZusammenfuehren(
                        entscheidungen: KonfliktEntscheidungen(), heute: try heute())
                    try await schreiber.zusammenfuehrenSchreiben(plan, heute: try heute())
                }
            },
            endbestandHaendler: {
                let repo: any HaendlerRepository = ziel.speicher
                return try await repo.alle(einschliesslichArchivierter: true)
            }
        )
    }

    private func lokalerBestand(_ installation: Installation) async throws -> LokalerBestand {
        let kategorien: any KategorieRepository = installation.speicher
        let haendler: any HaendlerRepository = installation.speicher
        let zahlungsquellen: any ZahlungsquelleRepository = installation.speicher
        let ausgaben: any AusgabeRepository = installation.speicher
        let grabsteine: any GrabsteinRepository = installation.speicher
        return LokalerBestand(
            kategorien: try await kategorien.alle(einschliesslichArchivierter: true),
            unterkategorien: [],
            haendler: try await haendler.alle(einschliesslichArchivierter: true),
            zahlungsquellen: try await zahlungsquellen.alle(einschliesslichArchivierter: true),
            ausgaben: try await ausgaben.suchen(AusgabenFilter(nurPapierkorb: false))
                + (try await ausgaben.suchen(AusgabenFilter(nurPapierkorb: true))),
            grabsteine: try await grabsteine.alle()
        )
    }

    private func gelesenerHaendler(_ installation: Installation, _ id: UUID) async throws -> Haendler {
        let repo: any HaendlerRepository = installation.speicher
        return try #require(await repo.finden(id: id))
    }

    private enum TestFehler: Error { case datenbankAbbruch }

    // MARK: - T-23: Vollständiger Rundlauf in eine leere Installation

    @Test("T-23: Export/Wiederherstellung rekonstruieren Kategorie, Standardkategorie, Symbol und Logodatei bitgleich")
    func testVollstaendigerRundlauf() async throws {
        let quelle = try neueInstallation()
        let ziel = try neueInstallation()
        let logodaten = bytes(0xA1, 4_096)

        // I-9/B-2: Ein echter Rundlauf mit Kategorie und einem Händler, dessen `standardKategorieID`
        // auf diese Kategorie zeigt – ein Test ohne eine tatsächlich referenzierte Kategorie hätte
        // eine falsch (z. B. auf `nil` statt der ursprünglichen ID) wiederhergestellte
        // Standardkategorie nicht aufgedeckt.
        let kategorieRepo: any KategorieRepository = quelle.speicher
        let lebensmittelMetadaten = try testFassungMetadaten(revision: 1, geraeteID: UUID(), tag: try heute())
        let lebensmittel = try await kategorieRepo.speichern(
            Kategorie(metadaten: lebensmittelMetadaten, name: "Lebensmittel", sortierung: 0),
            heute: try heute()
        )
        let mitLogo = try await haendlerMitLogo(
            in: quelle, name: "Edeka", daten: logodaten, standardKategorieID: lebensmittel.metadaten.id)
        let repo: any HaendlerRepository = quelle.speicher
        let mitSymbol = try await repo.speichern(
            try Haendler(
                metadaten: try testFassungMetadaten(revision: 1, geraeteID: UUID(), tag: try heute()),
                anzeigename: "Rewe",
                symbol: "cart"
            ),
            heute: try heute()
        )

        let export = try await exportieren(quelle)
        #expect(export.logosVollstaendig)
        #expect(export.datei.formatVersion == 2)
        #expect(export.datei.haendlerLogos.count == 1)

        // Über echtes JSON, wie ein tatsächlicher Import.
        let gelesen = try JSONDecoder().decode(
            SicherungsDatei.self, from: try JSONEncoder().encode(export.datei))
        let bericht = try await importieren(gelesen, in: ziel, modus: .vollstaendigWiederherstellen)

        #expect(bericht.istVollstaendig)
        #expect(bericht.uebernommen == 1)

        let zielKategorieRepo: any KategorieRepository = ziel.speicher
        let zielKategorie = try #require(await zielKategorieRepo.finden(id: lebensmittel.metadaten.id))
        #expect(zielKategorie.name == "Lebensmittel")

        let zielHaendler = try await gelesenerHaendler(ziel, mitLogo.metadaten.id)
        #expect(zielHaendler.standardKategorieID == lebensmittel.metadaten.id)
        #expect(zielHaendler.logo == mitLogo.logo)
        #expect(try Data(contentsOf: ziel.liveURL(mitLogo.metadaten.id)) == logodaten)
        let zielDeskriptor = try #require(zielHaendler.logo)
        #expect(await ziel.logos.befund(haendlerID: mitLogo.metadaten.id, deskriptor: zielDeskriptor) == .gueltig)

        let zielSymbolHaendler = try await gelesenerHaendler(ziel, mitSymbol.metadaten.id)
        #expect(zielSymbolHaendler.symbol == "cart")
        #expect(zielSymbolHaendler.logo == nil)
        #expect(!existiert(ziel.liveURL(mitSymbol.metadaten.id)))
    }

    @Test("Eine Sicherung ohne Logos bleibt gültig und erzeugt keine Dateien")
    func testRundlaufOhneLogos() async throws {
        let quelle = try neueInstallation()
        let ziel = try neueInstallation()
        let repo: any HaendlerRepository = quelle.speicher
        try await repo.speichern(
            try Haendler(
                metadaten: try testFassungMetadaten(revision: 1, geraeteID: UUID(), tag: try heute()),
                anzeigename: "Kiosk"
            ),
            heute: try heute()
        )

        let export = try await exportieren(quelle)
        #expect(export.datei.haendlerLogos.isEmpty)

        let bericht = try await importieren(export.datei, in: ziel, modus: .vollstaendigWiederherstellen)

        #expect(bericht.istVollstaendig)
        #expect(bericht.uebernommen == 0)
        #expect(try await ziel.logos.vorhandeneLiveDateien().isEmpty)
    }

    // MARK: - T-24: Teilfehler

    @Test("T-24: Ein nicht schreibbares Logoverzeichnis lässt den Datenbestand vollständig und meldet jeden Händler")
    func testNichtSchreibbaresLogoverzeichnis() async throws {
        let quelle = try neueInstallation()
        let ziel = try neueInstallation()
        let ersterHaendler = try await haendlerMitLogo(in: quelle, name: "Edeka", daten: bytes(0xB1))
        let zweiterHaendler = try await haendlerMitLogo(in: quelle, name: "Rewe", daten: bytes(0xB2))
        let export = try await exportieren(quelle)

        try schreibschutz(ziel.basis, aktiv: true)
        defer { try? schreibschutz(ziel.basis, aktiv: false) }

        let bericht = try await importieren(export.datei, in: ziel, modus: .vollstaendigWiederherstellen)

        // Der Finanzbestand ist vollständig da – ein Bildproblem rollt ihn nicht zurück.
        let repo: any HaendlerRepository = ziel.speicher
        let importiert = try await repo.alle(einschliesslichArchivierter: true)
        #expect(importiert.count == 2)
        #expect(importiert.allSatisfy { $0.logo != nil })

        // **Alle** betroffenen Händler werden gemeldet, nicht nur der erste.
        #expect(!bericht.istVollstaendig)
        let gemeldeteIDs = Set(bericht.alleFehler.map(\.haendlerID))
        #expect(gemeldeteIDs.contains(ersterHaendler.metadaten.id))
        #expect(gemeldeteIDs.contains(zweiterHaendler.metadaten.id))
        #expect(Set(bericht.luecken.map(\.haendlerID)) == gemeldeteIDs)
    }

    @Test("T-24: Ein beschädigter Eintrag wird gemeldet, während die übrigen Logos live werden")
    func testEinzelnerBeschaedigterEintrag() async throws {
        let quelle = try neueInstallation()
        let ziel = try neueInstallation()
        let gut = try await haendlerMitLogo(in: quelle, name: "Edeka", daten: bytes(0xC1))
        let kaputt = try await haendlerMitLogo(in: quelle, name: "Rewe", daten: bytes(0xC2))
        // Das Ziel hat bereits einen älteren Bestand – er darf nicht einfach verschwinden.
        try await ziel.logos.schreiben(haendlerID: gut.metadaten.id, daten: bytes(0x0F), kantenlaenge: 512)

        var export = try await exportieren(quelle)
        let beschaedigt = try beschaedigeBase64(export.datei, fuerHaendler: kaputt.metadaten.id)
        export = ExportErgebnis(datei: beschaedigt, logoFehler: [])

        let bericht = try await importieren(export.datei, in: ziel, modus: .vollstaendigWiederherstellen)

        #expect(!bericht.istVollstaendig)
        #expect(bericht.uebernommen == 1)
        #expect(try Data(contentsOf: ziel.liveURL(gut.metadaten.id)) == bytes(0xC1))
        #expect(
            bericht.bereitstellungsFehler
                == [LogoDateiFehler(haendlerID: kaputt.metadaten.id, art: .ungueltigeDaten)]
        )
        #expect(bericht.luecken == [LogoDateiFehler(haendlerID: kaputt.metadaten.id, art: .dateiFehlt)])

        // `.vorherig/` bleibt erhalten, solange der Abgleich Fehler meldet – der einzige Rückweg zum
        // vorherigen Bildbestand.
        #expect(bericht.rueckstellbestandErhalten)
        #expect(try Data(contentsOf: ziel.vorherigURL(gut.metadaten.id)) == bytes(0x0F))
    }

    @Test("Bei vollständigem Erfolg wird der zurückgestellte Bestand entfernt")
    func testRueckstellbestandWirdNurBeiErfolgEntfernt() async throws {
        let quelle = try neueInstallation()
        let ziel = try neueInstallation()
        let haendler = try await haendlerMitLogo(in: quelle, name: "Edeka", daten: bytes(0xD1))
        try await ziel.logos.schreiben(haendlerID: haendler.metadaten.id, daten: bytes(0x0E), kantenlaenge: 512)
        let export = try await exportieren(quelle)

        let bericht = try await importieren(export.datei, in: ziel, modus: .vollstaendigWiederherstellen)

        #expect(bericht.istVollstaendig)
        #expect(!bericht.rueckstellbestandErhalten)
        #expect(!existiert(ziel.vorherigVerzeichnis))
        #expect(try Data(contentsOf: ziel.liveURL(haendler.metadaten.id)) == bytes(0xD1))
    }

    // MARK: - T-24a: Reparatur durch erneuten Import

    @Test("T-24a: Ein erneuter Import derselben Sicherung repariert jeden erzwungenen Teilfehler")
    func testErneuterImportRepariert() async throws {
        let quelle = try neueInstallation()
        let ziel = try neueInstallation()
        let ersterHaendler = try await haendlerMitLogo(in: quelle, name: "Edeka", daten: bytes(0xE1))
        let zweiterHaendler = try await haendlerMitLogo(in: quelle, name: "Rewe", daten: bytes(0xE2))
        let export = try await exportieren(quelle)

        try schreibschutz(ziel.basis, aktiv: true)
        let ersterBericht = try await importieren(export.datei, in: ziel, modus: .vollstaendigWiederherstellen)
        #expect(!ersterBericht.istVollstaendig)
        try schreibschutz(ziel.basis, aktiv: false)

        let zweiterBericht = try await importieren(export.datei, in: ziel, modus: .vollstaendigWiederherstellen)

        #expect(zweiterBericht.istVollstaendig)
        #expect(zweiterBericht.uebernommen == 2)
        #expect(try Data(contentsOf: ziel.liveURL(ersterHaendler.metadaten.id)) == bytes(0xE1))
        #expect(try Data(contentsOf: ziel.liveURL(zweiterHaendler.metadaten.id)) == bytes(0xE2))
    }

    @Test("T-24a: Ein erneuter Import stellt eine gelöschte und eine beschädigte Live-Datei wieder her")
    func testErneuterImportRepariertFehlendeUndBeschaedigteDatei() async throws {
        let quelle = try neueInstallation()
        let ziel = try neueInstallation()
        let geloescht = try await haendlerMitLogo(in: quelle, name: "Edeka", daten: bytes(0xF1))
        let beschaedigt = try await haendlerMitLogo(in: quelle, name: "Rewe", daten: bytes(0xF2))
        let export = try await exportieren(quelle)
        try await importieren(export.datei, in: ziel, modus: .vollstaendigWiederherstellen)

        try FileManager.default.removeItem(at: ziel.liveURL(geloescht.metadaten.id))
        // Gleiche Länge, anderer Inhalt: Nur die Prüfsumme erkennt das.
        try bytes(0x00).write(to: ziel.liveURL(beschaedigt.metadaten.id))
        let zwischenHaendler = try await gelesenerHaendler(ziel, beschaedigt.metadaten.id)
        #expect(
            await ziel.logos.befund(
                haendlerID: beschaedigt.metadaten.id, deskriptor: try #require(zwischenHaendler.logo))
                == .pruefsummeAbweichend
        )

        let bericht = try await importieren(export.datei, in: ziel, modus: .vollstaendigWiederherstellen)

        #expect(bericht.istVollstaendig)
        #expect(try Data(contentsOf: ziel.liveURL(geloescht.metadaten.id)) == bytes(0xF1))
        #expect(try Data(contentsOf: ziel.liveURL(beschaedigt.metadaten.id)) == bytes(0xF2))
    }

    // MARK: - T-24b: Abbruch vor dem Datenbank-Commit

    @Test("T-24b: Ein Fehler beim Datenbankschreiben lässt Deskriptoren und Live-Dateien exakt unverändert")
    func testAbbruchVorDemCommit() async throws {
        let quelle = try neueInstallation()
        let ziel = try neueInstallation()
        try await haendlerMitLogo(in: quelle, name: "Edeka", daten: bytes(0x21))
        let export = try await exportieren(quelle)

        // Das Ziel hat einen eigenen, unabhängigen Bestand.
        let bestandsHaendler = try await haendlerMitLogo(in: ziel, name: "Lidl", daten: bytes(0x22))
        let deskriptorVorher = bestandsHaendler.logo

        await #expect(throws: TestFehler.datenbankAbbruch) {
            _ = try await importieren(
                export.datei, in: ziel, modus: .vollstaendigWiederherstellen,
                datenbankFehler: TestFehler.datenbankAbbruch)
        }

        // Datenbank unverändert.
        let repo: any HaendlerRepository = ziel.speicher
        let danach = try await repo.alle(einschliesslichArchivierter: true)
        #expect(danach.count == 1)
        #expect(danach.first?.metadaten.id == bestandsHaendler.metadaten.id)
        #expect(danach.first?.logo == deskriptorVorher)

        // Live-Dateien unverändert, `.eingehend/` verworfen, kein Rückstellbestand angelegt.
        #expect(try Data(contentsOf: ziel.liveURL(bestandsHaendler.metadaten.id)) == bytes(0x22))
        #expect(try await ziel.logos.vorhandeneLiveDateien() == [bestandsHaendler.metadaten.id])
        #expect(!existiert(ziel.eingehendVerzeichnis))
        #expect(!existiert(ziel.vorherigVerzeichnis))
    }

    // MARK: - T-32: Merge, Gewinner und Verlierer

    /// Baut eine Sicherungsdatei, in der genau ein Händler eine gewählte Revision trägt – gegenüber
    /// der lokalen Fassung höher oder niedriger.
    ///
    /// Nötig, weil `HaendlerRepository.speichern(...)` die Änderungskennung selbst vergibt (ADR-009
    /// §4.3): Eine im Test vorgegebene Revision überlebt das Speichern nicht. Die `geraeteID` bleibt
    /// dieselbe wie lokal, damit `vorrang(lokal:eingehend:)` ausschließlich über die Revision
    /// entscheidet und kein Konflikt entsteht, der eine Entscheidung verlangte.
    private func mitHaendlerRevision(
        _ datei: SicherungsDatei,
        haendlerID: UUID,
        revision: Int64,
        geraeteID: UUID
    ) throws -> SicherungsDatei {
        let haendler = try datei.haendler.map { fassung -> Haendler in
            guard fassung.metadaten.id == haendlerID else { return fassung }
            return try Haendler(
                metadaten: try EntitaetsMetadaten(
                    id: fassung.metadaten.id,
                    erstelltAm: fassung.metadaten.erstelltAm,
                    geaendertAm: fassung.metadaten.geaendertAm,
                    aenderungskennung: Aenderungskennung(revision: revision, geraeteID: geraeteID)
                ),
                anzeigename: fassung.anzeigename,
                standardKategorieID: fassung.standardKategorieID,
                symbol: fassung.symbol,
                logo: fassung.logo,
                archiviert: fassung.archiviert
            )
        }
        return SicherungsDatei(
            formatVersion: datei.formatVersion,
            erstelltAm: datei.erstelltAm,
            appVersion: datei.appVersion,
            geraeteID: datei.geraeteID,
            kategorien: datei.kategorien,
            unterkategorien: datei.unterkategorien,
            haendler: haendler,
            zahlungsquellen: datei.zahlungsquellen,
            ausgaben: datei.ausgaben,
            ausgabenGrabsteine: datei.ausgabenGrabsteine,
            haendlerLogos: datei.haendlerLogos
        )
    }

    @Test("T-32: Gewinnt die eingehende Händlerfassung, wird ihre Logodatei live")
    func testMergeEingehenderGewinner() async throws {
        let ziel = try neueInstallation()
        let quelle = try neueInstallation()
        let haendlerID = UUID()
        try await haendlerMitLogo(in: ziel, id: haendlerID, name: "Edeka", daten: bytes(0x41))
        try await haendlerMitLogo(in: quelle, id: haendlerID, name: "Edeka", daten: bytes(0x42))
        let lokal = try await gelesenerHaendler(ziel, haendlerID)

        let export = try await exportieren(quelle)
        let datei = try mitHaendlerRevision(
            export.datei,
            haendlerID: haendlerID,
            revision: lokal.metadaten.aenderungskennung.revision + 5,
            geraeteID: lokal.metadaten.aenderungskennung.geraeteID
        )

        let bericht = try await importieren(datei, in: ziel, modus: .zusammenfuehren)

        #expect(bericht.istVollstaendig)
        #expect(bericht.uebernommen == 1)
        let danach = try await gelesenerHaendler(ziel, haendlerID)
        #expect(danach.metadaten.aenderungskennung.revision == lokal.metadaten.aenderungskennung.revision + 5)
        #expect(danach.logo?.pruefsumme == HaendlerLogo.pruefsumme(fuer: bytes(0x42)))
        #expect(try Data(contentsOf: ziel.liveURL(haendlerID)) == bytes(0x42))
        #expect(await ziel.logos.befund(haendlerID: haendlerID, deskriptor: try #require(danach.logo)) == .gueltig)
    }

    @Test("T-32: Gewinnt die lokale Fassung, bleibt ihre Datei unangetastet und die eingehende hinterlässt keine Spur")
    func testMergeLokalerGewinner() async throws {
        let ziel = try neueInstallation()
        let quelle = try neueInstallation()
        let haendlerID = UUID()
        try await haendlerMitLogo(in: ziel, id: haendlerID, name: "Edeka", daten: bytes(0x51))
        try await haendlerMitLogo(in: quelle, id: haendlerID, name: "Edeka", daten: bytes(0x52))
        let lokal = try await gelesenerHaendler(ziel, haendlerID)

        let export = try await exportieren(quelle)
        let datei = try mitHaendlerRevision(
            export.datei,
            haendlerID: haendlerID,
            revision: lokal.metadaten.aenderungskennung.revision - 1,
            geraeteID: lokal.metadaten.aenderungskennung.geraeteID
        )

        let bericht = try await importieren(datei, in: ziel, modus: .zusammenfuehren)

        #expect(bericht.istVollstaendig)
        #expect(bericht.uebernommen == 0)
        let danach = try await gelesenerHaendler(ziel, haendlerID)
        #expect(danach.logo == lokal.logo)
        // Die Datei der Verliererfassung darf nirgends live werden – weder unter der Händler-ID noch
        // als verwaiste Datei (E-8).
        #expect(try Data(contentsOf: ziel.liveURL(haendlerID)) == bytes(0x51))
        #expect(try await ziel.logos.vorhandeneLiveDateien() == [haendlerID])
        #expect(!existiert(ziel.eingehendVerzeichnis))
    }

    @Test("T-32: Beim Zusammenführen wird das Live-Verzeichnis nicht zurückgestellt")
    func testMergeStelltNichtZurueck() async throws {
        let ziel = try neueInstallation()
        let quelle = try neueInstallation()
        let bestand = try await haendlerMitLogo(in: ziel, name: "Lidl", daten: bytes(0x51))
        try await haendlerMitLogo(in: quelle, name: "Edeka", daten: bytes(0x52))
        let export = try await exportieren(quelle)

        let bericht = try await importieren(export.datei, in: ziel, modus: .zusammenfuehren)

        #expect(bericht.istVollstaendig)
        #expect(!existiert(ziel.vorherigVerzeichnis))
        // Der unbeteiligte lokale Händler behält sein Logo.
        #expect(try Data(contentsOf: ziel.liveURL(bestand.metadaten.id)) == bytes(0x51))
    }

    // MARK: - Opus-Review-Nachbesserung B-1: „beide behalten" mit Logo

    /// Erzwingt einen echten Konflikt nach ADR-009 §4.5: gleiche Revision, **unterschiedliche**
    /// `geraeteID`. Genau der in E-8 als bekannte Lücke benannte Fall.
    private func mitKonfliktfassung(
        _ datei: SicherungsDatei,
        haendlerID: UUID,
        revision: Int64
    ) throws -> SicherungsDatei {
        try mitHaendlerRevision(datei, haendlerID: haendlerID, revision: revision, geraeteID: UUID())
    }

    @Test("B-1: Ein „beide behalten\"-Duplikat erhält die eingehenden Logobytes unter seiner neuen ID")
    func testBeideBehaltenDuplikatErhaeltDatei() async throws {
        let ziel = try neueInstallation()
        let quelle = try neueInstallation()
        let haendlerID = UUID()
        try await haendlerMitLogo(in: ziel, id: haendlerID, name: "Edeka", daten: bytes(0xB5))
        try await haendlerMitLogo(in: quelle, id: haendlerID, name: "Edeka", daten: bytes(0xB6))
        let lokal = try await gelesenerHaendler(ziel, haendlerID)

        let export = try await exportieren(quelle)
        let datei = try mitKonfliktfassung(
            export.datei, haendlerID: haendlerID, revision: lokal.metadaten.aenderungskennung.revision)

        // Der Konflikt wird ausdrücklich mit „beide behalten" entschieden – die dritte, in der
        // Oberfläche angebotene Möglichkeit.
        let bericht = try await HaendlerLogoImportAblauf().ausfuehren(
            modus: .zusammenfuehren,
            logos: datei.haendlerLogos,
            bekannteHaendlerIDs: Set(datei.haendler.map(\.metadaten.id)),
            logoSpeicher: ziel.logos,
            datenbankSchreiben: {
                let bestand = try await lokalerBestand(ziel)
                let orchestrierung = try ImportOrchestrierung(bestand: bestand, datei: datei)
                var entscheidungen = KonfliktEntscheidungen()
                entscheidungen.haendler[haendlerID] = .beideBehalten
                let plan = try orchestrierung.schreibplanFuerZusammenfuehren(
                    entscheidungen: entscheidungen, heute: try heute())
                let schreiber: any ImportSchreiber = ziel.speicher
                try await schreiber.zusammenfuehrenSchreiben(plan, heute: try heute())
            },
            endbestandHaendler: {
                let repo: any HaendlerRepository = ziel.speicher
                return try await repo.alle(einschliesslichArchivierter: true)
            }
        )

        let repo: any HaendlerRepository = ziel.speicher
        let alle = try await repo.alle(einschliesslichArchivierter: true)
        #expect(alle.count == 2)
        let duplikat = try #require(alle.first { $0.metadaten.id != haendlerID })

        // Das Original behält seine Datei, das Duplikat bekommt die eingehenden Bytes unter seiner
        // **neuen** UUID – ohne diesen Pfad bliebe es dauerhaft ohne Bild, und ein erneuter Import
        // erzeugte nur ein weiteres Duplikat mit demselben Mangel (E-9-Reparaturzusicherung, I-10).
        #expect(try Data(contentsOf: ziel.liveURL(haendlerID)) == bytes(0xB5))
        #expect(try Data(contentsOf: ziel.liveURL(duplikat.metadaten.id)) == bytes(0xB6))
        #expect(duplikat.logo?.pruefsumme == HaendlerLogo.pruefsumme(fuer: bytes(0xB6)))
        let duplikatDeskriptor = try #require(duplikat.logo)
        #expect(
            await ziel.logos.befund(haendlerID: duplikat.metadaten.id, deskriptor: duplikatDeskriptor) == .gueltig
        )
        #expect(bericht.istVollstaendig)
        #expect(bericht.luecken.isEmpty)
    }

    // MARK: - Opus-Review-Nachbesserung B-2: Fehler nach dem Datenbank-Commit

    @Test("B-2: Scheitert das Lesen des Endbestands nach dem Commit, ist das ein Berichtszustand, kein Fehler")
    func testFehlerNachCommitIstBerichtszustand() async throws {
        let quelle = try neueInstallation()
        let ziel = try neueInstallation()
        try await haendlerMitLogo(in: quelle, name: "Edeka", daten: bytes(0xB7))
        let export = try await exportieren(quelle)

        let bericht = try await HaendlerLogoImportAblauf().ausfuehren(
            modus: .vollstaendigWiederherstellen,
            logos: export.datei.haendlerLogos,
            bekannteHaendlerIDs: Set(export.datei.haendler.map(\.metadaten.id)),
            logoSpeicher: ziel.logos,
            datenbankSchreiben: {
                let schreiber: any ImportSchreiber = ziel.speicher
                try await schreiber.vollstaendigWiederherstellen(export.datei, heute: try heute())
            },
            endbestandHaendler: { throw TestFehler.datenbankAbbruch }
        )

        // Kein geworfener Fehler: Der Datenbestand ist geschrieben und nicht mehr rücknehmbar – ihn
        // als gescheiterten Import darzustellen, würde zur Wiederherstellung der Vorab-Sicherung
        // verleiten und genau die soeben importierten Daten vernichten.
        #expect(bericht.abgleichNichtMoeglich)
        #expect(!bericht.istVollstaendig)
        let repo: any HaendlerRepository = ziel.speicher
        #expect(try await repo.alle(einschliesslichArchivierter: true).count == 1)
        #expect(!existiert(ziel.eingehendVerzeichnis))
    }

    // MARK: - Opus-Review-Nachbesserung B-3/B-5: Genauigkeit des Berichts

    @Test("B-3: Ein gescheiterter Eintrag wird genau einmal gemeldet, nicht mehrfach")
    func testKeineMehrfachmeldungJeUrsache() async throws {
        let quelle = try neueInstallation()
        let ziel = try neueInstallation()
        let ersterHaendler = try await haendlerMitLogo(in: quelle, name: "Edeka", daten: bytes(0xB8))
        let zweiterHaendler = try await haendlerMitLogo(in: quelle, name: "Rewe", daten: bytes(0xB9))
        let export = try await exportieren(quelle)

        try schreibschutz(ziel.basis, aktiv: true)
        defer { try? schreibschutz(ziel.basis, aktiv: false) }

        let bericht = try await importieren(export.datei, in: ziel, modus: .vollstaendigWiederherstellen)

        // Je Händler genau eine Bereitstellungsmeldung und genau eine Lücke – **keine** zusätzliche
        // Übernahmemeldung für einen Eintrag, der nie bereitgestellt wurde.
        #expect(bericht.bereitstellungsFehler.count == 2)
        #expect(bericht.uebernahmeFehler.isEmpty)
        #expect(bericht.luecken.count == 2)
        #expect(bericht.uebernommen == 0)
        #expect(
            Set(bericht.bereitstellungsFehler.map(\.haendlerID))
                == [ersterHaendler.metadaten.id, zweiterHaendler.metadaten.id]
        )
        // Das Ziel hatte keine eigenen Logodateien – es gab also nichts zurückzustellen, und genau
        // deshalb ist dies **kein** Zurückstellungsfehler (Abschlusskorrektur B-10: ein leeres
        // Live-Verzeichnis erzeugt keinen leeren Rückweg und meldet keinen Fehlschlag). Den
        // Fehlschlag selbst prüft `testZurueckstellenFehlschlagIstEigenerZustand`.
        #expect(!bericht.zurueckstellenFehlgeschlagen)
        #expect(!bericht.rueckstellbestandErhalten)
    }

    @Test("B-5: Ein gescheitertes Zurückstellen ist ein eigener Zustand, kein Fehler je Händler")
    func testZurueckstellenFehlschlagIstEigenerZustand() async throws {
        let quelle = try neueInstallation()
        let ziel = try neueInstallation()
        let quellHaendler = try await haendlerMitLogo(in: quelle, name: "Edeka", daten: bytes(0xBA))
        // Das Ziel hat einen eigenen Live-Bestand – erst dadurch gibt es überhaupt etwas
        // zurückzustellen, und erst dann kann das Zurückstellen scheitern.
        let bestandsHaendler = try await haendlerMitLogo(in: ziel, name: "Lidl", daten: bytes(0xBB))
        let export = try await exportieren(quelle)

        try schreibschutz(ziel.basis, aktiv: true)
        defer { try? schreibschutz(ziel.basis, aktiv: false) }

        let bericht = try await importieren(export.datei, in: ziel, modus: .vollstaendigWiederherstellen)

        // Der Fehlschlag erscheint als eigener Berichtszustand …
        #expect(bericht.zurueckstellenFehlgeschlagen)
        #expect(!bericht.istVollstaendig)
        // … und **nicht** als zusätzliche Meldung je Händler.
        #expect(bericht.uebernahmeFehler.isEmpty)
        #expect(Set(bericht.bereitstellungsFehler.map(\.haendlerID)) == [quellHaendler.metadaten.id])

        // Der Datenbestand ist vollständig, und die alte Live-Datei liegt unverändert da – sie wurde
        // weder verschoben noch gelöscht.
        let repo: any HaendlerRepository = ziel.speicher
        #expect(try await repo.alle(einschliesslichArchivierter: true).count == 1)
        #expect(try Data(contentsOf: ziel.liveURL(bestandsHaendler.metadaten.id)) == bytes(0xBB))
    }

    // MARK: - Unbekannter Händler

    @Test("Ein Logo zu einem Händler, den die Datei nicht kennt, wird gemeldet und erzeugt keine Datei")
    func testLogoFuerUnbekanntenHaendler() async throws {
        let quelle = try neueInstallation()
        let ziel = try neueInstallation()
        try await haendlerMitLogo(in: quelle, name: "Edeka", daten: bytes(0x61))
        let export = try await exportieren(quelle)

        let fremdeID = UUID()
        let fremdeDaten = bytes(0x62)
        let manipuliert = mitLogos(
            export.datei,
            export.datei.haendlerLogos + [
                HaendlerLogoFassung(
                    haendlerID: fremdeID, deskriptor: HaendlerLogo.fuer(daten: fremdeDaten), daten: fremdeDaten)
            ]
        )

        let bericht = try await importieren(manipuliert, in: ziel, modus: .vollstaendigWiederherstellen)

        #expect(bericht.bereitstellungsFehler == [LogoDateiFehler(haendlerID: fremdeID, art: .unbekannterHaendler)])
        #expect(bericht.luecken.isEmpty)
        #expect(!existiert(ziel.liveURL(fremdeID)))
        #expect(try await ziel.logos.vorhandeneLiveDateien().count == 1)
    }

    @Test("Zwei Einträge für denselben Händler erzeugen keine Live-Datei und werden gemeldet")
    func testDoppelterEintragErzeugtKeineDatei() async throws {
        let quelle = try neueInstallation()
        let ziel = try neueInstallation()
        let haendler = try await haendlerMitLogo(in: quelle, name: "Edeka", daten: bytes(0x71))
        let export = try await exportieren(quelle)
        let zweiteDaten = bytes(0x72)
        let manipuliert = mitLogos(
            export.datei,
            export.datei.haendlerLogos + [
                HaendlerLogoFassung(
                    haendlerID: haendler.metadaten.id,
                    deskriptor: HaendlerLogo.fuer(daten: zweiteDaten),
                    daten: zweiteDaten
                )
            ]
        )

        let bericht = try await importieren(manipuliert, in: ziel, modus: .vollstaendigWiederherstellen)

        #expect(
            bericht.bereitstellungsFehler
                == [LogoDateiFehler(haendlerID: haendler.metadaten.id, art: .doppelterEintrag)]
        )
        #expect(bericht.luecken == [LogoDateiFehler(haendlerID: haendler.metadaten.id, art: .dateiFehlt)])
        #expect(!existiert(ziel.liveURL(haendler.metadaten.id)))
    }

    // MARK: - Export-Bericht

    @Test("Der Export meldet eine fehlende Logodatei namentlich, sichert den übrigen Bestand aber vollständig")
    func testExportMeldetFehlendeDatei() async throws {
        let quelle = try neueInstallation()
        let ohneDatei = try await haendlerMitLogo(in: quelle, name: "Edeka", daten: bytes(0x81))
        let mitDatei = try await haendlerMitLogo(in: quelle, name: "Rewe", daten: bytes(0x82))
        try FileManager.default.removeItem(at: quelle.liveURL(ohneDatei.metadaten.id))

        let export = try await exportieren(quelle)

        #expect(!export.logosVollstaendig)
        #expect(export.logoFehler == [LogoDateiFehler(haendlerID: ohneDatei.metadaten.id, art: .dateiFehlt)])
        #expect(export.datei.haendler.count == 2)
        #expect(export.datei.haendlerLogos.map(\.haendlerID) == [mitDatei.metadaten.id])
    }

    @Test("Der Export meldet eine prüfsummenfalsche Logodatei, statt sie mitzusichern")
    func testExportMeldetBeschaedigteDatei() async throws {
        let quelle = try neueInstallation()
        let beschaedigt = try await haendlerMitLogo(in: quelle, name: "Edeka", daten: bytes(0x91))
        try bytes(0x92).write(to: quelle.liveURL(beschaedigt.metadaten.id))

        let export = try await exportieren(quelle)

        #expect(
            export.logoFehler == [LogoDateiFehler(haendlerID: beschaedigt.metadaten.id, art: .pruefsummeAbweichend)]
        )
        #expect(export.datei.haendlerLogos.isEmpty)
    }

    // MARK: - Testhilfen für manipulierte Dateien

    private func mitLogos(_ datei: SicherungsDatei, _ logos: [HaendlerLogoFassung]) -> SicherungsDatei {
        SicherungsDatei(
            formatVersion: datei.formatVersion,
            erstelltAm: datei.erstelltAm,
            appVersion: datei.appVersion,
            geraeteID: datei.geraeteID,
            kategorien: datei.kategorien,
            unterkategorien: datei.unterkategorien,
            haendler: datei.haendler,
            zahlungsquellen: datei.zahlungsquellen,
            ausgaben: datei.ausgaben,
            ausgabenGrabsteine: datei.ausgabenGrabsteine,
            haendlerLogos: logos
        )
    }

    /// Ersetzt das Base64-Feld eines Eintrags durch unlesbaren Text – bildet eine tatsächlich
    /// beschädigte Sicherungsdatei nach.
    private func beschaedigeBase64(_ datei: SicherungsDatei, fuerHaendler haendlerID: UUID) throws -> SicherungsDatei {
        let logos = datei.haendlerLogos.map { fassung -> HaendlerLogoFassung in
            guard fassung.haendlerID == haendlerID else { return fassung }
            return HaendlerLogoFassung(
                haendlerID: fassung.haendlerID,
                format: fassung.format,
                kantenlaenge: fassung.kantenlaenge,
                pruefsumme: fassung.pruefsumme,
                datenBase64: "###keine gültigen base64-daten###"
            )
        }
        return mitLogos(datei, logos)
    }
}
