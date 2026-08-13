import SwiftUI

struct VerwaltungAnsicht: View {
    var body: some View {
        ContentUnavailableView {
            Label("navigation.tab.verwaltung", systemImage: "gearshape")
        } description: {
            Text("platzhalter.verwaltung.beschreibung")
        }
    }
}

#Preview {
    VerwaltungAnsicht()
}
