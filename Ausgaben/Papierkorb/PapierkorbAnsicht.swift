import AusgabenDomain
import SwiftUI

/// Papierkorb gelöschter Ausgaben (F-10, UC-08) – erreichbar über einen Einstieg in „Verwaltung“.
///
/// Kein manuelles „jetzt endgültig löschen": F-10 sieht ausschließlich die automatische
/// 30-Tage-Bereinigung vor (`PapierkorbBereinigung`, läuft beim App-Start) – eine kleine, reversible
/// UI-Entscheidung (CLAUDE.md §13, P6-Akzeptanzmatrix Abschnitt 2.3).
struct PapierkorbAnsicht: View {
    let repositories: AppRepositories
    private let uhr: any Uhr = SystemUhr()

    @State private var ausgaben: [Ausgabe] = []
    @State private var kategorienNachID: [UUID: Kategorie] = [:]
    @State private var fehlermeldung: String?

    var body: some View {
        Group {
            if ausgaben.isEmpty {
                ContentUnavailableView {
                    Label("papierkorb.titel", systemImage: "trash")
                } description: {
                    Text("papierkorb.leer")
                }
                .accessibilityIdentifier("papierkorb.leer")
            } else {
                List(ausgaben, id: \.metadaten.id) { ausgabe in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(kategorienNachID[ausgabe.kategorieID]?.name ?? "")
                            Text(ausgabe.datum.formatiertFuerAnzeige())
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(ausgabe.betrag.formatiert())
                        Button("papierkorb.wiederherstellen") {
                            Task { await wiederherstellen(ausgabe) }
                        }
                        .buttonStyle(.borderless)
                        .accessibilityIdentifier("papierkorb.wiederherstellen.schaltflaeche")
                    }
                    // `.accessibilityElement(children: .contain)` verhindert, dass SwiftUI die Zeile
                    // wegen des einzigen enthaltenen `Button` automatisch zu einem einzelnen
                    // Accessibility-Element mit dessen Rolle/Label verschmilzt – sonst wäre
                    // „papierkorb.wiederherstellen.schaltflaeche" für XCUITest nicht mehr einzeln
                    // auffindbar (in UI-Tests entdeckt).
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("papierkorb.zeile")
                }
                .accessibilityIdentifier("papierkorb.liste")
            }
        }
        .navigationTitle("papierkorb.titel")
        .task { await laden() }
        .alert(
            "fehler.stammdaten.titel",
            isPresented: Binding(
                get: { fehlermeldung != nil },
                set: { istPraesentiert in
                    if !istPraesentiert { fehlermeldung = nil }
                }
            )
        ) {
            Button("allgemein.ok", role: .cancel) {}
        } message: {
            Text(fehlermeldung ?? "")
        }
    }

    private func laden() async {
        do {
            async let geladeneAusgaben = repositories.ausgaben.suchen(
                AusgabenFilter(nurPapierkorb: true), sortierung: .datumAbsteigend
            )
            async let geladeneKategorien = repositories.kategorien.alle(einschliesslichArchivierter: true)
            ausgaben = try await geladeneAusgaben
            kategorienNachID = Dictionary(
                try await geladeneKategorien.map { ($0.metadaten.id, $0) },
                uniquingKeysWith: { erste, _ in erste }
            )
        } catch {
            fehlermeldung = error.localizedDescription
        }
    }

    /// Wiederherstellen ist eine reguläre inhaltliche Änderung über `speichern(_:heute:)` – keine
    /// eigene Repository-Methode nötig (`AusgabeRepository`-Dokumentation, F-10, UC-08).
    private func wiederherstellen(_ ausgabe: Ausgabe) async {
        do {
            let heute = uhr.heute()
            _ = try await repositories.ausgaben.speichern(ausgabe.wiederhergestellt(), heute: heute)
            await laden()
        } catch {
            fehlermeldung = error.localizedDescription
        }
    }
}
