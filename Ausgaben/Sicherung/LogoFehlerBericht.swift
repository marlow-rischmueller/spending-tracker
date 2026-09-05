import AusgabenDomain
import SwiftUI

/// Stellt Logo-Befunde eines Exports oder Imports namentlich und vollständig dar (E-9 Phase 4,
/// I-10, R-10).
///
/// **Vollständig, nicht nur der erste Fall.** Der Auftrag verlangt ausdrücklich, dass jeder
/// betroffene Händler benannt wird; eine zusammenfassende Zeile („einige Logos fehlen") wäre genau
/// der stille Verlust, den I-10 ausschließt. Die Liste ist deshalb nach Händlername sortiert und
/// zeigt je Zeile Name und Grund.
struct LogoFehlerBericht: View {
    let titel: LocalizedStringKey
    let fehler: [LogoDateiFehler]
    /// Zum Auflösen der Händlernamen. Ein nicht mehr auflösbarer Händler wird über seine ID
    /// benannt – lieber eine technische Kennung als ein verschwiegener Fall.
    let haendler: [Haendler]

    /// Eine Berichtszeile mit **eigenem**, eindeutigem Schlüssel.
    ///
    /// Bewusst nicht die Händler-ID als `ForEach`-Schlüssel (Opus-Review-Befund B-4): Zu einem
    /// Händler können mehrere Befunde vorliegen (etwa eine gescheiterte Bereitstellung und die
    /// daraus folgende Lücke). Mehrfach vergebene Schlüssel führen in SwiftUI zu undefiniertem
    /// Verhalten – ausgerechnet in der Anzeige, die I-10 „vollständig und namentlich" zusichert.
    private struct Zeile: Identifiable {
        let id: String
        let name: String
        let grund: String
    }

    private var zeilen: [Zeile] {
        let namen = Dictionary(
            haendler.map { ($0.metadaten.id, $0.anzeigename) },
            uniquingKeysWith: { erster, _ in erster }
        )
        return
            fehler.enumerated()
            .map { position, einzelfehler in
                Zeile(
                    id: "\(position)-\(einzelfehler.haendlerID.uuidString)",
                    name: namen[einzelfehler.haendlerID] ?? einzelfehler.haendlerID.uuidString,
                    grund: einzelfehler.errorDescription ?? ""
                )
            }
            .sorted { links, rechts in
                links.name != rechts.name
                    ? links.name.localizedCompare(rechts.name) == .orderedAscending
                    : links.id < rechts.id
            }
    }

    var body: some View {
        if !fehler.isEmpty {
            Section {
                ForEach(zeilen) { zeile in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(zeile.name)
                        Text(zeile.grund)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text(titel)
            }
            .accessibilityIdentifier("sicherung.logo_bericht")
        }
    }
}
