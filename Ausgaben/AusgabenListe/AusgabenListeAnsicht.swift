import AusgabenDomain
import SwiftUI

/// Chronologische, filter- und durchsuchbare Liste aktiver Ausgaben mit Bearbeiten-Einstieg (F-09,
/// F-20). Die Filterleiste (`AusgabenListeFilterleiste`) und der Haupt-Fetch dieser Ansicht leiten
/// ihren `AusgabenFilter` aus demselben `AuswertungsFilterkontext`-Wert ab (P9-Akzeptanzmatrix
/// Entscheidung 3) – Grundlage dafür, dass Übersicht und Auswertungen (ebenfalls P9) denselben
/// Filtermechanismus nutzen können.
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
    @State private var alleHaendler: [Haendler] = []
    @State private var haendlerNachID: [UUID: Haendler] = [:]
    @State private var alleZahlungsquellen: [Zahlungsquelle] = []
    /// Eigener Filterkontext dieser Ansicht (F-20, P9-Akzeptanzmatrix Entscheidung 3): Jeder
    /// Repository-Aufruf dieser Ansicht leitet seinen `AusgabenFilter` aus genau diesem Wert ab.
    /// Expliziter Default `aktuellerMonat` statt eines impliziten/leeren Zeitraums – Übersicht und
    /// Auswertungen teilen dieselbe Erwartung „ohne Auswahl zeigt die Ansicht den aktuellen Monat“.
    @State private var filterkontext = AuswertungsFilterkontext(zeitraumArt: .aktuellerMonat)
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
    /// Präsentationszustand der beiden Zeitraum-Sheets, hier statt in `AusgabenListeFilterleiste`
    /// gehalten und direkt auf dieser `List` präsentiert (Fix eines in Runde 2 gemeldeten Befunds: Die
    /// beiden Sheets präsentierten sich nie, solange Zustand und `.sheet(isPresented:)` auf dem
    /// verschachtelten Kindview-`Group` von `AusgabenListeFilterleiste` lagen – strukturell identisch
    /// zum bereits funktionierenden `AuswertungenAnsicht`, das seine Sheets ebenfalls direkt auf der
    /// `List` präsentiert, nicht auf einem eingebetteten Kindview).
    @State private var zeigeMonatsauswahl = false
    @State private var zeigeBenutzerdefiniertenZeitraum = false
    /// Ob es unabhängig vom aktuellen `filterkontext` überhaupt eine aktive Ausgabe gibt – entscheidet
    /// über den Leerzustandstext (siehe `zeigeGefilterterLeerzustand` unten). Startwert `true`, damit der erste
    /// Bildschirmaufbau vor Abschluss von `laden()` nicht kurz fälschlich „Noch keine Ausgabe erfasst"
    /// zeigt.
    @State private var gibtEsUeberhauptAusgaben = true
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

    /// Unterscheidet den echten Leerzustand „noch keine Ausgabe erfasst“ vom Leerzustand „diese
    /// Filterkombination hat keine Treffer“ (Matrix Abschnitt 6, Fehlerfälle).
    ///
    /// Opus-Review-Befund I-1 (P9): Vor dieser Nachbesserung verglich dieser Wert `filterkontext` gegen
    /// den Standardfilter (`aktuellerMonat`, sonst keine Einschränkung). Seit F-20 der Standardzeitraum
    /// selbst `aktuellerMonat` ist – und damit bereits eine echte Einschränkung –, lieferte das bei
    /// unverändertem Standardfilter immer `false`: Ein Nutzer mit Ausgaben ausschließlich in früheren
    /// Monaten sah „Noch keine Ausgabe erfasst“ (`ausgabenliste.leer`), obwohl Ausgaben existieren, nur
    /// eben außerhalb des aktuellen Monats. Maßgeblich ist deshalb nicht mehr, ob `filterkontext` vom
    /// Standard abweicht, sondern ob überhaupt irgendeine aktive Ausgabe existiert
    /// (`gibtEsUeberhauptAusgaben`, unabhängig vom `filterkontext` in `laden()` ermittelt).
    private var zeigeGefilterterLeerzustand: Bool {
        gibtEsUeberhauptAusgaben
    }

    var body: some View {
        NavigationStack {
            List {
                Section("ausgabenliste.filter.titel") {
                    AusgabenListeFilterleiste(
                        filterkontext: $filterkontext,
                        repositories: repositories,
                        kategorien: alleKategorien,
                        haendler: alleHaendler,
                        zahlungsquellen: alleZahlungsquellen,
                        heute: uhr.heute(),
                        onFehler: { fehlermeldung = $0 },
                        zeigeMonatsauswahl: $zeigeMonatsauswahl,
                        zeigeBenutzerdefiniertenZeitraum: $zeigeBenutzerdefiniertenZeitraum
                    )
                }

                if ausgaben.isEmpty {
                    Section {
                        ContentUnavailableView {
                            Label("navigation.tab.ausgaben", systemImage: "list.bullet.rectangle")
                        } description: {
                            Text(zeigeGefilterterLeerzustand ? "ausgabenliste.leer_gefiltert" : "ausgabenliste.leer")
                        }
                        .accessibilityIdentifier(
                            zeigeGefilterterLeerzustand ? "ausgabenliste.leer_gefiltert" : "ausgabenliste.leer")
                    }
                } else {
                    Section {
                        ForEach(ausgaben, id: \.metadaten.id) { ausgabe in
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
                    }
                }
            }
            .navigationTitle("navigation.tab.ausgaben")
            .task { await laden() }
            .onChange(of: filterkontext) { _, _ in
                Task { await laden() }
            }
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
            .sheet(isPresented: $zeigeMonatsauswahl) {
                GewaehlterMonatAuswahl(heute: uhr.heute(), bestehenderWert: filterkontext.zeitraumArt) {
                    jahr, monat in
                    filterkontext.zeitraumArt = .gewaehlterMonat(jahr: jahr, monat: monat)
                }
            }
            .sheet(isPresented: $zeigeBenutzerdefiniertenZeitraum) {
                BenutzerdefinierterZeitraumAuswahl(heute: uhr.heute(), bestehenderWert: filterkontext.zeitraumArt) {
                    start, ende in
                    filterkontext.zeitraumArt = .benutzerdefiniert(start: start, ende: ende)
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
        let heute = uhr.heute()

        // Der Filter wird vor jedem Ladevorgang neu aus demselben Filterkontext abgeleitet (K11/
        // UC-09, P9-Akzeptanzmatrix Entscheidung 3) – nie unabhängig davon konstruiert. Ein
        // ungültiger benutzerdefinierter Zeitraum löst hier keine Abfrage aus (Invariante 9);
        // erreicht `filterkontext` in der Praxis nicht, weil `AusgabenListeFilterleiste` bereits vor
        // der Übernahme validiert – dennoch zur Verteidigung in der Tiefe behandelt statt erzwungen.
        let filter: AusgabenFilter
        do {
            filter = try filterkontext.aktuellerFilter(heute: heute)
        } catch {
            guard istAktuell() else { return }
            ausgaben = []
            fehlermeldung = error.localizedDescription
            return
        }

        do {
            async let geladeneAusgaben = repositories.ausgaben.suchen(filter, sortierung: .datumAbsteigend)
            async let geladeneKategorien = repositories.kategorien.alle(einschliesslichArchivierter: true)
            async let geladeneHaendler = repositories.haendler.alle(einschliesslichArchivierter: true)
            async let geladeneZahlungsquellen = repositories.zahlungsquellen.alle(einschliesslichArchivierter: true)

            let ausgabenErgebnis = try await geladeneAusgaben
            let kategorienErgebnis = try await geladeneKategorien
            let haendlerListe = try await geladeneHaendler
            let zahlungsquellenListe = try await geladeneZahlungsquellen

            // Für den Leerzustandstext (I-1): völlig unabhängig von `filterkontext`, ob überhaupt eine
            // aktive Ausgabe existiert. Opus-Review-Befund N-1 (P9-Nachbesserung Runde 2): Diese
            // Existenzfrage darf nur gestellt werden, wenn das gefilterte Ergebnis tatsächlich leer
            // ist – bei einem nichtleeren `ausgabenErgebnis` ist bereits bewiesen, dass mindestens
            // eine aktive Ausgabe existiert, eine zusätzliche Abfrage wäre reiner Mehraufwand und war
            // vor dieser Nachbesserung genau die auf jedem Bildschirmaufbau und jedem Tastendruck der
            // Volltextsuche wiederholte Kostenstelle (Volltabellen-Fetch, ~790 ms auf dem
            // 25.000-Ausgaben-Referenzbestand), die K14/Entscheidung 13 eigentlich beseitigen sollte.
            let existiertAktiveAusgabe: Bool
            if ausgabenErgebnis.isEmpty {
                existiertAktiveAusgabe = try await repositories.ausgaben.gibtEsAktiveAusgabe()
            } else {
                existiertAktiveAusgabe = true
            }

            // Ein währenddessen gestarteter, neuerer Durchlauf hat bereits gewonnen (oder wird es
            // gleich tun) – dieser hier verwirft sein eigenes, jetzt veraltetes Ergebnis, statt die
            // bereits aktuelleren `@State`-Werte zu überschreiben. Erfasst auch einen veralteten
            // `gibtEsAktiveAusgabe()`-Aufruf, der wegen des Guards oben zeitlich nach den vier übrigen
            // Ergebnissen liegen kann.
            guard istAktuell() else { return }

            ausgaben = ausgabenErgebnis
            gibtEsUeberhauptAusgaben = existiertAktiveAusgabe
            alleKategorien = kategorienErgebnis
            kategorienNachID = Dictionary(
                alleKategorien.map { ($0.metadaten.id, $0) },
                uniquingKeysWith: { erste, _ in erste }
            )
            alleHaendler = haendlerListe
            haendlerNachID = Dictionary(
                haendlerListe.map { ($0.metadaten.id, $0) },
                uniquingKeysWith: { erster, _ in erster }
            )
            alleZahlungsquellen = zahlungsquellenListe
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
            return String(localized: "regeln.fehler.vorkommnis_nicht_gefunden")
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
