import AusgabenDomain
import SwiftUI

/// Zusammengefasster Zugriff auf die für die Oberfläche benötigten Stammdaten-Repositories.
///
/// Bündelt Protokoll-Referenzen statt einer Bindung an `SwiftDataSpeicher`, damit Ansichten
/// (`VerwaltungAnsicht`, `EinrichtungAnsicht`, `ErfassungAnsicht`, `AusgabenListeAnsicht`) gegen die
/// in `AusgabenDomain` definierten Verträge programmieren, nicht gegen die konkrete
/// SwiftData-Implementierung (ADR-003).
struct AppRepositories: Sendable {
    let kategorien: any KategorieRepository
    let unterkategorien: any UnterkategorieRepository
    let zahlungsquellen: any ZahlungsquelleRepository
    /// Seit P5: Erfassung, Bearbeiten und Auflisten von Ausgaben (F-02, F-09, F-20).
    let ausgaben: any AusgabeRepository
    /// Seit P5: Händler-Vorschläge beim Erfassen (F-05).
    let haendler: any HaendlerRepository
    /// Seit P5-Nachbesserung: atomares Speichern einer Ausgabe mit optional neu angelegtem Händler
    /// (F-02, F-05, F-09) – siehe `AusgabeErfassung`.
    let ausgabeErfassung: any AusgabeErfassung
    /// Atomarer Abschluss der Ersteinrichtung (F-01) – siehe `ErsteinrichtungAbschluss`.
    let ersteinrichtungAbschluss: any ErsteinrichtungAbschluss
    /// Seit P6: Grabsteine endgültig gelöschter Ausgaben (F-10) – siehe `GrabsteinRepository`.
    let grabsteine: any GrabsteinRepository
    /// Seit P6: `geraeteID` für den Sicherungskopf (ADR-007 §4.1) – siehe `InstallationszustandSpeicher`.
    let installationszustand: any InstallationszustandSpeicher
    /// Seit P6: atomarer Import-Schreibvorgang (F-21) – siehe `ImportSchreiber`.
    let importSchreiber: any ImportSchreiber
    /// Seit P6: lokale Sicherungsstände (F-22) – siehe `SicherungsVerwaltung`.
    let sicherungsVerwaltung: any SicherungsVerwaltung
    /// Seit P7: wiederkehrende Ausgaben (F-11 bis F-16) – die eigentliche Regelverwaltungs-UI folgt
    /// erst in P8 (Entscheidung 10 der P7-Akzeptanzmatrix); die Repositories liegen hier bereits für
    /// die spätere Oberfläche bereit.
    let wiederholungsSerien: any WiederholungsSerieRepository
    let wiederholungsRegelVersionen: any WiederholungsRegelVersionRepository
    let wiederholungsVorkommnisse: any WiederholungsVorkommnisRepository
    let wiederholungspausen: any WiederholungspauseRepository
    /// Atomarer Abschluss einer Regeländerung/-anlage mit anschließendem vollständigem Erzeugungslauf
    /// über dieselbe app-weit geteilte `WiederholungsErzeugungsLauf`-Instanz wie die automatischen
    /// Auslöser (`WiederholungsErzeugungsAusloeser`) – siehe `WiederholungsRegelverwaltung`.
    let wiederholungsRegelverwaltung: WiederholungsRegelverwaltung
    let wiederholungsAusnahmeBearbeitung: any WiederholungsAusnahmeBearbeitung
}

private struct AppRepositoriesKey: EnvironmentKey {
    static let defaultValue: AppRepositories? = nil
}

extension EnvironmentValues {
    /// `nil`, solange die Persistenz noch nicht initialisiert ist (`AusgabenApp`) oder in
    /// SwiftUI-Previews ohne echte Verdrahtung.
    var appRepositories: AppRepositories? {
        get { self[AppRepositoriesKey.self] }
        set { self[AppRepositoriesKey.self] = newValue }
    }
}
