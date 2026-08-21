import AusgabenDomain
import Foundation
import os

extension Notification.Name {
    /// Gepostet auf dem Hauptthread nach jedem erfolgreichen automatischen Erzeugungslauf (P7,
    /// gezielte Nachbesserung zu Opus-Review-Befund B-4). Der schmale, P7-konforme
    /// Aktualisierungspfad, über den Ansichten wie `AusgabenListeAnsicht` eine im entkoppelten
    /// Hintergrund-Task abgeschlossene Erzeugung ohne eigenes Polling bemerken – ohne diesen Pfad
    /// bliebe eine bereits im Speicher erzeugte, aber nach dem letzten `laden()` entstandene Ausgabe
    /// unsichtbar. Kein Payload: Beobachter laden ihren jeweils relevanten Ausschnitt selbst neu, wie
    /// sie es auch nach jeder anderen Änderung tun.
    static let wiederholungsErzeugungAbgeschlossen = Notification.Name(
        "de.ausgaben.wiederholungErzeugungAbgeschlossen"
    )
}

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
            NotificationCenter.default.post(name: .wiederholungsErzeugungAbgeschlossen, object: nil)
        } catch {
            logger.error(
                "Automatischer Wiederholungs-Erzeugungslauf fehlgeschlagen: \(String(describing: error), privacy: .public)"
            )
        }
    }
}
