import AusgabenDomain
import SwiftUI

/// Bearbeiten einer Kategorie sowie Verwaltung ihrer Unterkategorien (F-06, F-07).
struct KategorieDetailAnsicht: View {
    @State var kategorie: Kategorie
    let repositories: AppRepositories
    let onAenderung: () async -> Void

    private let uhr: any Uhr = SystemUhr()

    @State private var unterkategorien: [Unterkategorie] = []
    @State private var zeigtBearbeiten = false
    @State private var zeigtNeueUnterkategorie = false
    @State private var fehlermeldung: String?

    var body: some View {
        List {
            Section {
                if let symbol = kategorie.symbol {
                    LabeledContent("stammdaten.formular.symbol") {
                        Image(systemName: symbol)
                    }
                }
                Button("allgemein.bearbeiten") { zeigtBearbeiten = true }
                    .accessibilityIdentifier("kategorie.bearbeiten.schaltflaeche")

                Button(kategorie.istAngeheftet ? "stammdaten.kategorie.loesen" : "stammdaten.kategorie.anheften") {
                    anheftenUmschalten()
                }
                .accessibilityIdentifier("kategorie.anheften.schaltflaeche")

                if kategorie.istSystemkategorie {
                    Text("stammdaten.systemkategorie.hinweis")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    Button(kategorie.archiviert ? "stammdaten.entarchivieren" : "stammdaten.archivieren") {
                        archivierungUmschalten()
                    }
                    .accessibilityIdentifier("kategorie.archivieren.schaltflaeche")
                }
            }

            Section {
                ForEach(unterkategorien, id: \.metadaten.id) { unterkategorie in
                    NavigationLink {
                        UnterkategorieDetailAnsicht(
                            unterkategorie: unterkategorie,
                            repositories: repositories,
                            onAenderung: { await laden() }
                        )
                    } label: {
                        StammdatenZeile(
                            name: unterkategorie.name,
                            symbol: unterkategorie.symbol,
                            farbeHex: unterkategorie.farbe,
                            archiviert: unterkategorie.archiviert
                        )
                    }
                }
                .onMove(perform: unterkategorienVerschieben)
            } header: {
                HStack {
                    Text("verwaltung.unterkategorien.titel")
                    Spacer()
                    Button {
                        zeigtNeueUnterkategorie = true
                    } label: {
                        Image(systemName: "plus.circle.fill")
                    }
                    .accessibilityIdentifier("verwaltung.unterkategorie.neu.schaltflaeche")
                }
            }
        }
        .navigationTitle(kategorie.name)
        .accessibilityIdentifier("kategorie.detail")
        .toolbar { EditButton() }
        .task { await laden() }
        .sheet(isPresented: $zeigtBearbeiten) {
            StammdatenFormularAnsicht(
                titel: "allgemein.bearbeiten",
                name: kategorie.name,
                symbol: kategorie.symbol,
                farbe: kategorie.farbe,
                zeigtFarbe: true
            ) { name, symbol, farbe in
                await bearbeiten(name: name, symbol: symbol, farbe: farbe)
            }
        }
        .sheet(isPresented: $zeigtNeueUnterkategorie) {
            StammdatenFormularAnsicht(titel: "verwaltung.unterkategorie.neu", zeigtFarbe: true) { name, symbol, farbe in
                await unterkategorieAnlegen(name: name, symbol: symbol, farbe: farbe)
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

    private func laden() async {
        do {
            unterkategorien = try await repositories.unterkategorien.fuerKategorie(
                kategorie.metadaten.id,
                einschliesslichArchivierter: true
            )
        } catch {
            fehlermeldung = error.localizedDescription
        }
    }

    private func bearbeiten(name: String, symbol: String?, farbe: String?) async -> String? {
        let heute = uhr.heute()
        do {
            let aktualisiert = try Kategorie(
                metadaten: kategorie.metadaten,
                name: name,
                symbol: symbol,
                farbe: farbe,
                sortierung: kategorie.sortierung,
                istSystemkategorie: kategorie.istSystemkategorie,
                archiviert: kategorie.archiviert,
                istAngeheftet: kategorie.istAngeheftet
            )
            kategorie = try await repositories.kategorien.speichern(aktualisiert, heute: heute)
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
                let geaendert = kategorie.archiviert ? kategorie.entarchivieren() : try kategorie.archivieren()
                kategorie = try await repositories.kategorien.speichern(geaendert, heute: heute)
                await onAenderung()
            } catch {
                fehlermeldung = error.localizedDescription
            }
        }
    }

    /// Anheften/Lösen (F-04) – anders als Archivieren nicht für die Systemkategorie gesperrt: Auch
    /// „Sonstiges“ kann als Schnellkategorie priorisiert werden.
    private func anheftenUmschalten() {
        Task {
            do {
                let heute = uhr.heute()
                let geaendert = kategorie.istAngeheftet ? kategorie.geloest() : kategorie.angeheftet()
                kategorie = try await repositories.kategorien.speichern(geaendert, heute: heute)
                await onAenderung()
            } catch {
                fehlermeldung = error.localizedDescription
            }
        }
    }

    private func unterkategorieAnlegen(name: String, symbol: String?, farbe: String?) async -> String? {
        let heute = uhr.heute()
        do {
            let bestehende = try await repositories.unterkategorien.fuerKategorie(
                kategorie.metadaten.id,
                einschliesslichArchivierter: true
            )
            let unterkategorie = try Unterkategorie(
                metadaten: .neuAngelegt(heute: heute),
                elternKategorieID: kategorie.metadaten.id,
                name: name,
                symbol: symbol,
                farbe: farbe,
                sortierung: bestehende.count
            )
            _ = try await repositories.unterkategorien.speichern(unterkategorie, heute: heute)
            await laden()
            await onAenderung()
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    private func unterkategorienVerschieben(von quelle: IndexSet, nach ziel: Int) {
        var neueReihenfolge = unterkategorien
        neueReihenfolge.move(fromOffsets: quelle, toOffset: ziel)
        unterkategorien = neueReihenfolge
        Task { await sortierungSpeichern(neueReihenfolge) }
    }

    private func sortierungSpeichern(_ liste: [Unterkategorie]) async {
        let heute = uhr.heute()
        for (index, unterkategorie) in liste.enumerated() where unterkategorie.sortierung != index {
            do {
                let aktualisiert = try Unterkategorie(
                    metadaten: unterkategorie.metadaten,
                    elternKategorieID: unterkategorie.elternKategorieID,
                    name: unterkategorie.name,
                    symbol: unterkategorie.symbol,
                    farbe: unterkategorie.farbe,
                    sortierung: index,
                    archiviert: unterkategorie.archiviert
                )
                _ = try await repositories.unterkategorien.speichern(aktualisiert, heute: heute)
            } catch {
                fehlermeldung = error.localizedDescription
            }
        }
        await laden()
    }
}
