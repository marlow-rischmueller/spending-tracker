import Foundation

/// Fehler bei `AusgabeErfassung.speichern(...)`.
public enum AusgabeErfassungFehler: Error, Equatable, Sendable {
    /// `neuerHaendler` wurde übergeben, aber `ausgabe.haendlerID` verweist nicht auf dessen ID – ein
    /// Vertragsbruch des Aufrufers (siehe Protokolldokumentation), kein regulärer fachlicher
    /// Fehlerfall, der einer Person angezeigt werden müsste.
    case haendlerIDStimmtNichtUeberein
    /// `neuerHaendler` wurde übergeben, aber es existiert bereits eine Händler-Zeile mit derselben ID
    /// – ein weiterer Vertragsbruch des Aufrufers (`neuerHaendler` muss stets eine Neuanlage sein,
    /// siehe Protokolldokumentation), kein regulärer fachlicher Fehlerfall.
    case haendlerExistiertBereits
}

extension AusgabeErfassungFehler: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .haendlerIDStimmtNichtUeberein:
            return "Die Ausgabe verweist nicht auf den übergebenen neuen Händler."
        case .haendlerExistiertBereits:
            return "Der übergebene neue Händler ist bereits gespeichert."
        }
    }
}

/// Speichert eine Ausgabe und optional einen dabei neu angelegten Händler gemeinsam in einer
/// atomaren Operation (F-02, F-05, F-09).
///
/// Eng auf den P5-Anwendungsfall zugeschnitten – wie schon `ErsteinrichtungAbschluss` (P4) bewusst
/// **keine** generische Mehr-Entitäten-/Mehr-Repository-Transaktionsschnittstelle; siehe
/// `repository-vertraege.md`, „Bewusst zurückgestellt: geräteübergreifende
/// Transaktionsschnittstelle". Vor dieser Operation speicherte `ErfassungDetailAnsicht` einen
/// freitextlich eingetragenen neuen Händler und die Ausgabe über zwei getrennte
/// `speichern(_:heute:)`-Aufrufe auf `HaendlerRepository` und `AusgabeRepository`: Schlug der zweite
/// Aufruf fehl, blieb der bereits gespeicherte Händler dauerhaft unreferenziert zurück
/// (Opus-Review-Befund B-4, P5-Nachbesserung). Diese Operation schließt genau diese Lücke, ohne eine
/// über P5 hinausgehende Transaktionsarchitektur vorwegzunehmen.
///
/// K12 bleibt unberührt: Die Operation selbst entscheidet nicht, ob ein neuer Händler entsteht – das
/// legt ausschließlich der Aufrufer fest, indem `neuerHaendler` nur übergeben wird, wenn die Person
/// keinen bestehenden Vorschlag ausgewählt hat („Kein Codepfad darf einen bestehenden Händler ohne
/// diese Entscheidung zuordnen").
public protocol AusgabeErfassung: Sendable {
    /// Speichert `ausgabe` (Neuanlage oder Aktualisierung, unterschieden über `metadaten.id`) und,
    /// falls übergeben, `neuerHaendler` als neue Händler-Zeile – beides in derselben Transaktion.
    /// Schlägt der Schreibvorgang fehl, bleiben weder der Händler noch die Ausgabe noch der
    /// fortgeschriebene `Installationszustand.lokalerZaehler` verändert.
    ///
    /// - Parameter neuerHaendler: `nil`, wenn kein neuer Händler entsteht (kein Händlerbezug oder ein
    ///   über einen Vorschlag ausgewählter, bereits bestehender Händler). Andernfalls muss
    ///   `ausgabe.haendlerID == neuerHaendler.metadaten.id` gelten – `neuerHaendler` ist dabei stets
    ///   eine noch nicht gespeicherte Neuanlage, niemals eine Aktualisierung eines bestehenden
    ///   Händlers.
    /// - Throws: `AusgabeErfassungFehler.haendlerIDStimmtNichtUeberein`, wenn diese Zusicherung
    ///   verletzt ist, `AusgabeErfassungFehler.haendlerExistiertBereits`, wenn unter
    ///   `neuerHaendler.metadaten.id` bereits eine Händler-Zeile existiert, oder
    ///   `HaendlerSpeichernFehler.standardKategorieUnbekannt`, wenn `neuerHaendler` eine
    ///   `standardKategorieID` führt, zu der keine Kategorie existiert (P9.1, E-1 – dieselbe Zusicherung
    ///   wie in `HaendlerRepository.speichern(_:heute:)`, hier nötig, weil dies der zweite Schreibpfad
    ///   für Händlerzeilen ist). Alle drei Prüfungen laufen **vor** jeder Kontextmutation und vor jeder
    ///   Metadatenvergabe: Bei einer ungültigen Referenz entsteht weder eine Ausgabe noch ein Händler
    ///   noch eine Fortschreibung des `Installationszustand.lokalerZaehler`.
    /// - Returns: Die gespeicherte Ausgabe mit den von der Repository-Schicht vergebenen Metadaten.
    @discardableResult
    func speichern(_ ausgabe: Ausgabe, neuerHaendler: Haendler?, heute: Kalendertag) async throws -> Ausgabe
}
