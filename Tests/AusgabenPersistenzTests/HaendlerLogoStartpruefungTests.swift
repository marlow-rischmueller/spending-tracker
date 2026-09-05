import AusgabenDomain
import Foundation
import Testing

@testable import AusgabenPersistenz

/// P9.1 Schritt 8, Abschlusskorrektur: der P4-Abgleich beim App-Start und die Lebenszyklusregel für
/// den zurückgestellten Bildbestand (Opus-Review-Befunde **B-13**, **B-8**, **B-10**).
///
/// Alle Fälle laufen gegen echte Datenbank und echtes Dateisystem und prüfen jeweils **drei**
/// Zustände getrennt: Live-Verzeichnis, `.vorherig/` und Datenbank.
@Suite("Händlerlogos – Startprüfung und Rückstellbestand")
struct HaendlerLogoStartpruefungTests {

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
        func liveURL(_ id: UUID) -> URL { liveVerzeichnis.appendingPathComponent("\(id.uuidString).jpg") }
        func vorherigURL(_ id: UUID) -> URL { vorherigVerzeichnis.appendingPathComponent("\(id.uuidString).jpg") }
    }

    private func neueInstallation() throws -> Installation {
        let basis = FileManager.default.temporaryDirectory
            .appendingPathComponent("logostart-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: basis, withIntermediateDirectories: true)
        return Installation(
            speicher: try neuerSpeicher(),
            logos: try DateibasierterHaendlerLogoSpeicher(basisverzeichnis: basis),
            basis: basis
        )
    }

    private func heute() throws -> Kalendertag { try testTag(2026, 9, 5) }
    private func bytes(_ f: UInt8, _ n: Int = 1_024) -> Data { Data(repeating: f, count: n) }
    private func existiert(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }

    @discardableResult
    private func haendlerMitLogo(
        in installation: Installation, id: UUID = UUID(), name: String, daten: Data
    ) async throws -> Haendler {
        let deskriptor = try await installation.logos.schreiben(haendlerID: id, daten: daten, kantenlaenge: 512)
        let repo: any HaendlerRepository = installation.speicher
        return try await repo.speichern(
            try Haendler(
                metadaten: try testFassungMetadaten(id: id, revision: 1, geraeteID: UUID(), tag: try heute()),
                anzeigename: name,
                logo: deskriptor
            ),
            heute: try heute()
        )
    }

    private func startpruefung(_ installation: Installation) async throws
        -> HaendlerLogoStartpruefung.Ergebnis
    {
        try await HaendlerLogoStartpruefung().pruefen(
            haendlerRepository: installation.speicher, logoSpeicher: installation.logos)
    }

    // MARK: - B-13: P4-Abgleich beim Start

    @Test("B-13: Ein vollständiger Bestand meldet keine Lücke und erfordert keinen Hinweis")
    func testVollstaendigerBestand() async throws {
        let installation = try neueInstallation()
        try await haendlerMitLogo(in: installation, name: "Edeka", daten: bytes(0x01))
        try await haendlerMitLogo(in: installation, name: "Rewe", daten: bytes(0x02))

        let ergebnis = try await startpruefung(installation)

        #expect(ergebnis.istVollstaendig)
        #expect(!ergebnis.erfordertHinweis)
        #expect(ergebnis.haendler.count == 2)
    }

    @Test("B-13: Nach einem Abbruch nach dem Commit benennt der Start jede fehlende Datei einzeln")
    func testAbbruchNachCommitWirdBeimStartBenannt() async throws {
        let installation = try neueInstallation()
        let ersterHaendler = try await haendlerMitLogo(in: installation, name: "Edeka", daten: bytes(0x03))
        let zweiterHaendler = try await haendlerMitLogo(in: installation, name: "Rewe", daten: bytes(0x04))
        let heilerHaendler = try await haendlerMitLogo(in: installation, name: "Aldi", daten: bytes(0x05))

        // Genau der Zustand, den ein nach dem Datenbank-Commit abgebrochener Import hinterlässt: Die
        // Deskriptoren stehen, ein Teil der Dateien fehlt oder passt nicht mehr.
        try FileManager.default.removeItem(at: installation.liveURL(ersterHaendler.metadaten.id))
        try bytes(0xFF).write(to: installation.liveURL(zweiterHaendler.metadaten.id))

        let ergebnis = try await startpruefung(installation)

        #expect(!ergebnis.istVollstaendig)
        #expect(ergebnis.erfordertHinweis)
        #expect(ergebnis.luecken.count == 2)
        #expect(ergebnis.luecken.contains(LogoDateiFehler(haendlerID: ersterHaendler.metadaten.id, art: .dateiFehlt)))
        #expect(
            ergebnis.luecken.contains(
                LogoDateiFehler(haendlerID: zweiterHaendler.metadaten.id, art: .pruefsummeAbweichend))
        )
        #expect(!ergebnis.luecken.contains { $0.haendlerID == heilerHaendler.metadaten.id })

        // I-7: Der Abgleich ist rein lesend – kein Deskriptor wird angetastet.
        let repo: any HaendlerRepository = installation.speicher
        let danach = try #require(await repo.finden(id: ersterHaendler.metadaten.id))
        #expect(danach.logo == ersterHaendler.logo)
    }

    @Test("B-13: Der Startlauf verwendet dieselbe Prüflogik wie Phase 4 des Imports")
    func testGleicheLogikWiePhase4() async throws {
        let installation = try neueInstallation()
        let haendler = try await haendlerMitLogo(in: installation, name: "Edeka", daten: bytes(0x06))
        try FileManager.default.removeItem(at: installation.liveURL(haendler.metadaten.id))

        let repo: any HaendlerRepository = installation.speicher
        let bestand = try await repo.alle(einschliesslichArchivierter: true)
        let direkt = await HaendlerLogoAbgleich.luecken(haendler: bestand, logoSpeicher: installation.logos)
        let ueberStart = try await startpruefung(installation).luecken

        #expect(direkt == ueberStart)
    }

    @Test("B-13: Ein archivierter Händler mit fehlender Logodatei wird ebenfalls benannt")
    func testArchivierterHaendlerWirdMitgeprueft() async throws {
        let installation = try neueInstallation()
        let haendler = try await haendlerMitLogo(in: installation, name: "Alter Laden", daten: bytes(0x07))
        let repo: any HaendlerRepository = installation.speicher
        try await repo.speichern(haendler.archivieren(), heute: try heute())
        try FileManager.default.removeItem(at: installation.liveURL(haendler.metadaten.id))

        let ergebnis = try await startpruefung(installation)

        #expect(ergebnis.luecken == [LogoDateiFehler(haendlerID: haendler.metadaten.id, art: .dateiFehlt)])
    }

    // MARK: - B-8: Lebenszyklus des Rückstellbestands

    @Test("B-8: Ein nicht mehr benötigter Rückstellbestand wird beim Start entfernt")
    func testObsoleterRueckstellbestandWirdEntfernt() async throws {
        let installation = try neueInstallation()
        let haendler = try await haendlerMitLogo(in: installation, name: "Edeka", daten: bytes(0x10))
        // Zustand nach einem Zusammenführen, das ein `.vorherig/` eines früheren, gescheiterten
        // Wiederherstellungsimports nie geräumt hat.
        try await installation.logos.liveVerzeichnisZurueckstellen()
        try await installation.logos.schreiben(
            haendlerID: haendler.metadaten.id, daten: bytes(0x10), kantenlaenge: 512)
        #expect(await installation.logos.zurueckgestelltesVorhanden())

        let ergebnis = try await startpruefung(installation)

        #expect(ergebnis.istVollstaendig)
        #expect(ergebnis.rueckstellbestandEntfernt)
        #expect(!ergebnis.rueckstellbestandErhalten)
        #expect(!existiert(installation.vorherigVerzeichnis))
        #expect(!ergebnis.erfordertHinweis)
    }

    @Test("B-8: Solange eine Lücke besteht, bleibt der Rückstellbestand erhalten und wird gemeldet")
    func testRueckstellbestandBleibtSolangeLueckeBesteht() async throws {
        let installation = try neueInstallation()
        let haendler = try await haendlerMitLogo(in: installation, name: "Edeka", daten: bytes(0x11))
        try await installation.logos.liveVerzeichnisZurueckstellen()
        // Die Datei wurde nicht wieder hergestellt – genau der Teilfehlerzustand aus E-9.

        let ergebnis = try await startpruefung(installation)

        #expect(!ergebnis.istVollstaendig)
        #expect(ergebnis.rueckstellbestandErhalten)
        #expect(!ergebnis.rueckstellbestandEntfernt)
        #expect(ergebnis.erfordertHinweis)
        #expect(try Data(contentsOf: installation.vorherigURL(haendler.metadaten.id)) == bytes(0x11))
    }

    @Test("B-8: Nach der Reparatur gibt der nächste Start die Verwaisten-Bereinigung wieder frei")
    func testBereinigungWirdNachReparaturWiederFreigegeben() async throws {
        let installation = try neueInstallation()
        let haendler = try await haendlerMitLogo(in: installation, name: "Edeka", daten: bytes(0x12))
        try await installation.logos.liveVerzeichnisZurueckstellen()
        let verwaist = UUID()
        try await installation.logos.schreiben(haendlerID: verwaist, daten: bytes(0x13), kantenlaenge: 512)

        // Erster Start: Lücke besteht, Bereinigung setzt aus, die verwaiste Datei bleibt liegen.
        let ersterBefund = try await startpruefung(installation)
        #expect(ersterBefund.rueckstellbestandErhalten)
        var bereinigung = try await HaendlerLogoBereinigung().bereinigen(
            haendlerRepository: installation.speicher, logoSpeicher: installation.logos)
        #expect(bereinigung == .uebersprungen)
        #expect(existiert(installation.liveURL(verwaist)))

        // Reparatur: die fehlende Datei kommt zurück.
        try await installation.logos.schreiben(
            haendlerID: haendler.metadaten.id, daten: bytes(0x12), kantenlaenge: 512)

        // Zweiter Start: kein Grund mehr für den Rückweg, Bereinigung läuft wieder.
        let zweiterBefund = try await startpruefung(installation)
        #expect(zweiterBefund.istVollstaendig)
        #expect(zweiterBefund.rueckstellbestandEntfernt)
        bereinigung = try await HaendlerLogoBereinigung().bereinigen(
            haendlerRepository: installation.speicher, logoSpeicher: installation.logos)
        #expect(bereinigung == .bereinigt(anzahl: 1))
        #expect(!existiert(installation.liveURL(verwaist)))
    }

    // MARK: - B-10: Kollision zwischen `.vorherig/` und gleichnamigen Live-Dateien

    @Test("B-10: Der ältere Rückweg gewinnt, die kollidierende Live-Datei wird nicht gelöscht")
    func testKollisionErhaeltBeideStaende() async throws {
        let installation = try neueInstallation()
        let haendlerID = UUID()
        let ursprung = bytes(0x20)
        let zwischenstand = bytes(0x21)
        try await haendlerMitLogo(in: installation, id: haendlerID, name: "Edeka", daten: ursprung)

        // Erster, unvollständig gebliebener Wiederherstellungsimport: Der Ursprungsbestand wandert
        // nach `.vorherig/`, danach schreibt Phase 3 einen neuen Zwischenstand live.
        try await installation.logos.liveVerzeichnisZurueckstellen()
        try await installation.logos.schreiben(
            haendlerID: haendlerID, daten: zwischenstand, kantenlaenge: 512)

        // Zustand VOR dem Kollisionspfad.
        #expect(try Data(contentsOf: installation.vorherigURL(haendlerID)) == ursprung)
        #expect(try Data(contentsOf: installation.liveURL(haendlerID)) == zwischenstand)

        // Zweiter Wiederherstellungsimport, während der Rückweg noch liegt: die Kollision.
        try await installation.logos.liveVerzeichnisZurueckstellen()

        // Zustand NACH dem Kollisionspfad: Der ältere Rückweg ist unangetastet, und der
        // Zwischenstand wurde **nicht** gelöscht, sondern blieb live liegen.
        #expect(try Data(contentsOf: installation.vorherigURL(haendlerID)) == ursprung)
        #expect(try Data(contentsOf: installation.liveURL(haendlerID)) == zwischenstand)

        // Der Datenbankbestand ist von alledem unberührt.
        let repo: any HaendlerRepository = installation.speicher
        let danach = try #require(await repo.finden(id: haendlerID))
        #expect(danach.logo?.pruefsumme == HaendlerLogo.pruefsumme(fuer: ursprung))
    }

    @Test("B-10: Nicht kollidierende Live-Dateien wandern weiterhin vollständig in den Rückweg")
    func testNichtKollidierendeDateienWandern() async throws {
        let installation = try neueInstallation()
        let kollidiert = UUID()
        let neu = UUID()
        try await haendlerMitLogo(in: installation, id: kollidiert, name: "Edeka", daten: bytes(0x30))
        try await installation.logos.liveVerzeichnisZurueckstellen()
        try await installation.logos.schreiben(haendlerID: kollidiert, daten: bytes(0x31), kantenlaenge: 512)
        try await haendlerMitLogo(in: installation, id: neu, name: "Rewe", daten: bytes(0x32))

        try await installation.logos.liveVerzeichnisZurueckstellen()

        // Der neue Händler hatte keinen Eintrag im Rückweg – seine Datei wandert regulär hinein.
        #expect(try Data(contentsOf: installation.vorherigURL(neu)) == bytes(0x32))
        #expect(!existiert(installation.liveURL(neu)))
        // Der kollidierende Eintrag bleibt in beiden Verzeichnissen unverändert.
        #expect(try Data(contentsOf: installation.vorherigURL(kollidiert)) == bytes(0x30))
        #expect(try Data(contentsOf: installation.liveURL(kollidiert)) == bytes(0x31))
    }

    @Test("B-10: Ein leeres Live-Verzeichnis erzeugt keinen leeren Rückstellbestand")
    func testLeeresLiveVerzeichnisErzeugtKeinenRueckweg() async throws {
        let installation = try neueInstallation()

        try await installation.logos.liveVerzeichnisZurueckstellen()

        // Sonst meldete `zurueckgestelltesVorhanden()` einen Rückweg, den es nicht gibt, und die
        // Verwaisten-Bereinigung setzte grundlos aus.
        #expect(await !installation.logos.zurueckgestelltesVorhanden())
        #expect(!existiert(installation.vorherigVerzeichnis))
        let bereinigung = try await HaendlerLogoBereinigung().bereinigen(
            haendlerRepository: installation.speicher, logoSpeicher: installation.logos)
        #expect(bereinigung == .bereinigt(anzahl: 0))
    }
}
