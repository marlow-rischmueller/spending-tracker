import AusgabenDomain
import SwiftUI

/// Die Vorlagenfelder-Sections für Regel-Formulare (`RegelAnlageAnsicht`, `RegelInhaltAendernAnsicht`)
/// – Betrag, Kategorie/Unterkategorie, Händler, Zahlungsquelle, Notiz. Lädt Unterkategorien beim
/// Kategoriewechsel sowie Zahlungsquellen/Händler einmalig selbst nach.
struct VorlagenFelderAbschnitte: View {
    @Bindable var zustand: VorlagenFelderZustand
    let repositories: AppRepositories
    let kategorien: [Kategorie]

    private var anzeigbareKategorien: [Kategorie] {
        guard let zusaetzlicheKategorie = zustand.zusaetzlicheKategorie,
            !kategorien.contains(where: { $0.metadaten.id == zusaetzlicheKategorie.metadaten.id })
        else {
            return kategorien
        }
        return (kategorien + [zusaetzlicheKategorie]).sorted { $0.sortierung < $1.sortierung }
    }

    private var anzeigbareHaendler: [Haendler] {
        zustand.haendler.filter { !$0.archiviert || $0.metadaten.id == zustand.haendlerID }
    }

    private var anzeigbareZahlungsquellen: [Zahlungsquelle] {
        zustand.zahlungsquellen.filter { !$0.archiviert || $0.metadaten.id == zustand.zahlungsquelleID }
    }

    var body: some View {
        Section("erfassung.detail.betrag.titel") {
            TextField("erfassung.detail.betrag.platzhalter", text: $zustand.betragEingabe)
                .keyboardType(.decimalPad)
                .accessibilityIdentifier("regeln.formular.betrag")
                // Opus-Review-Befund N-3: `zustand.betragFehler` wurde bislang nie gesetzt – die
                // Fehlerzeile unten war toter Code. Dasselbe verzögerte Anzeigemuster wie in
                // `ErfassungAnsicht`/`ErfassungDetailAnsicht` (Opus-Review-Befund B-19, P5).
                .onChange(of: zustand.betragEingabe) { _, neuerText in
                    betragFehlerVerzoegertAnzeigen(
                        fuer: neuerText, bisherigeAufgabe: &zustand.betragFehlerAufgabe
                    ) {
                        zustand.betragFehler = $0
                    }
                }
            if let betragFehler = zustand.betragFehler {
                Text(betragFehlermeldungsText(betragFehler))
                    .font(.caption)
                    .foregroundStyle(.red)
                    .accessibilityIdentifier("regeln.formular.betrag.fehlermeldung")
            }
        }

        Section("erfassung.detail.kategorie.titel") {
            Picker("erfassung.detail.kategorie.titel", selection: $zustand.kategorieID) {
                Text("erfassung.detail.kategorie.keine_auswahl").tag(UUID?.none)
                ForEach(anzeigbareKategorien, id: \.metadaten.id) { kategorie in
                    Label(kategorie.name, systemImage: kategorie.symbol ?? "circle")
                        .tag(Optional(kategorie.metadaten.id))
                }
            }
            .accessibilityIdentifier("regeln.formular.kategorie")
            // Opus-Review-Befund B-2: Ohne dieses Nachladen blieb der Unterkategorie-Picker in
            // `RegelAnlageAnsicht` nach jeder Kategoriewahl leer (F-13 über die UI unerreichbar), und
            // in `RegelInhaltAendernAnsicht` konnte eine Vorlage mit einer zur neuen Kategorie nicht
            // passenden `unterkategorieID` gespeichert werden – ein Zustand, den
            // `ReferentielleValidierung.unterkategorieGehoertNichtZurKategorie` an anderer Stelle im
            // Projekt bereits als Integritätsverletzung behandelt. Muster wie `ErfassungDetailAnsicht`.
            .onChange(of: zustand.kategorieID) { _, _ in
                zustand.unterkategorieID = nil
                Task {
                    try? await zustand.unterkategorienLaden(
                        repositories: repositories, einschliesslichAktueller: nil)
                }
            }

            if !zustand.unterkategorien.isEmpty {
                Picker("erfassung.detail.unterkategorie.titel", selection: $zustand.unterkategorieID) {
                    Text("erfassung.detail.unterkategorie.keine").tag(UUID?.none)
                    ForEach(zustand.unterkategorien, id: \.metadaten.id) { unterkategorie in
                        Text(unterkategorie.name).tag(Optional(unterkategorie.metadaten.id))
                    }
                }
                .accessibilityIdentifier("regeln.formular.unterkategorie")
            }
        }

        Section("erfassung.detail.haendler.titel") {
            Picker("erfassung.detail.haendler.titel", selection: $zustand.haendlerID) {
                Text("regeln.formular.haendler.keiner").tag(UUID?.none)
                ForEach(anzeigbareHaendler, id: \.metadaten.id) { haendler in
                    Text(haendler.anzeigename).tag(Optional(haendler.metadaten.id))
                }
            }
            .accessibilityIdentifier("regeln.formular.haendler")
            Text("regeln.formular.haendler.hinweis")
                .font(.caption)
                .foregroundStyle(.secondary)
        }

        Section("erfassung.detail.zahlungsquelle.titel") {
            Picker("erfassung.detail.zahlungsquelle.titel", selection: $zustand.zahlungsquelleID) {
                Text("erfassung.detail.zahlungsquelle.keine").tag(UUID?.none)
                ForEach(anzeigbareZahlungsquellen, id: \.metadaten.id) { zahlungsquelle in
                    Text(zahlungsquelle.name).tag(Optional(zahlungsquelle.metadaten.id))
                }
            }
            .accessibilityIdentifier("regeln.formular.zahlungsquelle")
        }

        Section("erfassung.detail.notiz.titel") {
            TextField("erfassung.detail.notiz.platzhalter", text: $zustand.notiz, axis: .vertical)
                .accessibilityIdentifier("regeln.formular.notiz")
        }
    }
}

extension VorlagenFelderZustand {
    /// Lädt Händler, Zahlungsquellen und (falls eine Kategorie bereits gewählt ist) Unterkategorien
    /// einmalig beim Öffnen des Formulars. Wirft weiter, statt Fehler zu verschlucken – der Aufrufer
    /// zeigt sie über seine eigene zentrale Fehlermeldung an (Muster wie `ErfassungDetailAnsicht`).
    @MainActor
    func initialLaden(repositories: AppRepositories, kategorien: [Kategorie]) async throws {
        async let geladeneHaendler = repositories.haendler.alle(einschliesslichArchivierter: true)
        async let geladeneZahlungsquellen = repositories.zahlungsquellen.alle(einschliesslichArchivierter: true)
        haendler = try await geladeneHaendler
        zahlungsquellen = try await geladeneZahlungsquellen
        try await unterkategorienLaden(repositories: repositories, einschliesslichAktueller: unterkategorieID)
        if let kategorieID, !kategorien.contains(where: { $0.metadaten.id == kategorieID }) {
            zusaetzlicheKategorie = try await repositories.kategorien.finden(id: kategorieID)
        }
    }

    @MainActor
    func unterkategorienLaden(repositories: AppRepositories, einschliesslichAktueller aktuelleID: UUID?) async throws {
        guard let kategorieID else {
            unterkategorien = []
            return
        }
        let alle = try await repositories.unterkategorien.fuerKategorie(kategorieID, einschliesslichArchivierter: true)
        unterkategorien = alle.filter { !$0.archiviert || $0.metadaten.id == aktuelleID }
    }
}
