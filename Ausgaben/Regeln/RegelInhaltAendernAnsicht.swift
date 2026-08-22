import AusgabenDomain
import SwiftUI

/// Regel ab Stichtag inhaltlich ändern (F-14 auf Regelebene, UC-05) – Zeitplan bleibt unverändert
/// (ADR-005 §4.3: reine Inhaltsänderung übernimmt den Zeitplan der Vorgängerversion unverändert).
struct RegelInhaltAendernAnsicht: View {
    let repositories: AppRepositories
    let serieID: UUID
    let offeneVersion: WiederholungsRegelVersion
    let onGespeichert: () async -> Void

    @Environment(\.dismiss) private var dismiss
    private let uhr: any Uhr = SystemUhr()

    @State private var stichtag: Date
    @State private var zustand: VorlagenFelderZustand
    @State private var aktiveKategorien: [Kategorie] = []
    @State private var wirdGespeichert = false
    @State private var fehlermeldung: String?

    init(
        repositories: AppRepositories, serieID: UUID, offeneVersion: WiederholungsRegelVersion,
        onGespeichert: @escaping () async -> Void
    ) {
        self.repositories = repositories
        self.serieID = serieID
        self.offeneVersion = offeneVersion
        self.onGespeichert = onGespeichert
        // Opus-Review-Befund N-2: `heute` allein kann unterhalb der Picker-Untergrenze
        // `wirksamAb + 1` liegen (Normalfall direkt nach dem Anlegen einer Regel, wenn `heute ==
        // wirksamAb`) – der Picker zeigt dann einen irreführenden Wert, während „Speichern" ohne
        // erkennbaren Grund deaktiviert bleibt.
        let heute = SystemUhr().heute()
        let fruehesterStichtag = max(heute, offeneVersion.wirksamAb.plus(tage: 1))
        _stichtag = State(initialValue: fruehesterStichtag.alsUTCDatum())
        _zustand = State(initialValue: VorlagenFelderZustand(vorbelegteVorlage: offeneVersion.vorlage))
    }

    private var stichtagKalendertag: Kalendertag? { try? Kalendertag(ausUTCDatum: stichtag) }

    private var kannSpeichern: Bool {
        guard zustand.kategorieIstGesetzt, zustand.betragIstGueltig, !wirdGespeichert else { return false }
        guard let stichtagKalendertag else { return false }
        return stichtagKalendertag > offeneVersion.wirksamAb
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("regeln.aendern.stichtag.titel") {
                    DatePicker(
                        "regeln.aendern.stichtag.titel", selection: $stichtag,
                        in: offeneVersion.wirksamAb.plus(tage: 1).alsUTCDatum()...,
                        displayedComponents: .date
                    )
                    .labelsHidden()
                    .environment(\.timeZone, TimeZone(identifier: "UTC") ?? .gmt)
                    .accessibilityIdentifier("regeln.aendern.stichtag")
                    Text("regeln.aendern.inhalt.hinweis")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                VorlagenFelderAbschnitte(zustand: zustand, repositories: repositories, kategorien: aktiveKategorien)
            }
            .navigationTitle("regeln.aendern.inhalt.titel")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("allgemein.abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("allgemein.speichern") { speichern() }
                        .accessibilityIdentifier("regeln.aendern.inhalt.speichern")
                        .disabled(!kannSpeichern)
                }
            }
            .disabled(wirdGespeichert)
            .task { await initialLaden() }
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

    private func initialLaden() async {
        do {
            aktiveKategorien = try await repositories.kategorien.alle(einschliesslichArchivierter: false)
            try await zustand.initialLaden(repositories: repositories, kategorien: aktiveKategorien)
        } catch {
            fehlermeldung = error.localizedDescription
        }
    }

    private func speichern() {
        guard let stichtagKalendertag else { return }
        wirdGespeichert = true
        Task {
            do {
                let heute = uhr.heute()
                let neueVorlage = try zustand.vorlageErzeugen()
                _ = try await repositories.wiederholungsRegelverwaltung.regelAendern(
                    serieID: serieID,
                    stichtag: stichtagKalendertag,
                    neueVorlage: neueVorlage,
                    neuerZeitplan: nil,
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
