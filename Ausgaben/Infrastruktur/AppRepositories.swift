import AusgabenDomain
import SwiftUI

/// Zusammengefasster Zugriff auf die für die Oberfläche benötigten Stammdaten-Repositories.
///
/// Bündelt Protokoll-Referenzen statt einer Bindung an `SwiftDataSpeicher`, damit Ansichten
/// (`VerwaltungAnsicht`, `EinrichtungAnsicht`) gegen die in `AusgabenDomain` definierten Verträge
/// programmieren, nicht gegen die konkrete SwiftData-Implementierung (ADR-003). Enthält bewusst nur,
/// was P4 tatsächlich benötigt – `Haendler` und `Ausgabe` folgen mit P5.
struct AppRepositories: Sendable {
    let kategorien: any KategorieRepository
    let unterkategorien: any UnterkategorieRepository
    let zahlungsquellen: any ZahlungsquelleRepository
    /// Atomarer Abschluss der Ersteinrichtung (F-01) – siehe `ErsteinrichtungAbschluss`.
    let ersteinrichtungAbschluss: any ErsteinrichtungAbschluss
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
