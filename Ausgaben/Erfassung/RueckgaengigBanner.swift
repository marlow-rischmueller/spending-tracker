import SwiftUI

/// Kurzer Hinweis nach dem Speichern einer Ausgabe mit einer Rückgängig-Schaltfläche (F-09), gesteuert
/// über `RueckgaengigZustand`.
struct RueckgaengigBanner: View {
    let text: LocalizedStringKey
    let aktion: () -> Void

    var body: some View {
        HStack {
            Text(text)
            Spacer()
            Button("erfassung.rueckgaengig", action: aktion)
                .fontWeight(.semibold)
                .accessibilityIdentifier("erfassung.rueckgaengig.schaltflaeche")
        }
        .padding()
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
        .padding(.horizontal)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("erfassung.rueckgaengig.hinweis")
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}
