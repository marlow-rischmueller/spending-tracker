import Foundation

/// Die alleinige, app-weite Laufsperre aus ADR-005 §4.5/K9 (Entscheidung 8 der P7-Akzeptanzmatrix).
/// Genau eine Instanz je Prozess wird sowohl von der schmalen App-Integration als auch von
/// `WiederholungsRegelverwaltung` verwendet – ansonsten wäre die Serialisierung wirkungslos.
///
/// **Bloße Aktor-Isolation genügt hier NICHT:** Ein Actor ist an jedem `await` innerhalb einer
/// isolierten Methode reentrant. Ein direktes `try await erzeugung.vollstaendigenLaufDurchfuehren
/// (heute:)` als Methodenrumpf würde einem zweiten, gleichzeitigen Aufruf erlauben, genau während
/// dieser Unterbrechung ebenfalls einzutreten und einen eigenständigen zweiten Lauf zu starten –
/// exakt die Duplizierung, die ADR-005 §4.5/K9 ausschließt. `laufenderTask` macht die Sperre
/// stattdessen explizit.
public actor WiederholungsErzeugungsLauf {
    private let erzeugung: any WiederholungsErzeugung
    private var laufenderTask: Task<WiederholungsErzeugungsErgebnis, Error>?

    public init(erzeugung: any WiederholungsErzeugung) {
        self.erzeugung = erzeugung
    }

    /// Prüfung (`laufenderTask`) und Registrierung einer neu gestarteten Task liegen ohne
    /// dazwischenliegenden Suspendierungspunkt in derselben synchronen Aktor-Ausführung – `Task { ... }`
    /// selbst suspendiert nicht, die Zuweisung erfolgt unmittelbar danach. Kein zweiter, gleichzeitiger
    /// Aufruf kann deshalb zwischen Prüfung und Registrierung eintreten. Ein Aufruf, der
    /// `laufenderTask != nil` vorfindet, hängt sich stattdessen an dieselbe bereits laufende Task und
    /// erhält deren Ergebnis (oder Fehler) – nirgends entsteht dabei eine zweite, tatsächlich parallel
    /// ausgeführte Task (Invariante 15).
    ///
    /// `defer { laufenderTask = nil }` läuft synchron beim Verlassen der Methode (Erfolg wie
    /// Fehlschlag) und setzt die Sperre zurück, bevor die Methode tatsächlich zurückkehrt – ein danach
    /// eintreffender Aufruf startet einen neuen, unabhängigen Lauf.
    public func durchfuehren(heute: Kalendertag) async throws -> WiederholungsErzeugungsErgebnis {
        if let laufenderTask {
            return try await laufenderTask.value
        }
        let neuerTask = Task {
            try await erzeugung.vollstaendigenLaufDurchfuehren(heute: heute)
        }
        laufenderTask = neuerTask
        defer { laufenderTask = nil }
        return try await neuerTask.value
    }
}
