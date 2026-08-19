import AusgabenDomain
import SwiftUI
import UniformTypeIdentifiers

/// Verwaltung lokaler Sicherungsstände (F-22, ADR-007 §4.3/§4.4) und Einstieg in den Import-Ablauf
/// (`ImportAnsicht`).
struct SicherungenAnsicht: View {
    let repositories: AppRepositories
    private let uhr: any Uhr = SystemUhr()

    @State private var eintraege: [SicherungsEintrag] = []
    @State private var fehlermeldung: String?
    @State private var wirdGesichert = false
    @State private var zeigtImport = false
    @State private var exportDokument: SicherungsDateiDokument?
    @State private var zeigtExporter = false

    var body: some View {
        Group {
            if eintraege.isEmpty {
                ContentUnavailableView {
                    Label("sicherung.titel", systemImage: "externaldrive")
                } description: {
                    Text("sicherung.leer")
                }
                .accessibilityIdentifier("sicherung.leer")
            } else {
                List(eintraege, id: \.id) { eintrag in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(eintrag.erstelltAm.formatiertFuerAnzeige())
                            Text(anlassText(eintrag.grund))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        if eintrag.angeheftet {
                            Image(systemName: "pin.fill")
                                .foregroundStyle(.secondary)
                                .accessibilityIdentifier("sicherung.angeheftet.symbol")
                        }
                        Spacer()
                        Button {
                            Task { await teilen(eintrag) }
                        } label: {
                            Image(systemName: "square.and.arrow.up")
                        }
                        .accessibilityIdentifier("sicherung.teilen.schaltflaeche")
                    }
                    .accessibilityIdentifier("sicherung.zeile")
                }
                .accessibilityIdentifier("sicherung.liste")
            }
        }
        .navigationTitle("sicherung.titel")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("sicherung.jetzt_sichern") {
                    Task { await jetztSichern() }
                }
                .disabled(wirdGesichert)
                .accessibilityIdentifier("sicherung.jetzt_sichern.schaltflaeche")
            }
            ToolbarItem(placement: .topBarLeading) {
                Button("sicherung.importieren") {
                    zeigtImport = true
                }
                .accessibilityIdentifier("sicherung.import.schaltflaeche")
            }
        }
        .task { await laden() }
        .sheet(isPresented: $zeigtImport) {
            ImportAnsicht(repositories: repositories) {
                await laden()
            }
        }
        .fileExporter(
            isPresented: $zeigtExporter,
            document: exportDokument,
            contentType: .json,
            defaultFilename: dateinameFuerExport()
        ) { _ in
            exportDokument = nil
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

    private func anlassText(_ grund: SicherungsGrund) -> LocalizedStringKey {
        switch grund {
        case .manuell: return "sicherung.anlass.manuell"
        case .vorImport: return "sicherung.anlass.vor_import"
        }
    }

    private func dateinameFuerExport() -> String {
        "Ausgaben-Sicherung"
    }

    private func laden() async {
        do {
            eintraege = try await repositories.sicherungsVerwaltung.alle()
        } catch {
            fehlermeldung = error.localizedDescription
        }
    }

    /// Baut den vollständigen JSON-Export (ADR-007 §4.1) und legt ihn als neuen, manuellen
    /// Sicherungsstand an (F-22).
    private func jetztSichern() async {
        wirdGesichert = true
        defer { wirdGesichert = false }
        do {
            let heute = uhr.heute()
            let datei = try await ExportErzeugung().erzeugen(
                kategorieRepository: repositories.kategorien,
                unterkategorieRepository: repositories.unterkategorien,
                haendlerRepository: repositories.haendler,
                zahlungsquelleRepository: repositories.zahlungsquellen,
                ausgabeRepository: repositories.ausgaben,
                grabsteinRepository: repositories.grabsteine,
                installationszustandSpeicher: repositories.installationszustand,
                appVersion: appVersion(),
                heute: heute
            )
            let daten = try JSONEncoder().encode(datei)
            _ = try await repositories.sicherungsVerwaltung.anlegen(
                daten: daten, grund: .manuell, formatVersion: datei.formatVersion, heute: heute
            )
            await laden()
        } catch {
            fehlermeldung = error.localizedDescription
        }
    }

    private func teilen(_ eintrag: SicherungsEintrag) async {
        do {
            let daten = try await repositories.sicherungsVerwaltung.daten(fuer: eintrag)
            exportDokument = SicherungsDateiDokument(daten: daten)
            zeigtExporter = true
        } catch {
            fehlermeldung = error.localizedDescription
        }
    }

    private func appVersion() -> String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
    }
}
