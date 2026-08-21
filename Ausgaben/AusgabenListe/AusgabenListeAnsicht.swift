import AusgabenDomain
import SwiftUI

/// Chronologische Liste aktiver Ausgaben mit Bearbeiten-Einstieg (F-09).
///
/// Bewusst **ohne** Filter, Suche oder Volltextsuche (F-20): Die durchsuchbare Ausgabenliste mit
/// strukturierten Filtern ist laut Roadmap Aufgabe von P9 („Übersicht, Suche und Auswertungen“), das
/// denselben Filterkontext auch für Kennzahlen und Diagramme braucht (K11/UC-09). Dieses Paket liefert
/// nur, was P5 laut `projektstruktur.md` („Ausgaben“) tatsächlich verantwortet: eine einfache,
/// nach Datum absteigend sortierte Übersicht, aus der sich jede Ausgabe direkt öffnen und bearbeiten
/// lässt.
struct AusgabenListeAnsicht: View {
    @Environment(\.appRepositories) private var repositories

    var body: some View {
        if let repositories {
            AusgabenListeInhaltAnsicht(repositories: repositories)
        } else {
            ContentUnavailableView {
                Label("navigation.tab.ausgaben", systemImage: "list.bullet.rectangle")
            } description: {
                Text("ausgabenliste.nicht_verfuegbar")
            }
            .accessibilityIdentifier("ausgabenliste.nicht_verfuegbar")
        }
    }
}

#Preview {
    AusgabenListeAnsicht()
}

private struct AusgabenListeInhaltAnsicht: View {
    let repositories: AppRepositories
    private let uhr: any Uhr = SystemUhr()

    @State private var ausgaben: [Ausgabe] = []
    /// Einschließlich archivierter Kategorien/Zahlungsquellen – eine bereits archivierte Kategorie
    /// muss in der Liste weiterhin mit Namen und Symbol angezeigt werden können (Historie bleibt
    /// laut Kapitel 5 auswertbar).
    @State private var alleKategorien: [Kategorie] = []
    @State private var kategorienNachID: [UUID: Kategorie] = [:]
    @State private var haendlerNachID: [UUID: Haendler] = [:]
    /// Trägt die zu bearbeitende Ausgabe als `Identifiable`-Auswahl statt eines separaten
    /// Sichtbarkeits-Flags: `.sheet(item:)` bindet Anzeige und Inhalt an denselben Wert, sodass
    /// `ErfassungDetailAnsicht` nie mit einer noch nicht gesetzten Ausgabe aufgebaut werden kann – ein
    /// getrenntes `Bool` plus `Ausgabe?` (`.sheet(isPresented:)`) hat genau das in der Praxis nicht
    /// zuverlässig garantiert: Der Bearbeiten-Dialog blieb dabei vereinzelt leer, weil SwiftUI den
    /// Inhalt auswertete, bevor die zugehörige Ausgabe im selben Zustands-Update sichtbar war.
    private struct BearbeitenAuswahl: Identifiable {
        let id: UUID
        let ausgabe: Ausgabe
    }

    @State private var bearbeitenAuswahl: BearbeitenAuswahl?
    @State private var fehlermeldung: String?
    @State private var rueckgaengig = RueckgaengigZustand()

    /// Für die Kategorie-Auswahl im Bearbeiten-Formular – nur aktive Kategorien, analog zur
    /// Neuanlage in `ErfassungAnsicht`. Eine bereits archivierte, aktuell zugeordnete Kategorie zeigt
    /// `ErfassungDetailAnsicht` trotzdem an (siehe dort, `zusaetzlicheKategorie`).
    private var aktiveKategorien: [Kategorie] {
        alleKategorien.filter { !$0.archiviert }
    }

    var body: some View {
        NavigationStack {
            Group {
                if ausgaben.isEmpty {
                    ContentUnavailableView {
                        Label("navigation.tab.ausgaben", systemImage: "list.bullet.rectangle")
                    } description: {
                        Text("ausgabenliste.leer")
                    }
                    .accessibilityIdentifier("ausgabenliste.leer")
                } else {
                    List(ausgaben, id: \.metadaten.id) { ausgabe in
                        Button {
                            bearbeitenAuswahl = BearbeitenAuswahl(id: ausgabe.metadaten.id, ausgabe: ausgabe)
                        } label: {
                            AusgabenZeile(
                                ausgabe: ausgabe,
                                kategorie: kategorienNachID[ausgabe.kategorieID],
                                haendler: ausgabe.haendlerID.flatMap { haendlerNachID[$0] }
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("ausgabenliste.zeile")
                    }
                    .accessibilityIdentifier("ausgabenliste.liste")
                }
            }
            .navigationTitle("navigation.tab.ausgaben")
            .task { await laden() }
            // P7, gezielte Nachbesserung zu Opus-Review-Befund B-4: `beiStart()`/`beiVordergrund()`/
            // `beiDatumswechsel()` laufen entkoppelt im Hintergrund (Matrix §3.3 verbietet einen
            // blockierenden App-Start) – ohne diesen schmalen Aktualisierungspfad bliebe eine dabei
            // erzeugte Ausgabe unsichtbar, bis die Liste aus einem anderen Grund neu lädt.
            //
            // Bekannte, nicht blockierende Einschränkung (Opus-Review-Befund R-2, Runde 3, siehe
            // P7-Akzeptanzmatrix §8): `laden()` hält keinen Task-Handle und keine Ladegeneration –
            // trifft dieses Signal zeitlich eng neben dem `.task` oben ein, können sich zwei
            // Durchläufe verschränken (im ungünstigsten Fall gewinnt der ältere zuletzt und verdrängt
            // die gerade sichtbar gewordene neue Ausgabe wieder). Kein Datenverlust im Speicher,
            // selbstheilend beim nächsten Laden. Folgearbeit für P8: gehaltener, bei Neustart
            // abgebrochener Lade-Task oder eine hochzählende Ladegeneration.
            .onReceive(NotificationCenter.default.publisher(for: .wiederholungsErzeugungAbgeschlossen)) { _ in
                Task { await laden() }
            }
            .overlay(alignment: .bottom) {
                if rueckgaengig.sichtbar {
                    RueckgaengigBanner(text: "erfassung.gespeichert") { rueckgaengig.ausloesen() }
                        .padding(.bottom, 8)
                }
            }
            .animation(.default, value: rueckgaengig.sichtbar)
            .sheet(item: $bearbeitenAuswahl) { auswahl in
                ErfassungDetailAnsicht(
                    modus: .bearbeiten(auswahl.ausgabe),
                    repositories: repositories,
                    kategorien: aktiveKategorien
                ) { _ in
                    rueckgaengig.zeigen { await rueckgaengigMachen(vorherigeVersion: auswahl.ausgabe) }
                    await laden()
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

    private func laden() async {
        do {
            async let geladeneAusgaben = repositories.ausgaben.suchen(AusgabenFilter(), sortierung: .datumAbsteigend)
            async let geladeneKategorien = repositories.kategorien.alle(einschliesslichArchivierter: true)
            async let geladeneHaendler = repositories.haendler.alle(einschliesslichArchivierter: true)

            ausgaben = try await geladeneAusgaben
            alleKategorien = try await geladeneKategorien
            let haendlerListe = try await geladeneHaendler

            kategorienNachID = Dictionary(
                alleKategorien.map { ($0.metadaten.id, $0) },
                uniquingKeysWith: { erste, _ in erste }
            )
            haendlerNachID = Dictionary(
                haendlerListe.map { ($0.metadaten.id, $0) },
                uniquingKeysWith: { erster, _ in erster }
            )
        } catch {
            fehlermeldung = error.localizedDescription
        }
    }

    /// Rückgängig einer soeben gespeicherten Bearbeitung: speichert die vor dem Öffnen des Formulars
    /// unveränderte Fassung erneut – das erzeugt eine neue Änderungskennung mit inhaltlich exakt den
    /// alten Werten (ADR-009 §4.3), ohne dass die Repository-Schicht eine eigene „Bearbeitung
    /// rückgängig machen“-Operation kennen müsste.
    private func rueckgaengigMachen(vorherigeVersion ausgabe: Ausgabe) async {
        do {
            let heute = uhr.heute()
            _ = try await repositories.ausgaben.speichern(ausgabe, heute: heute)
            await laden()
        } catch {
            fehlermeldung = error.localizedDescription
        }
    }
}

/// Eine Zeile der Ausgabenliste: Kategorie-Symbol/-Farbe, Kategorie-/Händlername, Betrag und Datum.
private struct AusgabenZeile: View {
    let ausgabe: Ausgabe
    let kategorie: Kategorie?
    let haendler: Haendler?

    var body: some View {
        HStack {
            Image(systemName: kategorie?.symbol ?? "circle")
                .foregroundStyle(StammdatenAuswahl.farbe(fuerHex: kategorie?.farbe) ?? Color.accentColor)
                .frame(width: 24)
            VStack(alignment: .leading) {
                Text(kategorie?.name ?? "")
                if let haendler {
                    Text(haendler.anzeigename)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            VStack(alignment: .trailing) {
                Text(ausgabe.betrag.formatiert())
                Text(ausgabe.datum.formatiertFuerAnzeige())
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .foregroundStyle(.primary)
    }
}
