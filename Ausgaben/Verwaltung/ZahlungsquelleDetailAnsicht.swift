import AusgabenDomain
import SwiftUI

/// Bearbeiten einer Zahlungsquelle – rein organisatorisch, ohne Konto- oder Kartendaten (F-08) – sowie
/// die Wahl der Standard-Zahlungsquelle (P9.1, E-10).
struct ZahlungsquelleDetailAnsicht: View {
    @State var zahlungsquelle: Zahlungsquelle
    let repositories: AppRepositories
    let onAenderung: () async -> Void

    private let uhr: any Uhr = SystemUhr()

    @State private var zeigtBearbeiten = false
    @State private var fehlermeldung: String?
    /// Alle nicht archivierten Zahlungsquellen – Grundlage sowohl für die Anzeige der wirksamen
    /// Standardquelle als auch für die Nachfolge-Auswahl beim Archivieren. Wird bei jeder Änderung neu
    /// geladen, weil beides vom Gesamtbestand abhängt und nicht von dieser einen Quelle.
    @State private var aktiveQuellen: [Zahlungsquelle] = []
    @State private var zeigtStandardUebergabe = false
    @State private var laeuftSchreibvorgang = false

    /// Die wirksame Standardquelle nach E-10 – bewusst nicht `zahlungsquelle.istStandard`: Bei genau
    /// einer aktiven Quelle ist diese auch ohne persistierte Markierung die Standardquelle, und genau
    /// das erlebt die Person in der Erfassung.
    private var wirksameStandardquelle: Zahlungsquelle? {
        StandardZahlungsquelle.ermitteln(aktiveQuellen)
    }

    private var istWirksameStandardquelle: Bool {
        wirksameStandardquelle?.metadaten.id == zahlungsquelle.metadaten.id
    }

    /// Die aktiven Quellen, die nach dem Archivieren dieser Quelle übrig blieben.
    private var verbleibendeQuellen: [Zahlungsquelle] {
        aktiveQuellen.filter { $0.metadaten.id != zahlungsquelle.metadaten.id }
    }

    var body: some View {
        List {
            Section {
                if let symbol = zahlungsquelle.symbol {
                    LabeledContent("stammdaten.formular.symbol") {
                        Image(systemName: symbol)
                    }
                }
                standardAbschnitt
                Button("allgemein.bearbeiten") { zeigtBearbeiten = true }
                    .accessibilityIdentifier("zahlungsquelle.bearbeiten.schaltflaeche")
                Button(zahlungsquelle.archiviert ? "stammdaten.entarchivieren" : "stammdaten.archivieren") {
                    archivierungUmschalten()
                }
                .accessibilityIdentifier("zahlungsquelle.archivieren.schaltflaeche")
            }
        }
        .disabled(laeuftSchreibvorgang)
        .navigationTitle(zahlungsquelle.name)
        .accessibilityIdentifier("zahlungsquelle.detail")
        .task { await aktiveQuellenLaden() }
        .sheet(isPresented: $zeigtBearbeiten) {
            StammdatenFormularAnsicht(
                titel: "allgemein.bearbeiten",
                name: zahlungsquelle.name,
                symbol: zahlungsquelle.symbol,
                zeigtFarbe: false
            ) { name, symbol, _ in
                await bearbeiten(name: name, symbol: symbol)
            }
        }
        .sheet(isPresented: $zeigtStandardUebergabe) {
            StandardquelleUebergabeAnsicht(verbleibende: verbleibendeQuellen) { nachfolge in
                zeigtStandardUebergabe = false
                archivierenMitUebergabe(an: nachfolge)
            } onAbbrechen: {
                zeigtStandardUebergabe = false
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

    /// Kennzeichnung und Wahl der Standardquelle. Für eine archivierte Quelle gibt es beides bewusst
    /// nicht: Sie kann nach I-6 nie Standardquelle sein.
    @ViewBuilder
    private var standardAbschnitt: some View {
        if !zahlungsquelle.archiviert {
            if istWirksameStandardquelle {
                LabeledContent("zahlungsquelle.standard.titel") {
                    Label("zahlungsquelle.standard.aktiv", systemImage: "checkmark.circle.fill")
                        .labelStyle(.titleAndIcon)
                }
                .accessibilityIdentifier("zahlungsquelle.standard.aktiv")
            } else {
                Button("zahlungsquelle.standard.festlegen") { alsStandardFestlegen() }
                    .accessibilityIdentifier("zahlungsquelle.standard.festlegen.schaltflaeche")
            }
        }
    }

    private func aktiveQuellenLaden() async {
        do {
            aktiveQuellen = try await repositories.zahlungsquellen.alle(einschliesslichArchivierter: false)
        } catch {
            fehlermeldung = error.localizedDescription
        }
    }

    private func bearbeiten(name: String, symbol: String?) async -> String? {
        let heute = uhr.heute()
        do {
            let aktualisiert = try Zahlungsquelle(
                metadaten: zahlungsquelle.metadaten,
                name: name,
                symbol: symbol,
                sortierung: zahlungsquelle.sortierung,
                // Die Markierung reist unverändert mit. `speichern(_:heute:)` ignoriert sie ohnehin
                // (E-10) – sie hier trotzdem korrekt zu übergeben, hält den Wert im Formularpfad
                // wahrheitsgemäß, statt sich auf die Schutzfunktion der Repository-Schicht zu verlassen.
                istStandard: zahlungsquelle.istStandard,
                archiviert: zahlungsquelle.archiviert
            )
            zahlungsquelle = try await repositories.zahlungsquellen.speichern(aktualisiert, heute: heute)
            await aktiveQuellenLaden()
            await onAenderung()
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    private func alsStandardFestlegen() {
        schreibvorgang {
            try await repositories.zahlungsquellen.standardZahlungsquelleSetzen(
                id: zahlungsquelle.metadaten.id,
                heute: uhr.heute()
            )
        }
    }

    /// Beim Archivieren der wirksamen Standardquelle wird die Nachfolge **vor** dem Abschluss
    /// entschieden (E-10): Ohne diese Entscheidung gäbe es entweder eine zufällige Auswahl oder
    /// unbemerkt keine Standardquelle mehr. Jede andere Quelle archiviert unverändert wie bisher.
    private func archivierungUmschalten() {
        if zahlungsquelle.archiviert {
            schreibvorgang {
                _ = try await repositories.zahlungsquellen.speichern(
                    zahlungsquelle.entarchivieren(),
                    heute: uhr.heute()
                )
            }
            return
        }
        // Die Sperre gilt schon für den Vorlauf (Nachladen des aktiven Bestands, Entscheidung
        // Sheet/Direktarchivierung): `schreibvorgang(_:)` setzt sie sonst erst später, und ein
        // Doppeltipp in diesem Fenster startete zwei Abläufe.
        laeuftSchreibvorgang = true
        Task {
            await aktiveQuellenLaden()
            guard fehlermeldung == nil else {
                laeuftSchreibvorgang = false
                return
            }
            if istWirksameStandardquelle {
                laeuftSchreibvorgang = false
                zeigtStandardUebergabe = true
            } else {
                schreibvorgang {
                    _ = try await repositories.zahlungsquellen.speichern(
                        zahlungsquelle.archivieren(),
                        heute: uhr.heute()
                    )
                }
            }
        }
    }

    private func archivierenMitUebergabe(an nachfolge: UUID?) {
        schreibvorgang {
            try await repositories.zahlungsquellen.archivierenMitStandardwechsel(
                id: zahlungsquelle.metadaten.id,
                neuerStandard: nachfolge,
                heute: uhr.heute()
            )
        }
    }

    /// Gemeinsamer Rahmen für alle vier Schreibpfade dieser Ansicht: Sperre gegen Doppelauslösung,
    /// anschließendes Nachladen der eigenen Fassung **und** des aktiven Bestands (beides kann sich
    /// durch einen Standardwechsel geändert haben) sowie einheitliche Fehlermeldung.
    private func schreibvorgang(_ aktion: @escaping () async throws -> Void) {
        laeuftSchreibvorgang = true
        Task {
            do {
                try await aktion()
                if let aktualisiert = try await repositories.zahlungsquellen.finden(id: zahlungsquelle.metadaten.id) {
                    zahlungsquelle = aktualisiert
                }
                await aktiveQuellenLaden()
                laeuftSchreibvorgang = false
                await onAenderung()
            } catch {
                laeuftSchreibvorgang = false
                fehlermeldung = error.localizedDescription
            }
        }
    }
}

/// Die erzwungene Nachfolgeentscheidung beim Archivieren der Standardquelle (E-10).
///
/// Drei Fälle, alle mit ausdrücklicher Bestätigung und ohne jede Vorauswahl:
/// mehrere verbleibende Quellen → Auswahlliste; genau eine → namentliche Übernahme; keine → Hinweis,
/// dass danach keine Standardquelle existiert.
private struct StandardquelleUebergabeAnsicht: View {
    let verbleibende: [Zahlungsquelle]
    let onBestaetigen: (UUID?) -> Void
    let onAbbrechen: () -> Void

    /// Bewusst ohne Vorbelegung – E-10 verlangt „Auswahlliste **ohne Vorauswahl**".
    @State private var auswahl: UUID?

    private var kannBestaetigen: Bool {
        verbleibende.count < 2 || auswahl != nil
    }

    var body: some View {
        NavigationStack {
            Form {
                if verbleibende.count >= 2 {
                    Section {
                        ForEach(verbleibende, id: \.metadaten.id) { quelle in
                            Button {
                                auswahl = quelle.metadaten.id
                            } label: {
                                HStack {
                                    Text(quelle.name)
                                    Spacer()
                                    if auswahl == quelle.metadaten.id {
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                            .accessibilityIdentifier(
                                "zahlungsquelle.uebergabe.auswahl.\(quelle.metadaten.id.uuidString)"
                            )
                        }
                    } footer: {
                        Text("zahlungsquelle.uebergabe.auswahl.hinweis")
                    }
                } else if let einzige = verbleibende.first {
                    Section {
                        LabeledContent("zahlungsquelle.uebergabe.nachfolge", value: einzige.name)
                    } footer: {
                        Text("zahlungsquelle.uebergabe.uebernahme.hinweis")
                    }
                } else {
                    Section {
                        Text("zahlungsquelle.uebergabe.keine.hinweis")
                    }
                }
            }
            .navigationTitle("zahlungsquelle.uebergabe.titel")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("allgemein.abbrechen") { onAbbrechen() }
                        .accessibilityIdentifier("zahlungsquelle.uebergabe.abbrechen.schaltflaeche")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("stammdaten.archivieren") {
                        onBestaetigen(verbleibende.count >= 2 ? auswahl : verbleibende.first?.metadaten.id)
                    }
                    .disabled(!kannBestaetigen)
                    .accessibilityIdentifier("zahlungsquelle.uebergabe.bestaetigen.schaltflaeche")
                }
            }
        }
        .accessibilityIdentifier("zahlungsquelle.uebergabe")
    }
}
