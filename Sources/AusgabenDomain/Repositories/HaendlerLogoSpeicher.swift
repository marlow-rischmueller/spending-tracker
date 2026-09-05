import Foundation

/// Ergebnis der Prüfung einer einzelnen Live-Logodatei gegen ihren Deskriptor (E-7, E-9 Phase 4).
///
/// Bewusst ein nicht werfender Befund statt eines `throws`: Sowohl die Anzeige (Fallbackkette E-7)
/// als auch der abschließende Import-Abgleich prüfen viele Händler nacheinander und müssen dabei
/// **jeden** Fall benennen können, statt beim ersten Fehler abzubrechen.
public enum LogoBefund: Equatable, Sendable {
    /// Datei vorhanden, lesbar und prüfsummenrichtig.
    case gueltig
    case fehlt
    case pruefsummeAbweichend
    /// Datei vorhanden, aber nicht lesbar (Rechte, Beschädigung des Dateisystems).
    case nichtLesbar

    /// I-7/E-7: Nur `.gueltig` berechtigt zur Anzeige des Logos; jeder andere Befund fällt auf Symbol
    /// bzw. Ersatzsymbol zurück, **ohne** den Datensatz zu verändern.
    public var istGueltig: Bool { self == .gueltig }
}

/// Art eines Dateifehlers rund um Händlerlogos.
///
/// `Equatable`/`Sendable`, damit ein Import-Bericht (E-9 Phase 4) als Wert geprüft werden kann und
/// nicht nur als Zeichenkette – ein Test kann so belegen, dass **alle** betroffenen Händler mit dem
/// jeweils richtigen Grund gemeldet werden, nicht nur der erste.
public enum LogoDateiFehlerArt: Equatable, Sendable {
    case dateiFehlt
    case pruefsummeAbweichend
    case nichtLesbar
    case nichtSchreibbar
    case zuGross(byteGroesse: Int)
    case formatUngueltig(format: String)
    case kantenlaengeUngueltig(kantenlaenge: Int)
    /// Import (P9.1 Schritt 8): Die Sicherungsdatei enthält mehrere Logo-Einträge für denselben
    /// Händler. Welcher gälte, wäre reine Reihenfolgenfrage – deshalb wird keiner übernommen.
    case doppelterEintrag
    /// Import: Der Logo-Eintrag verweist auf eine Händler-ID, die die Sicherungsdatei nicht kennt.
    case unbekannterHaendler
    /// Import: Das Base64-Feld ließ sich nicht dekodieren.
    case ungueltigeDaten
}

/// Ein Dateifehler, immer einem Händler zugeordnet.
public struct LogoDateiFehler: Equatable, Sendable, Error {
    public let haendlerID: UUID
    public let art: LogoDateiFehlerArt

    public init(haendlerID: UUID, art: LogoDateiFehlerArt) {
        self.haendlerID = haendlerID
        self.art = art
    }
}

extension LogoDateiFehler: LocalizedError {
    public var errorDescription: String? {
        switch art {
        case .dateiFehlt:
            return "Die Logodatei fehlt."
        case .pruefsummeAbweichend:
            return "Die Logodatei stimmt nicht mit den gespeicherten Angaben überein."
        case .nichtLesbar:
            return "Die Logodatei konnte nicht gelesen werden."
        case .nichtSchreibbar:
            return "Die Logodatei konnte nicht geschrieben werden."
        case .zuGross(let byteGroesse):
            let grenzeKB = HaendlerLogo.maximaleByteGroesse / 1024
            return "Das Logo ist mit \(byteGroesse / 1024) KB größer als die zulässigen \(grenzeKB) KB."
        case .formatUngueltig(let format):
            return "Das Logo hat das nicht unterstützte Format „\(format)“."
        case .kantenlaengeUngueltig(let kantenlaenge):
            return "Das Logo hat eine Kantenlänge von \(kantenlaenge) Pixeln statt der erwarteten "
                + "\(HaendlerLogo.standardKantenlaenge) Pixel."
        case .doppelterEintrag:
            return "Die Sicherung enthält für diesen Händler mehrere Logos; es wurde keines übernommen."
        case .unbekannterHaendler:
            return "Die Sicherung enthält ein Logo zu einem Händler, den sie selbst nicht enthält."
        case .ungueltigeDaten:
            return "Die Logodaten in der Sicherung sind beschädigt und konnten nicht gelesen werden."
        }
    }
}

/// Ein für den Import bereitzustellendes Logo (E-9 Phase 1): die Bytes und der Deskriptor, gegen den
/// sie verifiziert werden.
public struct BereitgestelltesLogo: Equatable, Sendable {
    public let haendlerID: UUID
    public let daten: Data
    public let deskriptor: HaendlerLogo

    public init(haendlerID: UUID, daten: Data, deskriptor: HaendlerLogo) {
        self.haendlerID = haendlerID
        self.daten = daten
        self.deskriptor = deskriptor
    }
}

/// Verwaltet die Logodateien der Händler außerhalb der Datenbank (E-3, E-9, ADR-008 §4.3).
///
/// Getrennt von den Repository-Protokollen und ohne SwiftData-Bezug – dieselbe Linie wie
/// `SicherungsVerwaltung` (ADR-007 §4.3/§6): Die Bytes liegen im Dateisystem, damit
/// `HaendlerRepository.alle(...)` – aufgerufen von Filterleiste, Auswertung und Export – niemals
/// Bilddaten materialisiert (K14, T-35).
///
/// **Der Speicher ist die einzige Stelle, die Logodateien anfasst.** Er berechnet jede Prüfsumme
/// selbst, schreibt ausschließlich atomar und legt die Dateien mit der Schutzklasse `.complete` ab.
/// Kein Aufrufer konstruiert einen `HaendlerLogo`-Deskriptor eigenhändig; er entsteht immer als
/// Rückgabewert von `schreiben(...)`.
///
/// **Drei Verzeichnisse, fest definiert** (Matrix Abschnitt 7, E-9):
///
/// - `Haendlerlogos/` – der Live-Bestand, einzige Quelle für Anzeige und Export,
/// - `Haendlerlogos.eingehend/` – Phase 1 eines Imports: bereits verifizierte eingehende Bytes,
/// - `Haendlerlogos.vorherig/` – Phase 3/4: der vor einer vollständigen Wiederherstellung
///   **verschobene** (nicht gelöschte) Live-Bestand.
public protocol HaendlerLogoSpeicher: Sendable {

    // MARK: - Live-Bestand

    /// Liest die Live-Logodatei und prüft sie gegen `deskriptor`.
    ///
    /// - Throws: `LogoDateiFehler` mit `.dateiFehlt`, `.nichtLesbar` oder `.pruefsummeAbweichend`.
    ///   Es gibt bewusst keinen ungeprüften Lesepfad – jede angezeigte oder exportierte Byte-Folge
    ///   ist gegen ihre Prüfsumme belegt.
    func lesen(haendlerID: UUID, deskriptor: HaendlerLogo) async throws -> Data

    /// Schreibt `daten` atomar als Live-Logodatei und liefert den zugehörigen Deskriptor.
    ///
    /// Der Austausch ist atomar: Schlägt er fehl, bleibt eine zuvor vorhandene Datei unverändert
    /// erhalten. Die Prüfsumme wird über die übergebenen Bytes berechnet, `format` ist fest
    /// `HaendlerLogo.formatJpeg`.
    ///
    /// - Throws: `LogoDateiFehler` mit `.zuGross`, `.kantenlaengeUngueltig` oder `.nichtSchreibbar`.
    @discardableResult
    func schreiben(haendlerID: UUID, daten: Data, kantenlaenge: Int) async throws -> HaendlerLogo

    /// Entfernt die Live-Logodatei. Idempotent: Eine nicht vorhandene Datei ist kein Fehler.
    func entfernen(haendlerID: UUID) async throws

    /// Die Händler-IDs aller regulären Dateien **direkt** im Live-Verzeichnis – Grundlage der
    /// Verwaisten-Bereinigung (T-33). Unterverzeichnisse und fremde Dateinamen bleiben unberücksichtigt.
    func vorhandeneLiveDateien() async throws -> Set<UUID>

    /// Nicht werfende Prüfung einer Live-Datei gegen ihren Deskriptor (E-7, E-9 Phase 4).
    func befund(haendlerID: UUID, deskriptor: HaendlerLogo) async -> LogoBefund

    // MARK: - Importphasen (E-9)

    /// **Phase 1.** Schreibt alle eingehenden Bytes nach `Haendlerlogos.eingehend/` und verifiziert
    /// jede Datei einzeln – Format, Kantenlänge, Größe und, nach erneutem Lesen vom Datenträger, die
    /// Prüfsumme.
    ///
    /// Sammelt **alle** Fehler und bricht nie beim ersten ab. Der Live-Bestand und die Datenbank
    /// bleiben unberührt. Eine Datei, deren Bereitstellung fehlschlägt, liegt danach nicht in
    /// `.eingehend/` – sie kann in Phase 3 also nicht versehentlich übernommen werden.
    func bereitstellen(_ logos: [BereitgestelltesLogo]) async -> [LogoDateiFehler]

    /// Verwirft alle bereitgestellten Dateien (Abbruch vor dem Datenbank-Commit, E-9). Der
    /// Live-Bestand bleibt unverändert.
    func bereitgestellteVerwerfen() async

    /// **Phase 3.** Übernimmt die bereitgestellten Dateien der genannten Händler je einzeln und
    /// atomar in den Live-Bestand. Sammelt alle Fehler.
    ///
    /// Nur die hier genannten IDs werden übernommen – beim Zusammenführen ausschließlich die der
    /// tatsächlich gewinnenden Händlerfassungen (E-8). Nicht genannte bereitgestellte Dateien werden
    /// verworfen und erzeugen keine Live-Datei.
    func uebernehmen(haendlerIDs: [UUID]) async -> [LogoDateiFehler]

    /// **Phase 3, Modus „vollständig wiederherstellen".** Verschiebt den gesamten Live-Bestand nach
    /// `Haendlerlogos.vorherig/` – verschieben, nicht löschen, damit ein Teilfehler den vorherigen
    /// Bestand nicht vernichtet.
    func liveVerzeichnisZurueckstellen() async throws

    /// **Phase 4.** Entfernt den zurückgestellten Bestand endgültig – ausschließlich nach
    /// vollständigem Erfolg des Abgleichs.
    func zurueckgestelltesEntfernen() async throws

    /// Ob ein zurückgestellter Bestand existiert. Solange das gilt, ist ein Import unvollständig
    /// geblieben; die Verwaisten-Bereinigung setzt in diesem Fall aus (T-33).
    func zurueckgestelltesVorhanden() async -> Bool
}
