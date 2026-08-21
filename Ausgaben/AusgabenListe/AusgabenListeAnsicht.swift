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
    /// Serialisiert `laden()` gegen sich selbst (P8-Akzeptanzmatrix Abschnitt 3.4 Punkt 3, schließt
    /// den vormals als Opus-Review-Befund R-2 dokumentierten Befund): `laden()` kann sowohl aus dem
    /// `.task` beim Erscheinen als auch aus `.onReceive(wiederholungsErzeugungAbgeschlossen)` eng
    /// benachbart ausgelöst werden – ohne dieses Muster könnte ein älterer, noch laufender Durchlauf
    /// die bereits sichtbaren, aktuelleren Werte eines neueren Durchlaufs wieder überschreiben.
    /// Eigener, unabhängig getesteter Typ statt eines rohen Zählers – siehe `LadekoordinatorTests`
    /// (`AusgabenTests`).
    @State private var ladekoordinator = Ladekoordinator()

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
            // erzeugte Ausgabe unsichtbar, bis die Liste aus einem anderen Grund neu lädt. Dieses
            // Signal kann zeitlich eng neben dem `.task` oben eintreffen; `laden()`s Ladegeneration
            // (P8-Akzeptanzmatrix Abschnitt 3.4 Punkt 3, schließt den vormaligen Opus-Review-Befund
            // R-2) stellt sicher, dass dabei stets der zuletzt gestartete Durchlauf gewinnt.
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
                bearbeitenFormular(fuer: auswahl)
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

    /// Ausgelagert aus `.sheet(item:)`, damit der Typprüfer die Fallunterscheidung
    /// `speicherUeberschreibung` unabhängig vom übrigen, deutlich umfangreicheren `body` behandelt.
    private func bearbeitenFormular(fuer auswahl: BearbeitenAuswahl) -> some View {
        var ueberschreibung: ((Ausgabe, Haendler?, Kalendertag) async throws -> Ausgabe)?
        if auswahl.ausgabe.herkunft == .wiederkehrend {
            ueberschreibung = { ausgabe, neuerHaendler, heute in
                try await wiederkehrendeAusnahmeSpeichern(ausgabe, neuerHaendler: neuerHaendler, heute: heute)
            }
        }
        return ErfassungDetailAnsicht(
            modus: .bearbeiten(auswahl.ausgabe),
            repositories: repositories,
            kategorien: aktiveKategorien,
            speicherUeberschreibung: ueberschreibung
        ) { _ in
            rueckgaengig.zeigen { await rueckgaengigMachen(vorherigeVersion: auswahl.ausgabe) }
            await laden()
        }
    }

    private func laden() async {
        let (_, istAktuell) = ladekoordinator.neuerDurchlauf()
        do {
            async let geladeneAusgaben = repositories.ausgaben.suchen(AusgabenFilter(), sortierung: .datumAbsteigend)
            async let geladeneKategorien = repositories.kategorien.alle(einschliesslichArchivierter: true)
            async let geladeneHaendler = repositories.haendler.alle(einschliesslichArchivierter: true)

            let ausgabenErgebnis = try await geladeneAusgaben
            let kategorienErgebnis = try await geladeneKategorien
            let haendlerListe = try await geladeneHaendler

            // Ein währenddessen gestarteter, neuerer Durchlauf hat bereits gewonnen (oder wird es
            // gleich tun) – dieser hier verwirft sein eigenes, jetzt veraltetes Ergebnis, statt die
            // bereits aktuelleren `@State`-Werte zu überschreiben.
            guard istAktuell() else { return }

            ausgaben = ausgabenErgebnis
            alleKategorien = kategorienErgebnis
            kategorienNachID = Dictionary(
                alleKategorien.map { ($0.metadaten.id, $0) },
                uniquingKeysWith: { erste, _ in erste }
            )
            haendlerNachID = Dictionary(
                haendlerListe.map { ($0.metadaten.id, $0) },
                uniquingKeysWith: { erster, _ in erster }
            )
        } catch {
            guard istAktuell() else { return }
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

    /// Ersetzt für eine wiederkehrend erzeugte Ausgabe den regulären Speicherpfad von
    /// `ErfassungDetailAnsicht` (F-14, P8-Akzeptanzmatrix Entscheidung 5, Invariante 4): markiert das
    /// zugehörige Vorkommnis atomar als dauerhafte Ausnahme, statt die Ausgabe wie eine manuell
    /// erfasste zu aktualisieren. Ein währenddessen frei eingetippter, neuer Händler wird – anders als
    /// bei `AusgabeErfassung.speichern(...)` – nicht atomar mit angelegt:
    /// `WiederholungsAusnahmeBearbeitung.bearbeiten(...)` kennt keinen `neuerHaendler`-Parameter. Der
    /// Händler wird deshalb zuerst separat gespeichert; schlägt die anschließende Ausnahme-Markierung
    /// fehl, bleibt ein bereits gültiger, nur ungenutzter Händler zurück – kein beschädigter Zustand,
    /// anders als ein Verweis auf einen nie persistierten Händler.
    private func wiederkehrendeAusnahmeSpeichern(
        _ ausgabe: Ausgabe, neuerHaendler: Haendler?, heute: Kalendertag
    ) async throws -> Ausgabe {
        if let neuerHaendler {
            _ = try await repositories.haendler.speichern(neuerHaendler, heute: heute)
        }
        guard
            let vorkommnis = try await repositories.wiederholungsVorkommnisse.vorkommnis(
                ausgabeID: ausgabe.metadaten.id)
        else {
            throw WiederkehrendeAusnahmeFehler.vorkommnisNichtGefunden
        }
        let (aktualisierteAusgabe, _) = try await repositories.wiederholungsAusnahmeBearbeitung.bearbeiten(
            ausgabe: ausgabe, vorkommnisID: vorkommnis.metadaten.id, heute: heute
        )
        return aktualisierteAusgabe
    }
}

enum WiederkehrendeAusnahmeFehler: Error, Equatable {
    case vorkommnisNichtGefunden
}

extension WiederkehrendeAusnahmeFehler: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .vorkommnisNichtGefunden:
            return "Für diese Ausgabe wurde kein zugehöriges Vorkommnis der Regel gefunden."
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
