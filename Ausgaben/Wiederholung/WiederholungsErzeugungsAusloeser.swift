import AusgabenDomain
import Foundation
import os

/// Schmale App-Integration der automatischen Erzeugungsauslöser aus ADR-005 §4.5 (P7, Entscheidung
/// 10 der P7-Akzeptanzmatrix) – kein eigener Bildschirm, keine Regelverwaltungs-UI.
///
/// Hält die app-weit geteilte `WiederholungsErzeugungsLauf`-Instanz und die injizierte `Uhr` (K13).
/// Drei dünne Weiterleitungsmethoden rufen alle dieselbe Operation auf derselben Instanz auf
/// (Entscheidung 11) – ein nach Ursache differenzierter Teillauf wäre zusätzliche Komplexität ohne
/// belastbaren Nutzen. Ein Fehlschlag wird als begrenztes lokales Diagnoseprotokoll festgehalten (NFR
/// „Logging" – keine Beträge/Namen/Notizen: die geloggten Fehlertypen sind rein strukturell), blockiert
/// aber nie den App-Start oder eine Bedienung – der nächste Auslöser holt eine fehlgeschlagene
/// Erzeugung idempotent nach.
@MainActor
final class WiederholungsErzeugungsAusloeser {
    private let lauf: WiederholungsErzeugungsLauf
    private let uhr: any Uhr
    private let logger = Logger(subsystem: "de.ausgaben.app", category: "WiederholungsErzeugung")

    init(lauf: WiederholungsErzeugungsLauf, uhr: any Uhr) {
        self.lauf = lauf
        self.uhr = uhr
    }

    func beiStart() async { await ausloesen() }
    func beiVordergrund() async { await ausloesen() }
    func beiDatumswechsel() async { await ausloesen() }

    private func ausloesen() async {
        do {
            _ = try await lauf.durchfuehren(heute: uhr.heute())
        } catch {
            logger.error(
                "Automatischer Wiederholungs-Erzeugungslauf fehlgeschlagen: \(String(describing: error), privacy: .public)"
            )
        }
    }
}
