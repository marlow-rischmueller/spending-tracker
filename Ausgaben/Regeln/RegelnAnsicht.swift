import AusgabenDomain
import SwiftUI

/// Regelübersicht (Kapitel 4: „Die Regelübersicht zeigt aktive, pausierte und archivierte Regeln
/// getrennt"). Einstieg über `VerwaltungAnsicht`.
struct RegelnAnsicht: View {
    let repositories: AppRepositories
    private let uhr: any Uhr = SystemUhr()

    private struct RegelZeile: Identifiable {
        let serie: WiederholungsSerie
        let status: WiederholungsSerieStatus
        let vorlage: WiederholungsVorlage?
        let intervall: Wiederholungsintervall?
        var id: UUID { serie.metadaten.id }
    }

    @State private var aktiveRegeln: [RegelZeile] = []
    @State private var pausierteRegeln: [RegelZeile] = []
    @State private var gekuendigteRegeln: [RegelZeile] = []
    @State private var kategorienNachID: [UUID: Kategorie] = [:]
    @State private var zeigtNeueRegel = false
    @State private var wirdAktualisiert = false
    @State private var aktualisierungsErgebnis: String?
    @State private var fehlermeldung: String?

    var body: some View {
        NavigationStack {
            Group {
                if aktiveRegeln.isEmpty && pausierteRegeln.isEmpty && gekuendigteRegeln.isEmpty {
                    ContentUnavailableView {
                        Label("regeln.titel", systemImage: "arrow.triangle.2.circlepath")
                    } description: {
                        Text("regeln.leer")
                    }
                    .accessibilityIdentifier("regeln.leer")
                } else {
                    List {
                        regelSektion("regeln.abschnitt.aktiv", zeilen: aktiveRegeln, kennung: "aktiv")
                        regelSektion("regeln.abschnitt.pausiert", zeilen: pausierteRegeln, kennung: "pausiert")
                        regelSektion("regeln.abschnitt.gekuendigt", zeilen: gekuendigteRegeln, kennung: "gekuendigt")
                    }
                    .accessibilityIdentifier("regeln.liste")
                }
            }
            .navigationTitle("regeln.titel")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        zeigtNeueRegel = true
                    } label: {
                        Image(systemName: "plus.circle.fill")
                    }
                    .accessibilityIdentifier("regeln.neu.schaltflaeche")
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button("regeln.jetzt_aktualisieren") {
                        jetztAktualisieren()
                    }
                    .disabled(wirdAktualisiert)
                    .accessibilityIdentifier("regeln.jetzt_aktualisieren.schaltflaeche")
                }
            }
            .task { await laden() }
            .sheet(isPresented: $zeigtNeueRegel) {
                RegelAnlageAnsicht(repositories: repositories) {
                    await laden()
                }
            }
            .alert(
                "regeln.jetzt_aktualisieren.ergebnis.titel",
                isPresented: Binding(
                    get: { aktualisierungsErgebnis != nil },
                    set: { istPraesentiert in
                        if !istPraesentiert { aktualisierungsErgebnis = nil }
                    }
                )
            ) {
                Button("allgemein.ok", role: .cancel) {}
            } message: {
                Text(aktualisierungsErgebnis ?? "")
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

    @ViewBuilder
    private func regelSektion(_ titel: LocalizedStringKey, zeilen: [RegelZeile], kennung: String) -> some View {
        if !zeilen.isEmpty {
            Section(titel) {
                ForEach(zeilen) { zeile in
                    NavigationLink {
                        RegelDetailAnsicht(repositories: repositories, serieID: zeile.serie.metadaten.id) {
                            await laden()
                        }
                    } label: {
                        regelZeileInhalt(zeile)
                    }
                    .accessibilityIdentifier("regeln.zeile.\(kennung)")
                }
            }
        }
    }

    private func regelZeileInhalt(_ zeile: RegelZeile) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(regelName(zeile))
                .font(.body)
            if let vorlage = zeile.vorlage {
                Text(vorlage.betrag.formatiert())
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func regelName(_ zeile: RegelZeile) -> String {
        if let name = zeile.serie.name, !name.isEmpty { return name }
        if let kategorieID = zeile.vorlage?.kategorieID, let kategorie = kategorienNachID[kategorieID] {
            return kategorie.name
        }
        return String(localized: "regeln.ohne_namen")
    }

    private func laden() async {
        do {
            let heute = uhr.heute()
            async let serien = repositories.wiederholungsSerien.alle()
            async let kategorien = repositories.kategorien.alle(einschliesslichArchivierter: true)
            let geladeneSerien = try await serien
            kategorienNachID = Dictionary(
                try await kategorien.map { ($0.metadaten.id, $0) },
                uniquingKeysWith: { erste, _ in erste }
            )

            var aktive: [RegelZeile] = []
            var pausierte: [RegelZeile] = []
            var gekuendigte: [RegelZeile] = []

            for serie in geladeneSerien {
                let versionen = try await repositories.wiederholungsRegelVersionen.versionen(
                    serieID: serie.metadaten.id)
                let pausen = try await repositories.wiederholungspausen.pausen(serieID: serie.metadaten.id)
                let status = WiederholungsSerieStatus.ermitteln(serie: serie, pausen: pausen, heute: heute)
                let offeneVersion = versionen.first { $0.wirksamBis == nil }
                let zeile = RegelZeile(
                    serie: serie,
                    status: status,
                    vorlage: offeneVersion?.vorlage,
                    intervall: offeneVersion?.intervall
                )
                switch status {
                case .aktiv: aktive.append(zeile)
                case .pausiert: pausierte.append(zeile)
                case .gekuendigt: gekuendigte.append(zeile)
                }
            }

            aktiveRegeln = aktive
            pausierteRegeln = pausierte
            gekuendigteRegeln = gekuendigte
        } catch {
            fehlermeldung = error.localizedDescription
        }
    }

    private func jetztAktualisieren() {
        wirdAktualisiert = true
        Task {
            defer { wirdAktualisiert = false }
            do {
                let heute = uhr.heute()
                let ergebnis = try await repositories.wiederholungsRegelverwaltung.lauf.durchfuehren(heute: heute)
                let anzahl = ergebnis.neueAusgabenJeSerie.values.reduce(0) { $0 + $1.count }
                aktualisierungsErgebnis =
                    anzahl == 0
                    ? String(localized: "regeln.jetzt_aktualisieren.ergebnis.keine")
                    : String(format: String(localized: "regeln.jetzt_aktualisieren.ergebnis.anzahl"), anzahl)
                await laden()
            } catch {
                fehlermeldung = error.localizedDescription
            }
        }
    }
}
