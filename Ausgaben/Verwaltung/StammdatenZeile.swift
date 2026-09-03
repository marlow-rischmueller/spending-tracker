import SwiftUI

/// Gemeinsame Listenzeile für Kategorien, Unterkategorien und Zahlungsquellen: Symbol, Name und ein
/// sichtbarer Hinweis, falls das Element archiviert ist (F-06, F-08).
struct StammdatenZeile: View {
    let name: String
    let symbol: String?
    let farbeHex: String?
    let archiviert: Bool
    /// Anheften-Indikator (F-04), bislang nur für Kategorien relevant. Vorgabe `false`, damit
    /// bestehende Aufrufstellen (Unterkategorien, Zahlungsquellen) unverändert bleiben.
    var istAngeheftet: Bool = false
    /// Kennzeichnung der **wirksamen** Standard-Zahlungsquelle (P9.1, E-10), nur für Zahlungsquellen
    /// gesetzt. Vorgabe `false` wie bei `istAngeheftet`, damit Kategorien und Unterkategorien
    /// unverändert bleiben.
    var istStandardquelle: Bool = false

    var body: some View {
        HStack {
            Image(systemName: symbol ?? "circle")
                .foregroundStyle(StammdatenAuswahl.farbe(fuerHex: farbeHex) ?? Color.accentColor)
                .frame(width: 24)
            Text(name)
            if istAngeheftet {
                Image(systemName: "pin.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("stammdaten.kategorie.angeheftet")
            }
            if istStandardquelle {
                Text("stammdaten.zahlungsquelle.standard")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("stammdaten.zahlungsquelle.standard")
            }
            if archiviert {
                Spacer()
                Text("stammdaten.archiviert")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .foregroundStyle(archiviert ? .secondary : .primary)
    }
}
