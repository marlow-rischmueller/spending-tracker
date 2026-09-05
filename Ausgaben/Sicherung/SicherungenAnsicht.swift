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
    /// Händler, deren Logo beim letzten Sichern nicht mitgesichert werden konnte (E-4, I-10) – samt
    /// des dazugehörigen Händlerbestands zum Auflösen der Namen.
    @State private var logoFehler: [LogoDateiFehler] = []
    @State private var haendler: [Haendler] = []

    var body: some View {
        Group {
            if !logoFehler.isEmpty {
                List {
                    LogoFehlerBericht(
                        titel: "sicherung.logos.unvollstaendig",
                        fehler: logoFehler,
                        haendler: haendler
                    )
                    Section {
                        Button("allgemein.ok") { logoFehler = [] }
                            .accessibilityIdentifier("sicherung.logo_bericht.ok.schaltflaeche")
                    } footer: {
                        Text("sicherung.logos.unvollstaendig.hinweis")
                    }
                }
                .accessibilityIdentifier("sicherung.logo_bericht.liste")
            } else if eintraege.isEmpty {
                ContentUnavailableView {
                    Label("sicherung.titel", systemImage: "externaldrive")
                } description: {
                    Text("sicherung.leer")
                }
                .accessibilityIdentifier("sicherung.leer")
            } else {
                List {
                    Section {
                        ForEach(eintraege, id: \.id) { eintrag in
                            sicherungsZeile(eintrag)
                        }
                    } footer: {
                        // Datenschutz- und Größenhinweis (Matrix §8, E-4, R-4): Seit Formatversion 2
                        // enthält die Sicherung auch die Händlerlogos im Klartext.
                        Text("sicherung.logos.groessenhinweis")
                    }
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

    private func sicherungsZeile(_ eintrag: SicherungsEintrag) -> some View {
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
            haendler = try await repositories.haendler.alle(einschliesslichArchivierter: true)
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
            let ergebnis = try await ExportErzeugung().erzeugen(
                kategorieRepository: repositories.kategorien,
                unterkategorieRepository: repositories.unterkategorien,
                haendlerRepository: repositories.haendler,
                zahlungsquelleRepository: repositories.zahlungsquellen,
                ausgabeRepository: repositories.ausgaben,
                grabsteinRepository: repositories.grabsteine,
                installationszustandSpeicher: repositories.installationszustand,
                haendlerLogoSpeicher: repositories.haendlerLogos,
                appVersion: appVersion(),
                heute: heute
            )
            let daten = try JSONEncoder().encode(ergebnis.datei)
            _ = try await repositories.sicherungsVerwaltung.anlegen(
                daten: daten, grund: .manuell, formatVersion: ergebnis.datei.formatVersion, heute: heute
            )
            await laden()
            // Der Bestand ist gesichert; unlesbare Logos werden danach vollständig und namentlich
            // gemeldet, statt still zu fehlen (E-4, I-10).
            logoFehler = ergebnis.logoFehler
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
