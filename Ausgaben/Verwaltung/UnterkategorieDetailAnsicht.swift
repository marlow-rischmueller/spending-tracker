import AusgabenDomain
import SwiftUI

/// Bearbeiten einer einzelnen Unterkategorie (F-06). Kein Verschieben in eine andere Hauptkategorie
/// möglich – laut Spezifikations-Review im MVP strukturell ausgeschlossen (`Unterkategorie.swift`).
struct UnterkategorieDetailAnsicht: View {
    @State var unterkategorie: Unterkategorie
    let repositories: AppRepositories
    let onAenderung: () async -> Void

    private let uhr: any Uhr = SystemUhr()

    @State private var zeigtBearbeiten = false
    @State private var fehlermeldung: String?

    var body: some View {
        List {
            Section {
                if let symbol = unterkategorie.symbol {
                    LabeledContent("stammdaten.formular.symbol") {
                        Image(systemName: symbol)
                    }
                }
                Button("allgemein.bearbeiten") { zeigtBearbeiten = true }
                    .accessibilityIdentifier("unterkategorie.bearbeiten.schaltflaeche")
                Button(unterkategorie.archiviert ? "stammdaten.entarchivieren" : "stammdaten.archivieren") {
                    archivierungUmschalten()
                }
                .accessibilityIdentifier("unterkategorie.archivieren.schaltflaeche")
            }
        }
        .navigationTitle(unterkategorie.name)
        .accessibilityIdentifier("unterkategorie.detail")
        .sheet(isPresented: $zeigtBearbeiten) {
            StammdatenFormularAnsicht(
                titel: "allgemein.bearbeiten",
                name: unterkategorie.name,
                symbol: unterkategorie.symbol,
                farbe: unterkategorie.farbe,
                zeigtFarbe: true
            ) { name, symbol, farbe in
                await bearbeiten(name: name, symbol: symbol, farbe: farbe)
            }
        }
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

    private func bearbeiten(name: String, symbol: String?, farbe: String?) async -> String? {
        let heute = uhr.heute()
        do {
            let aktualisiert = try Unterkategorie(
                metadaten: unterkategorie.metadaten,
                elternKategorieID: unterkategorie.elternKategorieID,
                name: name,
                symbol: symbol,
                farbe: farbe,
                sortierung: unterkategorie.sortierung,
                archiviert: unterkategorie.archiviert
            )
            unterkategorie = try await repositories.unterkategorien.speichern(aktualisiert, heute: heute)
            await onAenderung()
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    private func archivierungUmschalten() {
        Task {
            do {
                let heute = uhr.heute()
                let geaendert =
                    unterkategorie.archiviert ? unterkategorie.entarchivieren() : unterkategorie.archivieren()
                unterkategorie = try await repositories.unterkategorien.speichern(geaendert, heute: heute)
                await onAenderung()
            } catch {
                fehlermeldung = error.localizedDescription
            }
        }
    }
}
