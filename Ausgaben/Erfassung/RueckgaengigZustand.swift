import Foundation
import Observation

/// Verwaltet das kurze Rückgängig-Fenster nach dem Speichern einer Ausgabe (F-09).
///
/// „Rückgängig-Fenster: 6 Sekunden, genau eine Aktion, nicht stapelbar“ (Spezifikations-Review,
/// „Kleinere Präzisierungen“): Ein neuer Aufruf von `zeigen(rueckgaengig:)` ersetzt einen noch
/// laufenden Hinweis, statt ihn zu stapeln – es gibt zu jedem Zeitpunkt höchstens eine ausstehende
/// Rückgängig-Aktion.
///
/// Reine Oberflächen-Zustandsverwaltung ohne Fachlogik – die eigentliche „Rückgängig“-Bedeutung
/// (Papierkorb bei einer Neuanlage, vorherige Fassung bei einer Bearbeitung) legt der Aufrufer über
/// den übergebenen Abschluss selbst fest.
@Observable
@MainActor
final class RueckgaengigZustand {
    /// Sechs Sekunden laut Spezifikations-Review.
    static let fensterNanosekunden: UInt64 = 6_000_000_000

    private(set) var sichtbar = false
    private var rueckgaengigAktion: (() async -> Void)?
    private var zeitgeber: Task<Void, Never>?

    func zeigen(rueckgaengig: @escaping () async -> Void) {
        zeitgeber?.cancel()
        rueckgaengigAktion = rueckgaengig
        sichtbar = true
        zeitgeber = Task { [weak self] in
            try? await Task.sleep(nanoseconds: Self.fensterNanosekunden)
            guard !Task.isCancelled else { return }
            self?.ausblenden()
        }
    }

    func ausloesen() {
        zeitgeber?.cancel()
        let aktion = rueckgaengigAktion
        ausblenden()
        Task { await aktion?() }
    }

    private func ausblenden() {
        sichtbar = false
        rueckgaengigAktion = nil
        zeitgeber = nil
    }
}
