import SwiftUI

struct AusgabenListeAnsicht: View {
    var body: some View {
        ContentUnavailableView {
            Label("navigation.tab.ausgaben", systemImage: "list.bullet.rectangle")
        } description: {
            Text("platzhalter.ausgabenliste.beschreibung")
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("platzhalter.ausgabenliste")
    }
}

#Preview {
    AusgabenListeAnsicht()
}
