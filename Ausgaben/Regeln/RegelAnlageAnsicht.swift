import AusgabenDomain
import SwiftUI

/// Eine neue wiederkehrende Regel anlegen (F-11, F-13, F-16).
///
/// Kein Anker-Feld (P8-Akzeptanzmatrix Entscheidung 7 – ADR-005 §4.3): Der Anker wird beim Anlegen
/// immer aus `startdatum` abgeleitet, `anker: nil` an die Domäne übergeben.
struct RegelAnlageAnsicht: View {
    let repositories: AppRepositories
    let onGespeichert: () async -> Void

    @Environment(\.dismiss) private var dismiss
    private let uhr: any Uhr = SystemUhr()

    @State private var name = ""
    // Opus-Review-Befund B-3: `Date()` ist „jetzt" inklusive Uhrzeit, kein UTC-Kalendertag – zusammen
    // mit der UTC-Zeitzonenumgebung des DatePickers unten führte das nahe Mitternacht je nach
    // Zeitzone zu einem stillen Tagesversatz (`Kalendertag(ausUTCDatum:)` läse „gestern"/„morgen").
    // `SystemUhr().heute().alsUTCDatum()` ist bereits das etablierte Muster dafür (siehe
    // `ErfassungDetailAnsicht`, `RegelInhaltAendernAnsicht`, `RegelRhythmusAendernAnsicht`).
    @State private var startdatum = SystemUhr().heute().alsUTCDatum()
    @State private var anzeigeEinheit: IntervallAnzeigeEinheit = .monate
    @State private var vielfaches = 1
    @State private var nacherzeugungsWahl: NacherzeugungsWahl?
    @State private var zustand = VorlagenFelderZustand()
    @State private var aktiveKategorien: [Kategorie] = []
    @State private var wirdGespeichert = false
    @State private var fehlermeldung: String?

    private var heute: Kalendertag { uhr.heute() }
    private var startdatumKalendertag: Kalendertag? { try? Kalendertag(ausUTCDatum: startdatum) }
    private var startdatumInVergangenheit: Bool {
        guard let startdatumKalendertag else { return false }
        return startdatumKalendertag < heute
    }

    private var kannSpeichern: Bool {
        guard zustand.kategorieIstGesetzt, zustand.betragIstGueltig, !wirdGespeichert else { return false }
        return !startdatumInVergangenheit || nacherzeugungsWahl != nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("regeln.anlage.name.titel") {
                    TextField("regeln.anlage.name.platzhalter", text: $name)
                        .accessibilityIdentifier("regeln.anlage.name")
                }

                Section("regeln.anlage.startdatum.titel") {
                    DatePicker(
                        "regeln.anlage.startdatum.titel",
                        selection: $startdatum,
                        displayedComponents: .date
                    )
                    .labelsHidden()
                    .environment(\.timeZone, TimeZone(identifier: "UTC") ?? .gmt)
                    .accessibilityIdentifier("regeln.anlage.startdatum")
                }

                Section("regeln.intervall.titel") {
                    IntervallAuswahl(anzeigeEinheit: $anzeigeEinheit, vielfaches: $vielfaches)
                }

                if startdatumInVergangenheit {
                    f16Auswahl
                }

                VorlagenFelderAbschnitte(zustand: zustand, repositories: repositories, kategorien: aktiveKategorien)
            }
            .navigationTitle("regeln.anlage.titel")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("allgemein.abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("allgemein.speichern") { speichern() }
                        .accessibilityIdentifier("regeln.anlage.speichern")
                        .disabled(!kannSpeichern)
                }
            }
            .disabled(wirdGespeichert)
            .task { await initialLaden() }
            .onChange(of: startdatumInVergangenheit) { _, istInVergangenheit in
                if !istInVergangenheit { nacherzeugungsWahl = nil }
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

    /// F-16-Pflichtauswahl mit sichtbarer Wirkungsbeschreibung je Option, bevor „Speichern" aktivierbar
    /// ist (P8-Akzeptanzmatrix Entscheidung 15, Invariante 10) – keine Vorbelegung (Invariante 6).
    private var f16Auswahl: some View {
        Section("regeln.anlage.f16.titel") {
            Button {
                nacherzeugungsWahl = .nurAbHeute
            } label: {
                f16Option(
                    ausgewaehlt: nacherzeugungsWahl == .nurAbHeute,
                    titel: "regeln.anlage.f16.nur_ab_heute",
                    beschreibung: "regeln.anlage.f16.nur_ab_heute.beschreibung"
                )
            }
            .accessibilityIdentifier("regeln.anlage.f16.nur_ab_heute")

            Button {
                nacherzeugungsWahl = .vergangeneTermineNacherzeugen
            } label: {
                f16Option(
                    ausgewaehlt: nacherzeugungsWahl == .vergangeneTermineNacherzeugen,
                    titel: "regeln.anlage.f16.vergangene_nacherzeugen",
                    beschreibung: "regeln.anlage.f16.vergangene_nacherzeugen.beschreibung"
                )
            }
            .accessibilityIdentifier("regeln.anlage.f16.vergangene_nacherzeugen")
        }
    }

    private func f16Option(ausgewaehlt: Bool, titel: LocalizedStringKey, beschreibung: LocalizedStringKey) -> some View
    {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Image(systemName: ausgewaehlt ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(ausgewaehlt ? Color.accentColor : Color.secondary)
                Text(titel)
                    .foregroundStyle(.primary)
            }
            Text(beschreibung)
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier(
                    ausgewaehlt
                        ? "regeln.anlage.f16.beschreibung.sichtbar"
                        : "regeln.anlage.f16.beschreibung"
                )
        }
    }

    private func initialLaden() async {
        do {
            aktiveKategorien = try await repositories.kategorien.alle(einschliesslichArchivierter: false)
            try await zustand.initialLaden(repositories: repositories, kategorien: aktiveKategorien)
        } catch {
            fehlermeldung = error.localizedDescription
        }
    }

    private func speichern() {
        guard let startdatumKalendertag else { return }
        wirdGespeichert = true
        Task {
            do {
                let vorlage = try zustand.vorlageErzeugen()
                let intervall = try Wiederholungsintervall(einheit: anzeigeEinheit.einheit, vielfaches: vielfaches)
                let getrimmterName = name.trimmingCharacters(in: .whitespacesAndNewlines)
                _ = try await repositories.wiederholungsRegelverwaltung.serieAnlegen(
                    name: getrimmterName.isEmpty ? nil : getrimmterName,
                    startdatum: startdatumKalendertag,
                    intervall: intervall,
                    anker: nil,
                    vorlage: vorlage,
                    nacherzeugungsWahl: nacherzeugungsWahl,
                    heute: heute
                )
                wirdGespeichert = false
                await onGespeichert()
                dismiss()
            } catch {
                wirdGespeichert = false
                fehlermeldung = error.localizedDescription
            }
        }
    }
}
