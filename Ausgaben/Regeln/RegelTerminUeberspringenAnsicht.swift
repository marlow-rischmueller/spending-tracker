import AusgabenDomain
import SwiftUI

/// Bestätigt das Überspringen eines einzelnen, noch nicht erzeugten Termins (F-15). Eigener kleiner
/// Bildschirm statt eines nativen `.confirmationDialog` – konsistent mit dem in `ImportAnsicht`
/// etablierten Muster für kritische Aktionen (P8-Akzeptanzmatrix Entscheidung 8). Überspringen ist
/// nicht rückgängig zu machen (P7-Entscheidung 9: keine `loeschen`-Methode), daher wie Kündigen
/// behandelt (Entscheidung 11), nicht wie eine per Rückgängig-Banner umkehrbare Aktion.
struct RegelTerminUeberspringenAnsicht: View {
    let repositories: AppRepositories
    let serieID: UUID
    let datum: Kalendertag
    let onGespeichert: () async -> Void

    @Environment(\.dismiss) private var dismiss
    private let uhr: any Uhr = SystemUhr()

    @State private var wirdGespeichert = false
    @State private var fehlermeldung: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("regeln.ueberspringen.termin", value: datum.formatiertFuerAnzeige())
                    Text("regeln.ueberspringen.hinweis")
                        .font(.caption)
                        .foregroundStyle(.red)
                        .accessibilityIdentifier("regeln.ueberspringen.hinweis")
                }
                Section {
                    Button("regeln.ueberspringen.bestaetigen") { ueberspringen() }
                        .foregroundStyle(.red)
                        .disabled(wirdGespeichert)
                        .accessibilityIdentifier("regeln.ueberspringen.bestaetigen")
                }
            }
            .navigationTitle("regeln.ueberspringen.titel")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("allgemein.abbrechen") { dismiss() }
                }
            }
            .disabled(wirdGespeichert)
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

    private func ueberspringen() {
        wirdGespeichert = true
        Task {
            do {
                let heute = uhr.heute()
                let versionen = try await repositories.wiederholungsRegelVersionen.versionen(serieID: serieID)
                guard
                    let zustaendigeVersion = versionen.first(where: { version in
                        version.wirksamAb <= datum && (version.wirksamBis.map { $0 >= datum } ?? true)
                    })
                else {
                    throw RegelTerminUeberspringenFehler.keineZustaendigeVersion
                }
                let vorkommnis = try WiederholungsVorkommnis(
                    metadaten: .neuAngelegt(heute: heute),
                    serieID: serieID,
                    faelligkeitsdatum: datum,
                    status: .uebersprungen,
                    erzeugendeVersionID: zustaendigeVersion.metadaten.id,
                    ausgabeID: nil
                )
                _ = try await repositories.wiederholungsVorkommnisse.speichern(vorkommnis, heute: heute)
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

enum RegelTerminUeberspringenFehler: Error, Equatable {
    case keineZustaendigeVersion
}

extension RegelTerminUeberspringenFehler: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .keineZustaendigeVersion:
            return "Für dieses Datum wurde keine zuständige Regelversion gefunden."
        }
    }
}
