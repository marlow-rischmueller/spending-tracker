import Foundation

/// Serialisiert das „wer zuletzt gestartet hat, gewinnt"-Muster für überlappende asynchrone
/// Ladevorgänge einer View (P8-Akzeptanzmatrix Abschnitt 3.4 Punkt 3, schließt den vormals als
/// Opus-Review-Befund R-2 dokumentierten Befund in `AusgabenListeAnsicht`).
///
/// Eigenständiger, `@MainActor`-isolierter Typ statt eines rohen `@State`-Zählers direkt in der View:
/// Macht das Muster unabhängig von SwiftUI testbar (`AusgabenTests`, nicht `AusgabenDomainTests` – es
/// ist UI-Ladekoordination, keine Fachlogik) und wiederverwendbar für jede weitere View mit demselben
/// Problem (mehrere Auslöser für denselben Ladevorgang, z. B. `.task` und `.onReceive`).
@MainActor
final class Ladekoordinator {
    private var generation = 0

    /// Startet einen neuen Durchlauf: liefert dessen Generation (zur Information/Protokollierung) und
    /// eine Prüffunktion. Ein Aufrufer ruft `istAktuell()` **nach** seinem eigentlichen, asynchronen
    /// Ladevorgang und **vor** jedem Schreiben in `@State` auf – nur wenn währenddessen kein neuerer
    /// Durchlauf gestartet wurde, darf das eigene (sonst veraltete) Ergebnis übernommen werden.
    func neuerDurchlauf() -> (generation: Int, istAktuell: () -> Bool) {
        generation += 1
        let eigene = generation
        return (eigene, { [weak self] in self?.generation == eigene })
    }
}
