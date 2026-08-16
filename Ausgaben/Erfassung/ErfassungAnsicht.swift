import AusgabenDomain
import SwiftUI

/// Zwei-Schritt-Erfassung einer einmaligen Ausgabe (F-02, F-04): Betrag eingeben, Schnellkategorie
/// antippen speichert sofort mit heutigem Datum. „Weitere Details“ öffnet das vollständige Formular
/// für seltene Kategorien sowie Datum, Unterkategorie, Händler, Zahlungsquelle und Notiz.
struct ErfassungAnsicht: View {
    @Environment(\.appRepositories) private var repositories

    var body: some View {
        if let repositories {
            ErfassungInhaltAnsicht(repositories: repositories)
        } else {
            ContentUnavailableView {
                Label("navigation.tab.erfassung", systemImage: "plus.circle")
            } description: {
                Text("erfassung.nicht_verfuegbar")
            }
            .accessibilityIdentifier("erfassung.nicht_verfuegbar")
        }
    }
}

#Preview {
    ErfassungAnsicht()
}

/// Eigene Ansicht statt eines optionalen `repositories` in `ErfassungAnsicht` selbst – analog zu
/// `VerwaltungAnsicht`/`VerwaltungInhaltAnsicht` (P4).
private struct ErfassungInhaltAnsicht: View {
    let repositories: AppRepositories
    private let uhr: any Uhr = SystemUhr()

    @State private var betragEingabe = ""
    @State private var kategorien: [Kategorie] = []
    @State private var schnellkategorien: [Kategorie] = []
    @State private var zeigtDetails = false
    @State private var fehlermeldung: String?
    @State private var rueckgaengig = RueckgaengigZustand()
    /// Sperrt die Schnellkategorien während ein Speichervorgang läuft (Opus-Review-Befund B-3): Ohne
    /// diese Sperre könnte ein zweiter Tipp auf eine Schnellkategorie, bevor der erste `await
    /// speichern(...)` zurückkehrt, eine zweite, identische Ausgabe anlegen – Rückgängig kann laut
    /// Spezifikation nur „genau eine Aktion" rückgängig machen, die zweite Ausgabe bliebe dauerhaft
    /// im Bestand. Dasselbe Muster wie `ErfassungDetailAnsicht.wirdGespeichert`.
    @State private var wirdGespeichert = false
    @FocusState private var betragFokussiert: Bool

    /// Verzögert angezeigter Betragsfehler (F-03) – `nil` bei leerem Feld, gültigem Betrag oder solange
    /// eine gerade erst erkannte ungültige Eingabe noch nicht lange genug unverändert stand
    /// (`betragFehlerVerzoegertAnzeigen(...)`, Opus-Review-Befund B-19: verhindert ein Aufblitzen der
    /// Meldung bei flüchtig ungültigen Zwischenzuständen während des Tippens, z. B. "12," vor "12,50").
    @State private var betragFehler: GeldbetragFehler?
    @State private var betragFehlerAufgabe: Task<Void, Never>?

    private var betragIstGueltig: Bool {
        (try? Geldbetrag.auswerten(betragEingabe)) != nil
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                betragsFeld
                if let betragFehler {
                    Text(betragFehlermeldungsText(betragFehler))
                        .font(.caption)
                        .foregroundStyle(.red)
                        .multilineTextAlignment(.center)
                        .accessibilityIdentifier("erfassung.betrag.fehlermeldung")
                }
                schnellkategorienRaster
                Button("erfassung.weitere_details") {
                    betragFokussiert = false
                    zeigtDetails = true
                }
                .disabled(!betragIstGueltig || wirdGespeichert)
                .accessibilityIdentifier("erfassung.weitere_details")
                Spacer()
            }
            .padding()
            .navigationTitle("navigation.tab.erfassung")
            .task { await schnellkategorienNeuBerechnen() }
            .onChange(of: betragEingabe) { _, neuerText in
                betragFehlerVerzoegertAnzeigen(fuer: neuerText, bisherigeAufgabe: &betragFehlerAufgabe) {
                    betragFehler = $0
                }
            }
            .overlay(alignment: .bottom) {
                if rueckgaengig.sichtbar {
                    RueckgaengigBanner(text: "erfassung.gespeichert") { rueckgaengig.ausloesen() }
                        .padding(.bottom, 8)
                }
            }
            .animation(.default, value: rueckgaengig.sichtbar)
            .sheet(isPresented: $zeigtDetails) {
                ErfassungDetailAnsicht(
                    modus: .neu(betragVorbelegt: betragEingabe),
                    repositories: repositories,
                    kategorien: kategorien
                ) { gespeicherteAusgabe in
                    betragEingabe = ""
                    rueckgaengig.zeigen { await rueckgaengigMachen(gespeicherteAusgabe) }
                    await schnellkategorienNeuBerechnen()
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

    private var betragsFeld: some View {
        TextField("erfassung.betrag.platzhalter", text: $betragEingabe)
            .keyboardType(.decimalPad)
            .font(.system(size: 48, weight: .semibold))
            .multilineTextAlignment(.center)
            .focused($betragFokussiert)
            .accessibilityIdentifier("erfassung.betrag")
    }

    private var schnellkategorienRaster: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 90))], spacing: 12) {
            ForEach(schnellkategorien, id: \.metadaten.id) { kategorie in
                Button {
                    schnellkategorieAntippen(kategorie)
                } label: {
                    VStack {
                        Image(systemName: kategorie.symbol ?? "circle")
                            .font(.title2)
                        Text(kategorie.name)
                            .font(.caption)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                }
                .buttonStyle(.bordered)
                .disabled(!betragIstGueltig || wirdGespeichert)
                .accessibilityIdentifier("erfassung.schnellkategorie.\(kategorie.metadaten.id.uuidString)")
            }
        }
    }

    /// Lädt aktive Kategorien und die Nutzungshäufigkeit aktiver Ausgaben neu und berechnet daraus die
    /// Schnellkategorien (F-04, `Schnellkategorien.auswahl(...)`). Nach jeder Erfassung/Rückgängig
    /// erneut aufgerufen, damit sich häufig genutzte Kategorien unmittelbar in der Reihenfolge
    /// niederschlagen.
    private func schnellkategorienNeuBerechnen() async {
        do {
            kategorien = try await repositories.kategorien.alle(einschliesslichArchivierter: false)
            let aktiveAusgaben = try await repositories.ausgaben.suchen(AusgabenFilter())
            let nutzung = AusgabenNutzungszaehler.zaehleKategorieNutzung(aktiveAusgaben)
            schnellkategorien = Schnellkategorien.auswahl(kategorien: kategorien, nutzungAnzahl: nutzung)
        } catch {
            fehlermeldung = error.localizedDescription
        }
    }

    private func schnellkategorieAntippen(_ kategorie: Kategorie) {
        wirdGespeichert = true
        Task {
            do {
                let betrag = try Geldbetrag.auswerten(betragEingabe)
                let heute = uhr.heute()
                let ausgabe = try Ausgabe(
                    metadaten: .neuAngelegt(heute: heute),
                    betrag: betrag,
                    datum: heute,
                    heute: heute,
                    kategorieID: kategorie.metadaten.id
                )
                let gespeichert = try await repositories.ausgaben.speichern(ausgabe, heute: heute)
                betragEingabe = ""
                betragFokussiert = false
                wirdGespeichert = false
                rueckgaengig.zeigen { await rueckgaengigMachen(gespeichert) }
                await schnellkategorienNeuBerechnen()
            } catch {
                wirdGespeichert = false
                fehlermeldung = error.localizedDescription
            }
        }
    }

    /// Rückgängig einer soeben gespeicherten Ausgabe: verschiebt sie in den Papierkorb (F-10) statt sie
    /// endgültig zu löschen – `AusgabeRepository` bietet dafür bewusst keine eigene Löschmethode
    /// (`geloescht(am:)` ist eine reguläre inhaltliche Änderung über `speichern(_:heute:)`).
    private func rueckgaengigMachen(_ ausgabe: Ausgabe) async {
        do {
            let heute = uhr.heute()
            _ = try await repositories.ausgaben.speichern(ausgabe.geloescht(am: heute), heute: heute)
            await schnellkategorienNeuBerechnen()
        } catch {
            fehlermeldung = error.localizedDescription
        }
    }
}
