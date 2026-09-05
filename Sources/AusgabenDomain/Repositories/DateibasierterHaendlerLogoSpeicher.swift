import Foundation

/// Dateibasierte Standardimplementierung von `HaendlerLogoSpeicher` – ausschließlich
/// `Foundation`/`FileManager`, keine SwiftData- und keine UIKit-Abhängigkeit. Dadurch ist der
/// gesamte Dateilebenszyklus ohne Simulator und ohne Datenbank prüfbar (dieselbe Linie wie
/// `DateibasierteSicherungsVerwaltung`, ADR-007 §6).
///
/// Als `actor`, weil die drei Verzeichnisse keine Transaktionsgarantie tragen: Ein Import (Phasen 1
/// und 3) und eine gleichzeitige Anzeige oder Bereinigung dürfen sich nicht verschränken.
///
/// Produktiv zeigt `basisverzeichnis` auf `Application Support/`, in Tests und im isolierten
/// UI-Test-Speicher auf ein temporäres Verzeichnis.
public actor DateibasierterHaendlerLogoSpeicher: HaendlerLogoSpeicher {
    public static let liveVerzeichnisname = "Haendlerlogos"
    public static let eingehendVerzeichnisname = "Haendlerlogos.eingehend"
    public static let vorherigVerzeichnisname = "Haendlerlogos.vorherig"
    /// Fest, weil `format` fest `jpeg` ist (E-5).
    public static let dateiendung = "jpg"

    /// Schreiboptionen für jede Logodatei.
    ///
    /// `.atomic` schreibt in eine Nachbardatei und benennt sie um – schlägt der Vorgang fehl, bleibt
    /// eine vorhandene Datei unverändert erhalten. `.completeFileProtection` setzt die von ADR-008
    /// §4.3 verlangte Schutzklasse `.complete` unmittelbar beim Schreiben, nicht erst nachträglich;
    /// sonst läge die Datei kurzzeitig ungeschützt vor.
    ///
    /// **Die Schutzklasse gibt es nur auf iOS.** Auf macOS – wo ausschließlich die SwiftPM-Tests
    /// laufen – lehnt Foundation sowohl die Schreiboption als auch das gleichnamige
    /// Verzeichnisattribut ab (`NSCocoaErrorDomain` 513, „Operation not permitted"), und **jeder**
    /// Schreibvorgang in ein so angelegtes Verzeichnis schlüge fehl. Der Produktivpfad ist iOS und
    /// trägt die Schutzklasse; die Atomarität gilt auf beiden Plattformen und wird deshalb auf
    /// beiden geprüft.
    private static var schreiboptionen: Data.WritingOptions {
        #if os(iOS)
            return [.atomic, .completeFileProtection]
        #else
            return [.atomic]
        #endif
    }

    /// Attribute für die drei Verzeichnisse – auf iOS die Schutzklasse `.complete`, sonst keine
    /// (siehe `schreiboptionen`).
    private static var verzeichnisattribute: [FileAttributeKey: Any]? {
        #if os(iOS)
            return [.protectionKey: FileProtectionType.complete]
        #else
            return nil
        #endif
    }

    private let live: URL
    private let eingehend: URL
    private let vorherig: URL
    private let dateiverwaltung = FileManager.default

    /// Legt das Live-Verzeichnis an. `.eingehend/` und `.vorherig/` entstehen erst, wenn sie
    /// gebraucht werden – ihr bloßes Vorhandensein ist ein Zustandssignal (`zurueckgestelltesVorhanden()`),
    /// das nicht schon durch die Initialisierung wahr werden darf.
    public init(basisverzeichnis: URL) throws {
        self.live = basisverzeichnis.appendingPathComponent(Self.liveVerzeichnisname)
        self.eingehend = basisverzeichnis.appendingPathComponent(Self.eingehendVerzeichnisname)
        self.vorherig = basisverzeichnis.appendingPathComponent(Self.vorherigVerzeichnisname)
        try Self.verzeichnisAnlegen(live)
    }

    // MARK: - Live-Bestand

    public func lesen(haendlerID: UUID, deskriptor: HaendlerLogo) throws -> Data {
        let url = liveURL(haendlerID)
        guard dateiverwaltung.fileExists(atPath: url.path) else {
            throw LogoDateiFehler(haendlerID: haendlerID, art: .dateiFehlt)
        }
        guard let daten = try? Data(contentsOf: url) else {
            throw LogoDateiFehler(haendlerID: haendlerID, art: .nichtLesbar)
        }
        guard deskriptor.passtZu(daten: daten) else {
            throw LogoDateiFehler(haendlerID: haendlerID, art: .pruefsummeAbweichend)
        }
        return daten
    }

    @discardableResult
    public func schreiben(haendlerID: UUID, daten: Data, kantenlaenge: Int) throws -> HaendlerLogo {
        try pruefeGrenzen(
            haendlerID: haendlerID,
            daten: daten,
            format: HaendlerLogo.formatJpeg,
            kantenlaenge: kantenlaenge
        )
        try Self.verzeichnisAnlegen(live)
        do {
            try daten.write(to: liveURL(haendlerID), options: Self.schreiboptionen)
        } catch {
            throw LogoDateiFehler(haendlerID: haendlerID, art: .nichtSchreibbar)
        }
        let deskriptor = HaendlerLogo.fuer(daten: daten, kantenlaenge: kantenlaenge)
        // Der Deskriptor darf erst dann fachlich wirksam werden, wenn die passende Datei
        // tatsächlich prüfsummenrichtig auf dem Datenträger liegt (Schritt-7-Datenintegrität). Eine
        // nur im Speicher berechnete Prüfsumme belegt das nicht.
        guard befund(haendlerID: haendlerID, deskriptor: deskriptor).istGueltig else {
            throw LogoDateiFehler(haendlerID: haendlerID, art: .nichtSchreibbar)
        }
        return deskriptor
    }

    public func entfernen(haendlerID: UUID) throws {
        let url = liveURL(haendlerID)
        guard dateiverwaltung.fileExists(atPath: url.path) else { return }
        do {
            try dateiverwaltung.removeItem(at: url)
        } catch {
            throw LogoDateiFehler(haendlerID: haendlerID, art: .nichtSchreibbar)
        }
    }

    public func vorhandeneLiveDateien() throws -> Set<UUID> {
        Self.haendlerIDs(in: live, dateiverwaltung: dateiverwaltung)
    }

    public func befund(haendlerID: UUID, deskriptor: HaendlerLogo) -> LogoBefund {
        let url = liveURL(haendlerID)
        guard dateiverwaltung.fileExists(atPath: url.path) else { return .fehlt }
        guard let daten = try? Data(contentsOf: url) else { return .nichtLesbar }
        return deskriptor.passtZu(daten: daten) ? .gueltig : .pruefsummeAbweichend
    }

    // MARK: - Importphasen (E-9)

    public func bereitstellen(_ logos: [BereitgestelltesLogo]) -> [LogoDateiFehler] {
        var fehler: [LogoDateiFehler] = []
        do {
            try Self.verzeichnisAnlegen(eingehend)
        } catch {
            // Ohne Arbeitsverzeichnis ist keine einzige Bereitstellung möglich – jedes Logo wird
            // einzeln gemeldet, damit der Bericht auch in diesem Fall vollständig ist.
            return logos.map { LogoDateiFehler(haendlerID: $0.haendlerID, art: .nichtSchreibbar) }
        }
        for logo in logos {
            do {
                try pruefeGrenzen(
                    haendlerID: logo.haendlerID,
                    daten: logo.daten,
                    format: logo.deskriptor.format,
                    kantenlaenge: logo.deskriptor.kantenlaenge
                )
                guard logo.deskriptor.passtZu(daten: logo.daten) else {
                    throw LogoDateiFehler(haendlerID: logo.haendlerID, art: .pruefsummeAbweichend)
                }
                let url = eingehendURL(logo.haendlerID)
                do {
                    try logo.daten.write(to: url, options: Self.schreiboptionen)
                } catch {
                    throw LogoDateiFehler(haendlerID: logo.haendlerID, art: .nichtSchreibbar)
                }
                // Erneut vom Datenträger lesen: Eine nur im Speicher berechnete Prüfsumme belegt
                // nicht, dass die Datei tatsächlich vollständig und korrekt geschrieben wurde.
                guard let geschrieben = try? Data(contentsOf: url) else {
                    throw LogoDateiFehler(haendlerID: logo.haendlerID, art: .nichtLesbar)
                }
                guard logo.deskriptor.passtZu(daten: geschrieben) else {
                    throw LogoDateiFehler(haendlerID: logo.haendlerID, art: .pruefsummeAbweichend)
                }
            } catch let einzelfehler as LogoDateiFehler {
                // Eine fehlgeschlagene Bereitstellung darf keine halbe Datei in `.eingehend/`
                // hinterlassen – sonst könnte Phase 3 sie übernehmen.
                try? dateiverwaltung.removeItem(at: eingehendURL(logo.haendlerID))
                fehler.append(einzelfehler)
            } catch {
                try? dateiverwaltung.removeItem(at: eingehendURL(logo.haendlerID))
                fehler.append(LogoDateiFehler(haendlerID: logo.haendlerID, art: .nichtSchreibbar))
            }
        }
        return fehler
    }

    public func bereitgestellteVerwerfen() {
        try? dateiverwaltung.removeItem(at: eingehend)
    }

    public func uebernehmen(haendlerIDs: [UUID]) -> [LogoDateiFehler] {
        var fehler: [LogoDateiFehler] = []
        do {
            try Self.verzeichnisAnlegen(live)
        } catch {
            return haendlerIDs.map { LogoDateiFehler(haendlerID: $0, art: .nichtSchreibbar) }
        }
        for haendlerID in haendlerIDs {
            let quelle = eingehendURL(haendlerID)
            guard dateiverwaltung.fileExists(atPath: quelle.path) else {
                fehler.append(LogoDateiFehler(haendlerID: haendlerID, art: .dateiFehlt))
                continue
            }
            let ziel = liveURL(haendlerID)
            do {
                if dateiverwaltung.fileExists(atPath: ziel.path) {
                    // `replaceItemAt` tauscht atomar aus und stellt bei einem Fehlschlag die
                    // vorherige Datei wieder her – die Live-Datei ist nie halb ersetzt.
                    _ = try dateiverwaltung.replaceItemAt(ziel, withItemAt: quelle)
                } else {
                    try dateiverwaltung.moveItem(at: quelle, to: ziel)
                }
            } catch {
                fehler.append(LogoDateiFehler(haendlerID: haendlerID, art: .nichtSchreibbar))
            }
        }
        // Alles, was nicht ausdrücklich genannt wurde (beim Zusammenführen die Dateien der
        // Verliererfassungen, E-8), wird verworfen und erzeugt damit keine stille Live-Datei.
        bereitgestellteVerwerfen()
        return fehler
    }

    public func liveVerzeichnisZurueckstellen() throws {
        try Self.verzeichnisAnlegen(live)
        let liveDateien = Self.haendlerIDs(in: live, dateiverwaltung: dateiverwaltung)
        // Ohne Live-Dateien gibt es nichts zurückzustellen – und dann entsteht auch **kein** leeres
        // `.vorherig/`. Andernfalls meldete `zurueckgestelltesVorhanden()` einen Rückweg, den es gar
        // nicht gibt, und die Verwaisten-Bereinigung setzte grundlos aus.
        guard !liveDateien.isEmpty else { return }

        try Self.verzeichnisAnlegen(vorherig)
        for haendlerID in liveDateien {
            let ziel = vorherig.appendingPathComponent(dateiname(haendlerID))
            guard !dateiverwaltung.fileExists(atPath: ziel.path) else {
                // **Namenskollision** (Opus-Review-Befund B-10). Ein bereits vorhandenes `.vorherig/`
                // stammt aus einem früheren, unvollständig gebliebenen Import; sein Eintrag ist der
                // ältere und damit der letzte vollständig bekannte Stand vor jenem Import. Er gewinnt
                // und wird nicht überschrieben – sonst vernichtete der zweite Fehlversuch genau den
                // Bestand, den der erste gerettet hat.
                //
                // Die kollidierende Live-Datei wird dabei **nicht gelöscht**, sondern bleibt liegen.
                // Sie stammt aus dem unfertigen Zwischenstand jenes ersten Imports. Drei Fälle sind
                // danach möglich (Opus-Nachprüfung N-5 – die frühere Aufzählung nannte nur die
                // ersten beiden und beanspruchte dennoch Vollständigkeit):
                //
                // 1. Die Händlerzeile trägt nach dem Import denselben Deskriptor – dann überschreibt
                //    Phase 3 die Datei unmittelbar.
                // 2. Die Händlerzeile gibt es nicht mehr – dann ist die Datei verwaist und wird von
                //    der Bereinigung erfasst.
                // 3. Die Händlerzeile existiert weiter, trägt aber **keinen** Logo-Deskriptor mehr –
                //    dann bleibt die Datei dauerhaft liegen: Phase 3 kennt sie nicht, und die
                //    Bereinigung erfasst sie nicht, weil deren UUID zu einem bekannten Händler
                //    gehört. Das ist folgenlos, aber nicht schön: Kein Codepfad liest eine Datei ohne
                //    Deskriptor, es kann also weder ein falsches Bild angezeigt noch eines exportiert
                //    werden. Ein Aufräumen dieses Falls ist als Folgearbeit vermerkt.
                //
                // Verloren geht in keinem der drei Fälle etwas: Gelöscht wird hier nichts mehr.
                continue
            }
            try dateiverwaltung.moveItem(at: liveURL(haendlerID), to: ziel)
        }
    }

    public func zurueckgestelltesEntfernen() throws {
        guard dateiverwaltung.fileExists(atPath: vorherig.path) else { return }
        try dateiverwaltung.removeItem(at: vorherig)
    }

    public func zurueckgestelltesVorhanden() -> Bool {
        dateiverwaltung.fileExists(atPath: vorherig.path)
    }

    // MARK: - Intern

    private func pruefeGrenzen(haendlerID: UUID, daten: Data, format: String, kantenlaenge: Int) throws {
        guard format == HaendlerLogo.formatJpeg else {
            throw LogoDateiFehler(haendlerID: haendlerID, art: .formatUngueltig(format: format))
        }
        guard kantenlaenge == HaendlerLogo.standardKantenlaenge else {
            throw LogoDateiFehler(haendlerID: haendlerID, art: .kantenlaengeUngueltig(kantenlaenge: kantenlaenge))
        }
        guard daten.count <= HaendlerLogo.maximaleByteGroesse else {
            throw LogoDateiFehler(haendlerID: haendlerID, art: .zuGross(byteGroesse: daten.count))
        }
    }

    private func dateiname(_ haendlerID: UUID) -> String {
        "\(haendlerID.uuidString).\(Self.dateiendung)"
    }

    private func liveURL(_ haendlerID: UUID) -> URL {
        live.appendingPathComponent(dateiname(haendlerID))
    }

    private func eingehendURL(_ haendlerID: UUID) -> URL {
        eingehend.appendingPathComponent(dateiname(haendlerID))
    }

    private static func verzeichnisAnlegen(_ url: URL) throws {
        try FileManager.default.createDirectory(
            at: url,
            withIntermediateDirectories: true,
            attributes: verzeichnisattribute
        )
    }

    /// Die Händler-IDs aller regulären Dateien **direkt** in `verzeichnis`.
    ///
    /// `.skipsSubdirectoryDescendants` und die Beschränkung auf Dateinamen der Form
    /// `<UUID>.jpg` sind die strukturelle Zusicherung aus T-33: Die Verwaisten-Bereinigung kann kein
    /// Arbeitsverzeichnis und keine fremde Datei erfassen, weil sie beides gar nicht erst sieht.
    private static func haendlerIDs(in verzeichnis: URL, dateiverwaltung: FileManager) -> Set<UUID> {
        guard
            let inhalt = try? dateiverwaltung.contentsOfDirectory(
                at: verzeichnis,
                includingPropertiesForKeys: [.isRegularFileKey],
                options: [.skipsSubdirectoryDescendants, .skipsHiddenFiles]
            )
        else { return [] }
        var ids: Set<UUID> = []
        for url in inhalt {
            guard url.pathExtension == Self.dateiendung else { continue }
            guard (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { continue }
            guard let id = UUID(uuidString: url.deletingPathExtension().lastPathComponent) else { continue }
            ids.insert(id)
        }
        return ids
    }
}
