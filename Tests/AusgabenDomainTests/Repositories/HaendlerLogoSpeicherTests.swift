import AusgabenDomain
import Foundation
import Testing

/// P9.1 Schritt 7: der dateibasierte Logo-Speicher (E-3, E-5, E-7, E-9, ADR-008 §4.3).
///
/// Alle Fälle laufen gegen ein **echtes** temporäres Verzeichnis, nicht gegen einen Doppelgänger:
/// Geprüft wird der tatsächliche Dateisystemzustand – welche Datei existiert, mit welchem Inhalt und
/// in welchem der drei Verzeichnisse. Die Zusicherungen dieses Typs (atomarer Austausch, Prüfsumme,
/// Trennung von Live-, Arbeits- und Rückstellverzeichnis) sind sonst nicht belegbar.
@Suite("HaendlerLogoSpeicher – Dateiablage")
struct HaendlerLogoSpeicherTests {

    // MARK: - Testumgebung

    /// Ein frisches, isoliertes Basisverzeichnis samt Speicher.
    private func neueUmgebung() throws -> (speicher: DateibasierterHaendlerLogoSpeicher, basis: URL) {
        let basis = FileManager.default.temporaryDirectory
            .appendingPathComponent("logospeicher-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: basis, withIntermediateDirectories: true)
        return (try DateibasierterHaendlerLogoSpeicher(basisverzeichnis: basis), basis)
    }

    private func bytes(_ fuellwert: UInt8, _ anzahl: Int = 2_048) -> Data {
        Data(repeating: fuellwert, count: anzahl)
    }

    private func liveURL(_ basis: URL, _ id: UUID) -> URL {
        basis
            .appendingPathComponent(DateibasierterHaendlerLogoSpeicher.liveVerzeichnisname)
            .appendingPathComponent("\(id.uuidString).jpg")
    }

    private func eingehendURL(_ basis: URL, _ id: UUID) -> URL {
        basis
            .appendingPathComponent(DateibasierterHaendlerLogoSpeicher.eingehendVerzeichnisname)
            .appendingPathComponent("\(id.uuidString).jpg")
    }

    private func vorherigURL(_ basis: URL, _ id: UUID) -> URL {
        basis
            .appendingPathComponent(DateibasierterHaendlerLogoSpeicher.vorherigVerzeichnisname)
            .appendingPathComponent("\(id.uuidString).jpg")
    }

    private func existiert(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path)
    }

    // MARK: - Schreiben, Lesen, Ersetzen, Entfernen

    @Test("Geschriebene Bytes liegen unverändert als Live-Datei und der Deskriptor passt dazu")
    func testSchreibenUndLesen() async throws {
        let (speicher, basis) = try neueUmgebung()
        let id = UUID()
        let daten = bytes(0xAB)

        let deskriptor = try await speicher.schreiben(haendlerID: id, daten: daten, kantenlaenge: 512)

        #expect(deskriptor.format == "jpeg")
        #expect(deskriptor.kantenlaenge == 512)
        #expect(deskriptor.byteGroesse == daten.count)
        #expect(deskriptor.pruefsumme == HaendlerLogo.pruefsumme(fuer: daten))
        #expect(try Data(contentsOf: liveURL(basis, id)) == daten)
        #expect(try await speicher.lesen(haendlerID: id, deskriptor: deskriptor) == daten)
        #expect(await speicher.befund(haendlerID: id, deskriptor: deskriptor) == .gueltig)
    }

    @Test("Erneutes Schreiben ersetzt die Datei vollständig, es bleibt genau eine Datei je Händler")
    func testErsetzen() async throws {
        let (speicher, basis) = try neueUmgebung()
        let id = UUID()

        try await speicher.schreiben(haendlerID: id, daten: bytes(0x01), kantenlaenge: 512)
        let neu = try await speicher.schreiben(haendlerID: id, daten: bytes(0x02, 4_096), kantenlaenge: 512)

        #expect(try Data(contentsOf: liveURL(basis, id)) == bytes(0x02, 4_096))
        #expect(try await speicher.lesen(haendlerID: id, deskriptor: neu) == bytes(0x02, 4_096))
        #expect(try await speicher.vorhandeneLiveDateien() == [id])
    }

    @Test("Entfernen löscht die Datei und ist bei einer bereits fehlenden Datei ein No-op")
    func testEntfernenIstIdempotent() async throws {
        let (speicher, basis) = try neueUmgebung()
        let id = UUID()
        try await speicher.schreiben(haendlerID: id, daten: bytes(0x03), kantenlaenge: 512)

        try await speicher.entfernen(haendlerID: id)
        #expect(!existiert(liveURL(basis, id)))
        try await speicher.entfernen(haendlerID: id)
        try await speicher.entfernen(haendlerID: UUID())
        #expect(try await speicher.vorhandeneLiveDateien().isEmpty)
    }

    // MARK: - Prüfsumme, fehlende und beschädigte Datei

    @Test("Eine fehlende Datei wird als solche gemeldet und ändert den Deskriptor nicht")
    func testFehlendeDatei() async throws {
        let (speicher, _) = try neueUmgebung()
        let id = UUID()
        let deskriptor = HaendlerLogo.fuer(daten: bytes(0x04))

        #expect(await speicher.befund(haendlerID: id, deskriptor: deskriptor) == .fehlt)
        await #expect(throws: LogoDateiFehler(haendlerID: id, art: .dateiFehlt)) {
            _ = try await speicher.lesen(haendlerID: id, deskriptor: deskriptor)
        }
        // Der Deskriptor ist ein Wert und bleibt unangetastet – der Speicher kennt die Datenbank
        // nicht und kann einen Datensatz gar nicht verändern (I-7).
        #expect(deskriptor.byteGroesse == bytes(0x04).count)
    }

    @Test("Eine nachträglich veränderte Datei wird über die Prüfsumme erkannt")
    func testBeschaedigteDatei() async throws {
        let (speicher, basis) = try neueUmgebung()
        let id = UUID()
        let deskriptor = try await speicher.schreiben(haendlerID: id, daten: bytes(0x05), kantenlaenge: 512)

        // Gleiche Länge, anderer Inhalt: Nur die Prüfsumme kann das noch unterscheiden.
        try bytes(0x06).write(to: liveURL(basis, id))

        #expect(await speicher.befund(haendlerID: id, deskriptor: deskriptor) == .pruefsummeAbweichend)
        await #expect(throws: LogoDateiFehler(haendlerID: id, art: .pruefsummeAbweichend)) {
            _ = try await speicher.lesen(haendlerID: id, deskriptor: deskriptor)
        }
    }

    // MARK: - Grenzen (E-5)

    @Test("Mehr als 256 KB werden abgelehnt, genau 256 KB werden angenommen")
    func testGroessengrenze() async throws {
        let (speicher, basis) = try neueUmgebung()
        let zuGross = UUID()
        let genauGrenze = UUID()

        await #expect(
            throws: LogoDateiFehler(
                haendlerID: zuGross, art: .zuGross(byteGroesse: HaendlerLogo.maximaleByteGroesse + 1))
        ) {
            _ = try await speicher.schreiben(
                haendlerID: zuGross,
                daten: bytes(0x07, HaendlerLogo.maximaleByteGroesse + 1),
                kantenlaenge: 512
            )
        }
        #expect(!existiert(liveURL(basis, zuGross)))

        try await speicher.schreiben(
            haendlerID: genauGrenze,
            daten: bytes(0x08, HaendlerLogo.maximaleByteGroesse),
            kantenlaenge: 512
        )
        #expect(existiert(liveURL(basis, genauGrenze)))
    }

    @Test("Eine abweichende Kantenlänge wird abgelehnt, bevor irgendetwas geschrieben wird")
    func testKantenlaengeWirdErzwungen() async throws {
        let (speicher, basis) = try neueUmgebung()
        let id = UUID()

        await #expect(throws: LogoDateiFehler(haendlerID: id, art: .kantenlaengeUngueltig(kantenlaenge: 256))) {
            _ = try await speicher.schreiben(haendlerID: id, daten: bytes(0x09), kantenlaenge: 256)
        }
        #expect(!existiert(liveURL(basis, id)))
    }

    // MARK: - Atomarer Austausch

    @Test("Schlägt der Ersatz fehl, bleibt die vorherige Live-Datei bit-identisch erhalten")
    func testAtomarerErhaltDerAltenDatei() async throws {
        let (speicher, basis) = try neueUmgebung()
        let id = UUID()
        let alteDaten = bytes(0x0A)
        let alterDeskriptor = try await speicher.schreiben(haendlerID: id, daten: alteDaten, kantenlaenge: 512)

        // Das Live-Verzeichnis schreibgeschützt machen: `.atomic` legt seine Nachbardatei genau dort
        // an und schlägt damit fehl. Ein echter Dateisystemfehler statt eines eingebauten Schalters –
        // die Zusicherung „alte Datei bleibt erhalten" gilt sonst nur für den Doppelgänger.
        let liveVerzeichnis = basis.appendingPathComponent(
            DateibasierterHaendlerLogoSpeicher.liveVerzeichnisname)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: liveVerzeichnis.path)
        defer {
            try? FileManager.default.setAttributes(
                [.posixPermissions: 0o755], ofItemAtPath: liveVerzeichnis.path)
        }

        await #expect(throws: LogoDateiFehler(haendlerID: id, art: .nichtSchreibbar)) {
            _ = try await speicher.schreiben(haendlerID: id, daten: bytes(0x0B), kantenlaenge: 512)
        }

        #expect(try Data(contentsOf: liveURL(basis, id)) == alteDaten)
        #expect(try await speicher.lesen(haendlerID: id, deskriptor: alterDeskriptor) == alteDaten)
        #expect(await speicher.befund(haendlerID: id, deskriptor: alterDeskriptor) == .gueltig)
    }

    // MARK: - Phase 1: Bereitstellen

    @Test("Bereitstellen schreibt nach `.eingehend/` und lässt den Live-Bestand unberührt")
    func testBereitstellenBeruehrtLiveNicht() async throws {
        let (speicher, basis) = try neueUmgebung()
        let id = UUID()
        let alteDaten = bytes(0x10)
        try await speicher.schreiben(haendlerID: id, daten: alteDaten, kantenlaenge: 512)

        let neueDaten = bytes(0x11, 3_000)
        let fehler = await speicher.bereitstellen([
            BereitgestelltesLogo(haendlerID: id, daten: neueDaten, deskriptor: HaendlerLogo.fuer(daten: neueDaten))
        ])

        #expect(fehler.isEmpty)
        #expect(try Data(contentsOf: eingehendURL(basis, id)) == neueDaten)
        #expect(try Data(contentsOf: liveURL(basis, id)) == alteDaten)
    }

    @Test("Bereitstellen sammelt alle Fehler und bricht nicht beim ersten ab")
    func testBereitstellenSammeltAlleFehler() async throws {
        let (speicher, basis) = try neueUmgebung()
        let gut = UUID()
        let falschePruefsumme = UUID()
        let zuGross = UUID()
        let falschesFormat = UUID()

        let guteDaten = bytes(0x20)
        let fehler = await speicher.bereitstellen([
            BereitgestelltesLogo(haendlerID: gut, daten: guteDaten, deskriptor: HaendlerLogo.fuer(daten: guteDaten)),
            BereitgestelltesLogo(
                haendlerID: falschePruefsumme,
                daten: bytes(0x21),
                deskriptor: HaendlerLogo.fuer(daten: bytes(0x22))
            ),
            BereitgestelltesLogo(
                haendlerID: zuGross,
                daten: bytes(0x23, HaendlerLogo.maximaleByteGroesse + 1),
                deskriptor: HaendlerLogo.fuer(daten: bytes(0x23, HaendlerLogo.maximaleByteGroesse + 1))
            ),
            BereitgestelltesLogo(
                haendlerID: falschesFormat,
                daten: bytes(0x24),
                deskriptor: HaendlerLogo(
                    format: "png", kantenlaenge: 512, byteGroesse: 2_048,
                    pruefsumme: HaendlerLogo.pruefsumme(fuer: bytes(0x24)))
            ),
        ])

        #expect(fehler.count == 3)
        #expect(fehler.contains(LogoDateiFehler(haendlerID: falschePruefsumme, art: .pruefsummeAbweichend)))
        #expect(
            fehler.contains(
                LogoDateiFehler(
                    haendlerID: zuGross, art: .zuGross(byteGroesse: HaendlerLogo.maximaleByteGroesse + 1)))
        )
        #expect(fehler.contains(LogoDateiFehler(haendlerID: falschesFormat, art: .formatUngueltig(format: "png"))))

        // Das gültige Logo wurde trotz der drei Fehler bereitgestellt; kein fehlerhaftes hinterlässt
        // eine halbe Datei, die Phase 3 später übernehmen könnte.
        #expect(existiert(eingehendURL(basis, gut)))
        #expect(!existiert(eingehendURL(basis, falschePruefsumme)))
        #expect(!existiert(eingehendURL(basis, zuGross)))
        #expect(!existiert(eingehendURL(basis, falschesFormat)))
    }

    @Test("Verwerfen entfernt nur die bereitgestellten Dateien, nie den Live-Bestand")
    func testVerwerfen() async throws {
        let (speicher, basis) = try neueUmgebung()
        let id = UUID()
        let liveDaten = bytes(0x30)
        try await speicher.schreiben(haendlerID: id, daten: liveDaten, kantenlaenge: 512)
        let eingehendeDaten = bytes(0x31)
        _ = await speicher.bereitstellen([
            BereitgestelltesLogo(
                haendlerID: id, daten: eingehendeDaten, deskriptor: HaendlerLogo.fuer(daten: eingehendeDaten))
        ])

        await speicher.bereitgestellteVerwerfen()

        #expect(!existiert(eingehendURL(basis, id)))
        #expect(try Data(contentsOf: liveURL(basis, id)) == liveDaten)
    }

    // MARK: - Phase 3: Übernehmen und Zurückstellen

    @Test("Übernehmen ersetzt genau die genannten Dateien und verwirft die übrigen")
    func testUebernehmenNurGenannte() async throws {
        let (speicher, basis) = try neueUmgebung()
        let gewinner = UUID()
        let verlierer = UUID()
        let alteGewinnerDaten = bytes(0x40)
        let alteVerliererDaten = bytes(0x41)
        try await speicher.schreiben(haendlerID: gewinner, daten: alteGewinnerDaten, kantenlaenge: 512)
        try await speicher.schreiben(haendlerID: verlierer, daten: alteVerliererDaten, kantenlaenge: 512)

        let neueGewinnerDaten = bytes(0x42, 1_500)
        let neueVerliererDaten = bytes(0x43, 1_500)
        _ = await speicher.bereitstellen([
            BereitgestelltesLogo(
                haendlerID: gewinner, daten: neueGewinnerDaten,
                deskriptor: HaendlerLogo.fuer(daten: neueGewinnerDaten)),
            BereitgestelltesLogo(
                haendlerID: verlierer, daten: neueVerliererDaten,
                deskriptor: HaendlerLogo.fuer(daten: neueVerliererDaten)),
        ])

        let fehler = await speicher.uebernehmen(haendlerIDs: [gewinner])

        #expect(fehler.isEmpty)
        #expect(try Data(contentsOf: liveURL(basis, gewinner)) == neueGewinnerDaten)
        // E-8: Die Verliererdatei darf keine stille Live-Datei erzeugen – die lokale bleibt stehen.
        #expect(try Data(contentsOf: liveURL(basis, verlierer)) == alteVerliererDaten)
        #expect(!existiert(eingehendURL(basis, verlierer)))
    }

    @Test("Übernehmen ohne vorherige Bereitstellung meldet die fehlende Datei je Händler")
    func testUebernehmenOhneBereitstellung() async throws {
        let (speicher, _) = try neueUmgebung()
        let a = UUID()
        let b = UUID()

        let fehler = await speicher.uebernehmen(haendlerIDs: [a, b])

        #expect(fehler.count == 2)
        #expect(fehler.contains(LogoDateiFehler(haendlerID: a, art: .dateiFehlt)))
        #expect(fehler.contains(LogoDateiFehler(haendlerID: b, art: .dateiFehlt)))
    }

    @Test("Zurückstellen verschiebt den Live-Bestand, es wird nichts gelöscht")
    func testZurueckstellenVerschiebtStattZuLoeschen() async throws {
        let (speicher, basis) = try neueUmgebung()
        let id = UUID()
        let daten = bytes(0x50)
        try await speicher.schreiben(haendlerID: id, daten: daten, kantenlaenge: 512)

        #expect(await !speicher.zurueckgestelltesVorhanden())
        try await speicher.liveVerzeichnisZurueckstellen()

        #expect(await speicher.zurueckgestelltesVorhanden())
        #expect(!existiert(liveURL(basis, id)))
        #expect(try Data(contentsOf: vorherigURL(basis, id)) == daten)
        // Das Live-Verzeichnis existiert danach wieder, ist aber leer – die folgende Phase 3 legt
        // ihre Dateien hinein.
        #expect(try await speicher.vorhandeneLiveDateien().isEmpty)
    }

    @Test("Ein vorhandener Rückstellbestand aus einem früheren Fehlversuch wird nicht überschrieben")
    func testAeltererRueckstellbestandBleibtErhalten() async throws {
        let (speicher, basis) = try neueUmgebung()
        let id = UUID()
        let ersteDaten = bytes(0x60)
        try await speicher.schreiben(haendlerID: id, daten: ersteDaten, kantenlaenge: 512)
        try await speicher.liveVerzeichnisZurueckstellen()

        try await speicher.schreiben(haendlerID: id, daten: bytes(0x61), kantenlaenge: 512)
        try await speicher.liveVerzeichnisZurueckstellen()

        // Der Rückweg zeigt weiterhin auf den ältesten bekannten guten Stand.
        #expect(try Data(contentsOf: vorherigURL(basis, id)) == ersteDaten)
    }

    @Test("Der Rückstellbestand wird erst durch den ausdrücklichen Abschluss entfernt")
    func testRueckstellbestandEntfernen() async throws {
        let (speicher, basis) = try neueUmgebung()
        let id = UUID()
        try await speicher.schreiben(haendlerID: id, daten: bytes(0x70), kantenlaenge: 512)
        try await speicher.liveVerzeichnisZurueckstellen()

        try await speicher.zurueckgestelltesEntfernen()

        #expect(await !speicher.zurueckgestelltesVorhanden())
        #expect(!existiert(vorherigURL(basis, id)))
        // Ein zweiter Aufruf ohne vorhandenen Rückstellbestand ist unschädlich.
        try await speicher.zurueckgestelltesEntfernen()
    }

    // MARK: - Verzeichnisabgrenzung (Grundlage von T-33)

    @Test("Nur reguläre `<UUID>.jpg`-Dateien des Live-Verzeichnisses zählen als vorhandenes Logo")
    func testNurEigeneDateienImLiveVerzeichnis() async throws {
        let (speicher, basis) = try neueUmgebung()
        let echt = UUID()
        try await speicher.schreiben(haendlerID: echt, daten: bytes(0x80), kantenlaenge: 512)

        let liveVerzeichnis = basis.appendingPathComponent(
            DateibasierterHaendlerLogoSpeicher.liveVerzeichnisname)
        try Data("x".utf8).write(to: liveVerzeichnis.appendingPathComponent("notizen.txt"))
        try Data("x".utf8).write(to: liveVerzeichnis.appendingPathComponent("kein-uuid.jpg"))
        try FileManager.default.createDirectory(
            at: liveVerzeichnis.appendingPathComponent("\(UUID().uuidString).jpg"),
            withIntermediateDirectories: true
        )

        #expect(try await speicher.vorhandeneLiveDateien() == [echt])
    }

    @Test("Bereitgestellte und zurückgestellte Dateien zählen nie als vorhandenes Live-Logo")
    func testArbeitsverzeichnisseZaehlenNicht() async throws {
        let (speicher, _) = try neueUmgebung()
        let zurueckgestellt = UUID()
        let bereitgestellt = UUID()

        try await speicher.schreiben(haendlerID: zurueckgestellt, daten: bytes(0x90), kantenlaenge: 512)
        try await speicher.liveVerzeichnisZurueckstellen()
        let daten = bytes(0x91)
        _ = await speicher.bereitstellen([
            BereitgestelltesLogo(
                haendlerID: bereitgestellt, daten: daten, deskriptor: HaendlerLogo.fuer(daten: daten))
        ])

        #expect(try await speicher.vorhandeneLiveDateien().isEmpty)
    }
}
