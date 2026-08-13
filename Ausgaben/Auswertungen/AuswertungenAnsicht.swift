import SwiftUI

struct AuswertungenAnsicht: View {
    var body: some View {
        ContentUnavailableView {
            Label("navigation.tab.auswertungen", systemImage: "chart.pie")
        } description: {
            Text("platzhalter.auswertungen.beschreibung")
        }
    }
}

#Preview {
    AuswertungenAnsicht()
}
