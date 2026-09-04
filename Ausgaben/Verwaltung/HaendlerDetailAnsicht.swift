import AusgabenDomain
import SwiftUI

/// Anzeigen und Bearbeiten eines einzelnen Händlers (P9.1 Schritt 6): Standardkategorie,
/// Symbol/Logo-Anzeige, Archivieren. Anders als `ZahlungsquelleDetailAnsicht` ohne
/// Nachfolge-/Übergabelogik – es gibt kein „genau eine aktive Standardquelle"-Invariant für Händler.
struct HaendlerDetailAnsicht: View {
    @State var haendler: Haendler
    let repositories: AppRepositories
    let onAenderung: () async -> Void

    private let uhr: any Uhr = SystemUhr()

    @State private var zeigtBearbeiten = false
    @State private var fehlermeldung: String?
    @State private var nichtArchivierteKategorien: [Kategorie] = []
    @State private var standardKategorieName: String?

    var body: some View {
        List {
            Section {
                if let symbol = haendler.symbol {
                    LabeledContent("stammdaten.formular.symbol") {
                        Image(systemName: symbol)
                            .accessibilityIdentifier("haendler.detail.symbol.\(symbol)")
                    }
                } else if haendler.logo != nil {
                    LabeledContent("stammdaten.formular.symbol") {
                        Text("haendler.detail.logo_vorhanden")
                    }
                }
                LabeledContent("haendler.formular.standardkategorie") {
                    Text(standardKategorieName ?? String(localized: "haendler.formular.standardkategorie.keine"))
                }
                .accessibilityIdentifier("haendler.detail.standardkategorie")
                Button("allgemein.bearbeiten") { zeigtBearbeiten = true }
                    .accessibilityIdentifier("haendler.bearbeiten.schaltflaeche")
                Button(haendler.archiviert ? "stammdaten.entarchivieren" : "stammdaten.archivieren") {
                    archivierungUmschalten()
                }
                .accessibilityIdentifier("haendler.archivieren.schaltflaeche")
            }
        }
        .navigationTitle(haendler.anzeigename)
        .accessibilityIdentifier("haendler.detail")
        .task { await kategorienLaden() }
        .sheet(isPresented: $zeigtBearbeiten) {
            HaendlerFormularAnsicht(
                titel: "allgemein.bearbeiten",
                name: haendler.anzeigename,
                symbol: haendler.symbol,
                standardKategorieID: haendler.standardKategorieID,
                hatLogo: haendler.logo != nil,
                repositories: repositories
            ) { name, symbol, standardKategorieID in
                await bearbeiten(name: name, symbol: symbol, standardKategorieID: standardKategorieID)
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

    private func kategorienLaden() async {
        do {
            nichtArchivierteKategorien = try await repositories.kategorien.alle(einschliesslichArchivierter: false)
            standardKategorieName = nichtArchivierteKategorien.first {
                $0.metadaten.id == haendler.standardKategorieID
            }?.name
        } catch {
            fehlermeldung = error.localizedDescription
        }
    }

    private func bearbeiten(name: String, symbol: String?, standardKategorieID: UUID?) async -> String? {
        let heute = uhr.heute()
        do {
            let aktualisiert = try Haendler(
                metadaten: haendler.metadaten,
                anzeigename: name,
                standardKategorieID: standardKategorieID,
                symbol: symbol,
                // Logo bleibt unverändert mitgeführt: Ein Bestands-/Import-Logo darf durch das
                // gewöhnliche Bearbeiten-Formular nicht verloren gehen, Schritt 6 bietet keinen
                // Lösch-/Ersetzungspfad dafür.
                logo: haendler.logo,
                archiviert: haendler.archiviert
            )
            haendler = try await repositories.haendler.speichern(aktualisiert, heute: heute)
            await kategorienLaden()
            await onAenderung()
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    private func archivierungUmschalten() {
        Task {
            let heute = uhr.heute()
            do {
                let aktualisiert = haendler.archiviert ? haendler.entarchivieren() : haendler.archivieren()
                haendler = try await repositories.haendler.speichern(aktualisiert, heute: heute)
                await onAenderung()
            } catch {
                fehlermeldung = error.localizedDescription
            }
        }
    }
}
