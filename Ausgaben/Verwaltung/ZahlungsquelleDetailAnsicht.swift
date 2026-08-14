import AusgabenDomain
import SwiftUI

/// Bearbeiten einer Zahlungsquelle – rein organisatorisch, ohne Konto- oder Kartendaten (F-08).
struct ZahlungsquelleDetailAnsicht: View {
    @State var zahlungsquelle: Zahlungsquelle
    let repositories: AppRepositories
    let onAenderung: () async -> Void

    private let uhr: any Uhr = SystemUhr()

    @State private var zeigtBearbeiten = false
    @State private var fehlermeldung: String?

    var body: some View {
        List {
            Section {
                if let symbol = zahlungsquelle.symbol {
                    LabeledContent("stammdaten.formular.symbol") {
                        Image(systemName: symbol)
                    }
                }
                Button("allgemein.bearbeiten") { zeigtBearbeiten = true }
                    .accessibilityIdentifier("zahlungsquelle.bearbeiten.schaltflaeche")
                Button(zahlungsquelle.archiviert ? "stammdaten.entarchivieren" : "stammdaten.archivieren") {
                    archivierungUmschalten()
                }
                .accessibilityIdentifier("zahlungsquelle.archivieren.schaltflaeche")
            }
        }
        .navigationTitle(zahlungsquelle.name)
        .accessibilityIdentifier("zahlungsquelle.detail")
        .sheet(isPresented: $zeigtBearbeiten) {
            StammdatenFormularAnsicht(
                titel: "allgemein.bearbeiten",
                name: zahlungsquelle.name,
                symbol: zahlungsquelle.symbol,
                zeigtFarbe: false
            ) { name, symbol, _ in
                await bearbeiten(name: name, symbol: symbol)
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

    private func bearbeiten(name: String, symbol: String?) async -> String? {
        let heute = uhr.heute()
        do {
            let aktualisiert = try Zahlungsquelle(
                metadaten: zahlungsquelle.metadaten,
                name: name,
                symbol: symbol,
                sortierung: zahlungsquelle.sortierung,
                archiviert: zahlungsquelle.archiviert
            )
            zahlungsquelle = try await repositories.zahlungsquellen.speichern(aktualisiert, heute: heute)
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
                    zahlungsquelle.archiviert ? zahlungsquelle.entarchivieren() : zahlungsquelle.archivieren()
                zahlungsquelle = try await repositories.zahlungsquellen.speichern(geaendert, heute: heute)
                await onAenderung()
            } catch {
                fehlermeldung = error.localizedDescription
            }
        }
    }
}
