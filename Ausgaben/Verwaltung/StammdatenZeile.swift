import SwiftUI

/// Gemeinsame Listenzeile für Kategorien, Unterkategorien und Zahlungsquellen: Symbol, Name und ein
/// sichtbarer Hinweis, falls das Element archiviert ist (F-06, F-08).
struct StammdatenZeile: View {
    let name: String
    let symbol: String?
    let farbeHex: String?
    let archiviert: Bool

    var body: some View {
        HStack {
            Image(systemName: symbol ?? "circle")
                .foregroundStyle(StammdatenAuswahl.farbe(fuerHex: farbeHex) ?? Color.accentColor)
                .frame(width: 24)
            Text(name)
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
