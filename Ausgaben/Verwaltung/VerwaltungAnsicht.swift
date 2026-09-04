import AusgabenDomain
import SwiftUI

/// Stammdatenverwaltung für Kategorien, Unterkategorien, Zahlungsquellen (F-06, F-07, F-08) und
/// Händler ohne Logo (P9.1 Schritt 6, F-05).
struct VerwaltungAnsicht: View {
    @Environment(\.appRepositories) private var repositories

    var body: some View {
        if let repositories {
            VerwaltungInhaltAnsicht(repositories: repositories)
        } else {
            ContentUnavailableView {
                Label("navigation.tab.verwaltung", systemImage: "gearshape")
            } description: {
                Text("verwaltung.nicht_verfuegbar")
            }
            .accessibilityIdentifier("verwaltung.nicht_verfuegbar")
        }
    }
}

#Preview {
    VerwaltungAnsicht()
}

/// Eigene Ansicht statt eines optionalen `repositories` in `VerwaltungAnsicht` selbst: So kann jede
/// Methode unten `repositories: AppRepositories` (nicht-optional) entgegennehmen, ohne an jeder Stelle
/// erneut zu entpacken.
private struct VerwaltungInhaltAnsicht: View {
    let repositories: AppRepositories
    private let uhr: any Uhr = SystemUhr()

    @State private var kategorien: [Kategorie] = []
    @State private var zahlungsquellen: [Zahlungsquelle] = []
    @State private var haendler: [Haendler] = []
    /// Vorgabe „alles anzeigen": Anders als eine Neuanlage-Auswahlliste (F-06) ist diese Ansicht der
    /// Ort, an dem archivierte Elemente wieder entarchiviert werden – sie standardmäßig zu verstecken
    /// würde genau das erschweren.
    @State private var nurAktiveAnzeigen = false
    @State private var zeigtNeueKategorie = false
    @State private var zeigtNeueZahlungsquelle = false
    @State private var zeigtNeuerHaendler = false
    @State private var fehlermeldung: String?

    /// Die **wirksame** Standard-Zahlungsquelle (E-10), nicht bloß die persistierte Markierung: Bei
    /// genau einer aktiven Quelle ist diese auch ohne Markierung die Standardquelle. Berechnet über
    /// `aktiveZahlungsquellen`, damit das Ergebnis unabhängig davon ist, ob die Liste gerade
    /// archivierte Einträge mit anzeigt.
    private var wirksameStandardquelleID: UUID? {
        StandardZahlungsquelle.ermitteln(aktiveZahlungsquellen)?.metadaten.id
    }

    /// Der aktive Zahlungsquellen-Bestand. Wird getrennt von `zahlungsquellen` geführt, weil die
    /// Anzeige archivierte Quellen enthalten kann, die Ableitungsregel 2 aus E-10 aber ausschließlich
    /// aktive Quellen zählen darf.
    @State private var aktiveZahlungsquellen: [Zahlungsquelle] = []

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(kategorien, id: \.metadaten.id) { kategorie in
                        NavigationLink {
                            KategorieDetailAnsicht(
                                kategorie: kategorie,
                                repositories: repositories,
                                onAenderung: { await laden() }
                            )
                        } label: {
                            StammdatenZeile(
                                name: kategorie.name,
                                symbol: kategorie.symbol,
                                farbeHex: kategorie.farbe,
                                archiviert: kategorie.archiviert,
                                istAngeheftet: kategorie.istAngeheftet
                            )
                        }
                    }
                    .onMove(perform: kategorienVerschieben)
                } header: {
                    kopfzeile(
                        titel: "verwaltung.kategorien.titel", aktion: { zeigtNeueKategorie = true },
                        kennung: "kategorie")
                }

                Section {
                    ForEach(zahlungsquellen, id: \.metadaten.id) { zahlungsquelle in
                        NavigationLink {
                            ZahlungsquelleDetailAnsicht(
                                zahlungsquelle: zahlungsquelle,
                                repositories: repositories,
                                onAenderung: { await laden() }
                            )
                        } label: {
                            StammdatenZeile(
                                name: zahlungsquelle.name,
                                symbol: zahlungsquelle.symbol,
                                farbeHex: nil,
                                archiviert: zahlungsquelle.archiviert,
                                istStandardquelle: wirksameStandardquelleID == zahlungsquelle.metadaten.id
                            )
                        }
                    }
                    .onMove(perform: zahlungsquellenVerschieben)
                } header: {
                    kopfzeile(
                        titel: "verwaltung.zahlungsquellen.titel",
                        aktion: { zeigtNeueZahlungsquelle = true },
                        kennung: "zahlungsquelle"
                    )
                }

                Section {
                    ForEach(haendler, id: \.metadaten.id) { einzelnerHaendler in
                        NavigationLink {
                            HaendlerDetailAnsicht(
                                haendler: einzelnerHaendler,
                                repositories: repositories,
                                onAenderung: { await laden() }
                            )
                        } label: {
                            StammdatenZeile(
                                name: einzelnerHaendler.anzeigename,
                                symbol: einzelnerHaendler.symbol,
                                farbeHex: nil,
                                archiviert: einzelnerHaendler.archiviert
                            )
                        }
                    }
                } header: {
                    kopfzeile(
                        titel: "verwaltung.haendler.titel", aktion: { zeigtNeuerHaendler = true },
                        kennung: "haendler")
                }

                Section {
                    NavigationLink {
                        RegelnAnsicht(repositories: repositories)
                    } label: {
                        Label("regeln.titel", systemImage: "arrow.triangle.2.circlepath")
                    }
                    .accessibilityIdentifier("verwaltung.regeln.eintrag")

                    NavigationLink {
                        PapierkorbAnsicht(repositories: repositories)
                    } label: {
                        Label("papierkorb.titel", systemImage: "trash")
                    }
                    .accessibilityIdentifier("verwaltung.papierkorb.eintrag")

                    NavigationLink {
                        SicherungenAnsicht(repositories: repositories)
                    } label: {
                        Label("sicherung.titel", systemImage: "externaldrive")
                    }
                    .accessibilityIdentifier("verwaltung.sicherung.eintrag")
                }
            }
            .navigationTitle("navigation.tab.verwaltung")
            .accessibilityIdentifier("verwaltung.liste")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Toggle("verwaltung.nur_aktive_anzeigen", isOn: $nurAktiveAnzeigen)
                        .toggleStyle(.button)
                        .accessibilityIdentifier("verwaltung.nur_aktive_anzeigen")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    EditButton()
                }
            }
            .task { await laden() }
            .onChange(of: nurAktiveAnzeigen) {
                Task { await laden() }
            }
            .sheet(isPresented: $zeigtNeueKategorie) {
                StammdatenFormularAnsicht(titel: "verwaltung.kategorie.neu", zeigtFarbe: true) { name, symbol, farbe in
                    await kategorieAnlegen(name: name, symbol: symbol, farbe: farbe)
                }
            }
            .sheet(isPresented: $zeigtNeueZahlungsquelle) {
                StammdatenFormularAnsicht(titel: "verwaltung.zahlungsquelle.neu", zeigtFarbe: false) {
                    name, symbol, _ in
                    await zahlungsquelleAnlegen(name: name, symbol: symbol)
                }
            }
            .sheet(isPresented: $zeigtNeuerHaendler) {
                HaendlerFormularAnsicht(
                    titel: "verwaltung.haendler.neu",
                    hatLogo: false,
                    repositories: repositories
                ) { name, symbol, standardKategorieID in
                    await haendlerAnlegen(name: name, symbol: symbol, standardKategorieID: standardKategorieID)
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
    }

    private func kopfzeile(titel: LocalizedStringKey, aktion: @escaping () -> Void, kennung: String) -> some View {
        HStack {
            Text(titel)
            Spacer()
            Button(action: aktion) {
                Image(systemName: "plus.circle.fill")
            }
            .accessibilityIdentifier("verwaltung.\(kennung).neu.schaltflaeche")
        }
    }

    private func laden() async {
        do {
            async let geladeneKategorien = repositories.kategorien.alle(einschliesslichArchivierter: !nurAktiveAnzeigen)
            async let geladeneZahlungsquellen = repositories.zahlungsquellen.alle(
                einschliesslichArchivierter: !nurAktiveAnzeigen)
            async let geladeneHaendler = repositories.haendler.alle(einschliesslichArchivierter: !nurAktiveAnzeigen)
            kategorien = try await geladeneKategorien
            zahlungsquellen = try await geladeneZahlungsquellen
            haendler = try await geladeneHaendler
            aktiveZahlungsquellen =
                nurAktiveAnzeigen ? zahlungsquellen : zahlungsquellen.filter { !$0.archiviert }
        } catch {
            fehlermeldung = error.localizedDescription
        }
    }

    private func kategorieAnlegen(name: String, symbol: String?, farbe: String?) async -> String? {
        let heute = uhr.heute()
        do {
            let bestehende = try await repositories.kategorien.alle(einschliesslichArchivierter: true)
            let kategorie = try Kategorie(
                metadaten: .neuAngelegt(heute: heute),
                name: name,
                symbol: symbol,
                farbe: farbe,
                sortierung: bestehende.count
            )
            _ = try await repositories.kategorien.speichern(kategorie, heute: heute)
            await laden()
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    private func zahlungsquelleAnlegen(name: String, symbol: String?) async -> String? {
        let heute = uhr.heute()
        do {
            let bestehende = try await repositories.zahlungsquellen.alle(einschliesslichArchivierter: true)
            let zahlungsquelle = try Zahlungsquelle(
                metadaten: .neuAngelegt(heute: heute),
                name: name,
                symbol: symbol,
                sortierung: bestehende.count
            )
            _ = try await repositories.zahlungsquellen.speichern(zahlungsquelle, heute: heute)
            await laden()
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    private func haendlerAnlegen(name: String, symbol: String?, standardKategorieID: UUID?) async -> String? {
        let heute = uhr.heute()
        do {
            let neuerHaendler = try Haendler(
                metadaten: .neuAngelegt(heute: heute),
                anzeigename: name,
                standardKategorieID: standardKategorieID,
                symbol: symbol
            )
            _ = try await repositories.haendler.speichern(neuerHaendler, heute: heute)
            await laden()
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    private func kategorienVerschieben(von quelle: IndexSet, nach ziel: Int) {
        var neueReihenfolge = kategorien
        neueReihenfolge.move(fromOffsets: quelle, toOffset: ziel)
        kategorien = neueReihenfolge
        Task { await kategorienSortierungSpeichern(neueReihenfolge) }
    }

    private func kategorienSortierungSpeichern(_ liste: [Kategorie]) async {
        let heute = uhr.heute()
        for (index, kategorie) in liste.enumerated() where kategorie.sortierung != index {
            do {
                let aktualisiert = try Kategorie(
                    metadaten: kategorie.metadaten,
                    name: kategorie.name,
                    symbol: kategorie.symbol,
                    farbe: kategorie.farbe,
                    sortierung: index,
                    istSystemkategorie: kategorie.istSystemkategorie,
                    archiviert: kategorie.archiviert,
                    istAngeheftet: kategorie.istAngeheftet
                )
                _ = try await repositories.kategorien.speichern(aktualisiert, heute: heute)
            } catch {
                fehlermeldung = error.localizedDescription
            }
        }
        await laden()
    }

    private func zahlungsquellenVerschieben(von quelle: IndexSet, nach ziel: Int) {
        var neueReihenfolge = zahlungsquellen
        neueReihenfolge.move(fromOffsets: quelle, toOffset: ziel)
        zahlungsquellen = neueReihenfolge
        Task { await zahlungsquellenSortierungSpeichern(neueReihenfolge) }
    }

    private func zahlungsquellenSortierungSpeichern(_ liste: [Zahlungsquelle]) async {
        let heute = uhr.heute()
        for (index, zahlungsquelle) in liste.enumerated() where zahlungsquelle.sortierung != index {
            do {
                let aktualisiert = try Zahlungsquelle(
                    metadaten: zahlungsquelle.metadaten,
                    name: zahlungsquelle.name,
                    symbol: zahlungsquelle.symbol,
                    sortierung: index,
                    // Ohne diese Weitergabe trüge die neu gebaute Fassung den Vorgabewert `false` und
                    // hätte die Standardmarkierung beim Umsortieren still gelöscht.
                    // `speichern(_:heute:)` ignoriert das Feld inzwischen ohnehin (E-10); beides
                    // zusammen macht den Pfad unabhängig von einer einzelnen Schutzschicht.
                    istStandard: zahlungsquelle.istStandard,
                    archiviert: zahlungsquelle.archiviert
                )
                _ = try await repositories.zahlungsquellen.speichern(aktualisiert, heute: heute)
            } catch {
                fehlermeldung = error.localizedDescription
            }
        }
        await laden()
    }
}
