import AusgabenDomain
import SwiftUI

/// Überspringbarer Einrichtungsablauf beim ersten Start (F-01).
///
/// Die neun Standardkategorien werden auf beiden Wegen – „Überspringen" wie „Fertig" – angelegt: Die
/// App braucht sie, um überhaupt eine Ausgabe erfassen zu können (F-04), unabhängig davon, ob die
/// Person den Ablauf bewusst durchläuft. Der einzige Unterschied ist, ob zusätzlich die in dieser
/// Ansicht eingetragenen Zahlungsquellen übernommen werden. Kein anderer Einstiegspunkt der App zeigt
/// diese Ansicht erneut, solange mindestens eine Kategorie existiert (siehe `AusgabenApp`).
struct EinrichtungAnsicht: View {
    let ersteinrichtungAbschluss: any ErsteinrichtungAbschluss
    let uhr: any Uhr
    let onAbgeschlossen: () -> Void

    @State private var neueZahlungsquelle = ""
    @State private var zahlungsquellenEntwurf: [String] = []
    @State private var wirdGespeichert = false
    @State private var fehlermeldung: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(StandardKategorien.alle, id: \.name) { eintrag in
                        Label(eintrag.name, systemImage: eintrag.symbol)
                    }
                } header: {
                    Text("einrichtung.kategorien.titel")
                } footer: {
                    Text("einrichtung.kategorien.hinweis")
                }

                Section {
                    ForEach(zahlungsquellenEntwurf, id: \.self) { name in
                        Text(name)
                    }
                    .onDelete { indexSet in
                        zahlungsquellenEntwurf.remove(atOffsets: indexSet)
                    }
                    HStack {
                        TextField("einrichtung.zahlungsquelle.platzhalter", text: $neueZahlungsquelle)
                            .accessibilityIdentifier("einrichtung.zahlungsquelle.textfeld")
                            .onSubmit(zahlungsquelleHinzufuegen)
                        Button("einrichtung.zahlungsquelle.hinzufuegen", action: zahlungsquelleHinzufuegen)
                            .accessibilityIdentifier("einrichtung.zahlungsquelle.hinzufuegen")
                            .disabled(
                                neueZahlungsquelle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            )
                    }
                } header: {
                    Text("einrichtung.zahlungsquellen.titel")
                } footer: {
                    Text("einrichtung.zahlungsquellen.hinweis")
                }
            }
            .navigationTitle("einrichtung.titel")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("einrichtung.ueberspringen") {
                        abschliessen(mitZahlungsquellen: false)
                    }
                    .accessibilityIdentifier("einrichtung.ueberspringen")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("einrichtung.fertig") {
                        abschliessen(mitZahlungsquellen: true)
                    }
                    .fontWeight(.semibold)
                    .accessibilityIdentifier("einrichtung.fertig")
                }
            }
            .disabled(wirdGespeichert)
            .overlay {
                if wirdGespeichert {
                    ProgressView()
                }
            }
            .alert(
                "fehler.einrichtung.titel",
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
        .accessibilityIdentifier("einrichtung.ansicht")
    }

    private func zahlungsquelleHinzufuegen() {
        let name = neueZahlungsquelle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        zahlungsquellenEntwurf.append(name)
        neueZahlungsquelle = ""
    }

    private func abschliessen(mitZahlungsquellen: Bool) {
        wirdGespeichert = true
        Task {
            do {
                let heute = uhr.heute()
                let eingaben =
                    mitZahlungsquellen
                    ? zahlungsquellenEntwurf.map { StammdatenEinrichtung.ZahlungsquelleEingabe(name: $0) }
                    : []
                let hatEingerichtet = try await StammdatenEinrichtung(abschluss: ersteinrichtungAbschluss)
                    .abschliessen(zahlungsquellen: eingaben, heute: heute)
                wirdGespeichert = false
                if hatEingerichtet {
                    onAbgeschlossen()
                } else {
                    // Ein No-op bedeutet: Es existiert bereits ein Kategorienbestand. Diese Ansicht wird
                    // laut `AusgabenApp` nur bei leerem Bestand gezeigt – dieser Fall wäre also ein
                    // Zustandsfehler. Ohne Rückmeldung würden hier eingetragene Zahlungsquellen
                    // stillschweigend verworfen (N-2 der Opus-Nachprüfung).
                    fehlermeldung = String(localized: "fehler.einrichtung.bereits_eingerichtet")
                }
            } catch {
                wirdGespeichert = false
                fehlermeldung = error.localizedDescription
            }
        }
    }
}
