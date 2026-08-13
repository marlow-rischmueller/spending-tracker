import SwiftUI

struct UebersichtAnsicht: View {
    var body: some View {
        ContentUnavailableView {
            Label("navigation.tab.uebersicht", systemImage: "house")
        } description: {
            Text("platzhalter.uebersicht.beschreibung")
        }
    }
}

#Preview {
    UebersichtAnsicht()
}
