import SwiftUI

struct ErfassungAnsicht: View {
    var body: some View {
        ContentUnavailableView {
            Label("navigation.tab.erfassung", systemImage: "plus.circle")
        } description: {
            Text("platzhalter.erfassung.beschreibung")
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("platzhalter.erfassung")
    }
}

#Preview {
    ErfassungAnsicht()
}
