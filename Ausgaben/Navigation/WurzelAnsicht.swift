import SwiftUI

/// Die fünf laut F-24 direkt erreichbaren Bereiche. Auf dem iPhone ist „Erfassung" der Standard.
enum Bereich: Hashable {
    case uebersicht
    case ausgabenListe
    case erfassung
    case auswertungen
    case verwaltung
}

struct WurzelAnsicht: View {
    @State private var ausgewaehlterBereich: Bereich = .erfassung

    var body: some View {
        TabView(selection: $ausgewaehlterBereich) {
            Tab("navigation.tab.uebersicht", systemImage: "house", value: .uebersicht) {
                UebersichtAnsicht()
            }
            Tab("navigation.tab.ausgaben", systemImage: "list.bullet.rectangle", value: .ausgabenListe) {
                AusgabenListeAnsicht()
            }
            Tab("navigation.tab.erfassung", systemImage: "plus.circle", value: .erfassung) {
                ErfassungAnsicht()
            }
            Tab("navigation.tab.auswertungen", systemImage: "chart.pie", value: .auswertungen) {
                AuswertungenAnsicht()
            }
            Tab("navigation.tab.verwaltung", systemImage: "gearshape", value: .verwaltung) {
                VerwaltungAnsicht()
            }
        }
    }
}

#Preview {
    WurzelAnsicht()
}
