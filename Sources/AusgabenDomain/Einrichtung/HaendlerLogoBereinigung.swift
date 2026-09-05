import Foundation

/// Entfernt verwaiste Händlerlogodateien beim App-Start (Matrix Abschnitt 7, T-33) – reiner
/// Domain-Orchestrator analog zu `PapierkorbBereinigung`.
///
/// „Verwaist" heißt ausschließlich: Zur UUID der Live-Datei existiert **keine** Händlerzeile mehr.
/// Der umgekehrte Fall – eine Händlerzeile mit Logo-Deskriptor, deren Datei fehlt – wird hier
/// bewusst **nicht** behandelt: Der Deskriptor ist der Anker für die Reparatur durch einen erneuten
/// Import (E-9, I-10); ihn zu löschen wäre stiller Datenverlust.
///
/// **Läuft nie unmittelbar nach einem Import.** Das ist strukturell zugesichert: Der einzige Aufruf
/// liegt im App-Start (`AusgabenApp.initialisieren()`), der Importpfad ruft die Bereinigung nicht
/// auf. Zusätzlich setzt sie aus, solange ein zurückgestellter Bestand (`Haendlerlogos.vorherig/`)
/// existiert – dann ist ein Import unvollständig geblieben und der Bestand noch in Reparatur.
///
/// **Dieses Aussetzen ist befristet, nicht dauerhaft (Opus-Review-Befund B-8).** Früher konnte ein
/// verbliebenes `.vorherig/` die Bereinigung unbemerkt für immer stilllegen: Nur ein vollständig
/// erfolgreicher Wiederherstellungsimport räumte es, ein Zusammenführen nie. Seit dem
/// Logo-Importabschluss gilt die Regel aus `HaendlerLogoStartpruefung`: Der Rückstellbestand wird
/// genau so lange aufbewahrt, wie mindestens eine Händlerzeile mit Logo-Deskriptor keine gültige
/// Datei hat, und sonst beim nächsten Start entfernt. Weil die Startprüfung **vor** dieser
/// Bereinigung läuft, ist das Aussetzen damit an einen sichtbar berichteten, reparierbaren Zustand
/// gebunden statt an einen stillen Dauerzustand.
///
/// Die Arbeitsverzeichnisse `.eingehend/` und `.vorherig/` kann sie ohnehin nicht erfassen:
/// `HaendlerLogoSpeicher.vorhandeneLiveDateien()` liest ausschließlich reguläre `<UUID>.jpg`-Dateien
/// direkt im Live-Verzeichnis.
public struct HaendlerLogoBereinigung: Sendable {
    public enum Ergebnis: Equatable, Sendable {
        case bereinigt(anzahl: Int)
        /// Ein Import ist unvollständig geblieben; es wird nichts entfernt.
        case uebersprungen
    }

    public init() {}

    /// Vergleicht die vorhandenen Live-Logodateien mit dem tatsächlichen Händlerbestand und entfernt
    /// die Dateien ohne zugehörige Zeile.
    ///
    /// Der Händlerbestand wird hier frisch geladen (einschließlich archivierter Händler – ein
    /// archivierter Händler behält sein Logo, Matrix Abschnitt 7). Ein von außen übergebener,
    /// womöglich veralteter Schnappschuss könnte eine gerade angelegte Händlerzeile übersehen und
    /// deren frisch geschriebene Datei löschen.
    ///
    /// Ein fehlschlagendes Einzellöschen bricht den Lauf nicht ab; der zuerst aufgetretene Fehler
    /// wird nach Abschluss weitergereicht (Muster wie `PapierkorbBereinigung`).
    @discardableResult
    public func bereinigen(
        haendlerRepository: any HaendlerRepository,
        logoSpeicher: any HaendlerLogoSpeicher
    ) async throws -> Ergebnis {
        guard await !logoSpeicher.zurueckgestelltesVorhanden() else { return .uebersprungen }

        let vorhandene = try await logoSpeicher.vorhandeneLiveDateien()
        guard !vorhandene.isEmpty else { return .bereinigt(anzahl: 0) }

        let bekannteIDs = Set(
            try await haendlerRepository.alle(einschliesslichArchivierter: true).map(\.metadaten.id)
        )
        let verwaiste = vorhandene.subtracting(bekannteIDs)

        var anzahlEntfernt = 0
        var ersterFehler: (any Error)?
        for haendlerID in verwaiste {
            do {
                try await logoSpeicher.entfernen(haendlerID: haendlerID)
                anzahlEntfernt += 1
            } catch {
                if ersterFehler == nil { ersterFehler = error }
            }
        }
        if let ersterFehler { throw ersterFehler }
        return .bereinigt(anzahl: anzahlEntfernt)
    }
}
