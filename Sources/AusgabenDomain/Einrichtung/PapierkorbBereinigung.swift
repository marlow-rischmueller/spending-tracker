import Foundation

/// Orchestriert die automatische 30-Tage-Bereinigung des Papierkorbs (F-10, K5, K5a) – reiner
/// Domain-Orchestrator analog zu `StammdatenEinrichtung`.
///
/// Läuft beim App-Start (Kleinere Präzisierung, Spezifikations-Review). Kein Batch-Transaktions-
/// Anspruch über alle Treffer hinweg: Jede einzelne `endgueltigLoeschen`-Operation ist für sich
/// atomar (Invariante 1), aber die Sammel-Bereinigung selbst ist es bewusst nicht – bricht sie nach
/// einigen erfolgreichen Einzeloperationen ab, bleibt kein Doppel-Grabstein und keine doppelt
/// vergebene Revision zurück; der nächste Aufruf holt die verbleibenden fälligen Einträge
/// unverändert nach (Invariante 13, Idempotenz analog zu ADR-005).
public struct PapierkorbBereinigung: Sendable {
    /// Anzahl der Tage im Papierkorb, ab der eine Ausgabe endgültig bereinigt wird (F-10).
    public static let aufbewahrungstage = 30

    public init() {}

    /// Sucht alle Papierkorb-Einträge, deren Löschdatum mindestens `aufbewahrungstage` zurückliegt,
    /// und löscht sie über `AusgabeRepository.endgueltigLoeschen(...)` einzeln endgültig.
    ///
    /// Ein fehlschlagender Einzeltreffer bricht nicht die gesamte Bereinigung ab: Die übrigen Treffer
    /// werden weiterhin bereinigt, der zuerst aufgetretene Fehler wird nach Abschluss aller Treffer
    /// weitergereicht. Ohne dieses Verhalten könnte eine einzelne fehlerhafte Ausgabe (z. B. bereits
    /// ohne `geloeschtAm`, weil sie zwischenzeitlich anderweitig wiederhergestellt wurde) dauerhaft
    /// alle nachfolgenden fälligen Einträge blockieren.
    ///
    /// - Returns: Die Anzahl tatsächlich endgültig gelöschter Ausgaben.
    @discardableResult
    public func bereinigen(ausgabeRepository: any AusgabeRepository, heute: Kalendertag) async throws -> Int {
        let papierkorb = try await ausgabeRepository.suchen(AusgabenFilter(nurPapierkorb: true))
        let faellig = papierkorb.filter { ausgabe in
            guard let geloeschtAm = ausgabe.geloeschtAm else { return false }
            return geloeschtAm.differenzInTagen(zu: heute) >= Self.aufbewahrungstage
        }

        var anzahlBereinigt = 0
        var ersterFehler: (any Error)?
        for ausgabe in faellig {
            do {
                _ = try await ausgabeRepository.endgueltigLoeschen(ausgabeID: ausgabe.metadaten.id, heute: heute)
                anzahlBereinigt += 1
            } catch {
                if ersterFehler == nil { ersterFehler = error }
            }
        }
        if let ersterFehler { throw ersterFehler }
        return anzahlBereinigt
    }
}
