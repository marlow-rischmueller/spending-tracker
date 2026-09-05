import AusgabenDomain
import SwiftUI

/// Kompakte Monatsübersicht (F-17): Gesamtausgaben, Anzahl, Kategorie-Verteilung, jüngste Ausgaben und
/// Vergleich zur K11-Vorperiode – immer für den aktuellen Kalendermonat, ohne eigenen Zeitraum-Picker
/// (P9-Akzeptanzmatrix Entscheidung 4: F-17 verlangt keinen, Kapitel 4 verlangt „kompakt“). Haupt-,
/// Vorperioden- und Top-N-Fetch leiten ihren `AusgabenFilter` aus demselben
/// `AuswertungsFilterkontext`-Wert ab (Entscheidung 3) – wie `AusgabenListeAnsicht` (F-20).
struct UebersichtAnsicht: View {
    @Environment(\.appRepositories) private var repositories

    var body: some View {
        if let repositories {
            UebersichtInhaltAnsicht(repositories: repositories)
        } else {
            ContentUnavailableView {
                Label("navigation.tab.uebersicht", systemImage: "house")
            } description: {
                Text("uebersicht.nicht_verfuegbar")
            }
            .accessibilityIdentifier("uebersicht.nicht_verfuegbar")
        }
    }
}

#Preview {
    UebersichtAnsicht()
}

private struct UebersichtInhaltAnsicht: View {
    let repositories: AppRepositories
    private let uhr: any Uhr = SystemUhr()

    /// Fest auf den aktuellen Monat, kein Nutzer-Picker (Entscheidung 4) – dennoch derselbe
    /// `AuswertungsFilterkontext`-Typ wie in Ausgabenliste/Auswertungen, damit alle drei
    /// Repository-Aufrufe unten strukturell denselben Filter ableiten (Entscheidung 3, Invariante 1).
    private let filterkontext = AuswertungsFilterkontext(zeitraumArt: .aktuellerMonat)
    private let anzahlJuengsteAusgaben = 5

    @State private var ausgaben: [Ausgabe] = []
    @State private var vorperiodeAusgaben: [Ausgabe] = []
    @State private var juengsteAusgaben: [Ausgabe] = []
    @State private var kategorienNachID: [UUID: Kategorie] = [:]
    /// Seit P9.1 Schritt 10 (S-8, E-14): primärer Anzeigename der „Jüngste Ausgaben“-Zeile, bewusst
    /// inklusive archivierter Händler geladen, damit historische Ausgaben weiter mit Namen auflösbar
    /// bleiben – derselbe Grund wie bei `AuswertungenLadezustand`.
    @State private var haendlerNachID: [UUID: Haendler] = [:]
    @State private var fehlermeldung: String?
    /// Serialisiert `laden()` gegen sich selbst – identisches Muster wie `AusgabenListeAnsicht`
    /// (P8-Akzeptanzmatrix Abschnitt 3.4 Punkt 3): `.task` beim Erscheinen/Tab-Wechsel und
    /// `.onReceive(wiederholungsErzeugungAbgeschlossen)` können eng benachbart auslösen.
    @State private var ladekoordinator = Ladekoordinator()

    private var gesamtsummeCent: Int64 { Auswertung.gesamtsummeCent(ausgaben) }
    private var vorperiodeSummeCent: Int64 { Auswertung.gesamtsummeCent(vorperiodeAusgaben) }
    private var kategorieVerteilung: [Auswertung.KategorieAnteil] { Auswertung.verteilungNachKategorie(ausgaben) }
    private var vergleich: Vergleichswert {
        Vergleichswert.berechnen(aktuellCent: gesamtsummeCent, vorperiodeCent: vorperiodeSummeCent)
    }

    var body: some View {
        NavigationStack {
            List {
                Section("uebersicht.kennzahlen.titel") {
                    LabeledContent("uebersicht.gesamtausgaben.titel") {
                        Text(Geldbetrag.formatiert(cent: gesamtsummeCent))
                    }
                    .accessibilityIdentifier("uebersicht.gesamtausgaben")

                    LabeledContent("uebersicht.anzahl.titel") {
                        Text(String(Auswertung.anzahl(ausgaben)))
                    }
                    .accessibilityIdentifier("uebersicht.anzahl")

                    LabeledContent("uebersicht.vergleich.titel") {
                        Text(vergleich.formatiertFuerAnzeige)
                    }
                    .accessibilityIdentifier("uebersicht.vergleich")
                }

                Section("uebersicht.kategorien.titel") {
                    if kategorieVerteilung.isEmpty {
                        Text("uebersicht.kategorien.leer")
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("uebersicht.kategorien.leer")
                    } else {
                        ForEach(kategorieVerteilung, id: \.kategorieID) { anteil in
                            KategorieAnteilZeile(
                                kategorie: kategorienNachID[anteil.kategorieID], summeCent: anteil.summeCent
                            )
                            .accessibilityIdentifier("uebersicht.kategorien.zeile")
                        }
                    }
                }

                Section("uebersicht.juengste.titel") {
                    if juengsteAusgaben.isEmpty {
                        Text("uebersicht.juengste.leer")
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("uebersicht.juengste.leer")
                    } else {
                        ForEach(juengsteAusgaben, id: \.metadaten.id) { ausgabe in
                            JuengsteAusgabeZeile(
                                ausgabe: ausgabe,
                                haendler: ausgabe.haendlerID.flatMap { haendlerNachID[$0] },
                                kategorie: kategorienNachID[ausgabe.kategorieID],
                                logoSpeicher: repositories.haendlerLogos
                            )
                            .accessibilityIdentifier("uebersicht.juengste.zeile")
                        }
                    }
                }
            }
            .accessibilityIdentifier("uebersicht.ansicht")
            .navigationTitle("navigation.tab.uebersicht")
            .task { await laden() }
            .onReceive(NotificationCenter.default.publisher(for: .wiederholungsErzeugungAbgeschlossen)) { _ in
                Task { await laden() }
            }
            .alert(
                "fehler.laden.titel",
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
        let (_, istAktuell) = ladekoordinator.neuerDurchlauf()
        let heute = uhr.heute()

        // `.aktuellerMonat` löst nie einen `AuswertungszeitraumFehler` aus (anders als ein
        // benutzerdefinierter Zeitraum in der Ausgabenliste) – dennoch zur Verteidigung in der Tiefe
        // behandelt statt erzwungen, analog `AusgabenListeAnsicht.laden()`. Vorherige Werte bleiben
        // bei einem Fehler sichtbar (Fehlerfall-Vorgabe), statt durch einen leeren Zustand ersetzt zu
        // werden.
        let aktuellerFilter: AusgabenFilter
        let vorperiodeFilter: AusgabenFilter
        do {
            aktuellerFilter = try filterkontext.aktuellerFilter(heute: heute)
            vorperiodeFilter = try filterkontext.vorperiodeFilter(heute: heute)
        } catch {
            guard istAktuell() else { return }
            fehlermeldung = error.localizedDescription
            return
        }

        do {
            async let hauptErgebnis = repositories.ausgaben.suchen(aktuellerFilter, sortierung: .datumAbsteigend)
            async let vorperiodeErgebnis = repositories.ausgaben.suchen(vorperiodeFilter, sortierung: .datumAbsteigend)
            async let juengsteErgebnis = repositories.ausgaben.suchen(
                aktuellerFilter, sortierung: .datumAbsteigend, limit: anzahlJuengsteAusgaben)
            async let kategorienErgebnis = repositories.kategorien.alle(einschliesslichArchivierter: true)
            async let haendlerErgebnis = repositories.haendler.alle(einschliesslichArchivierter: true)

            let hauptListe = try await hauptErgebnis
            let vorperiodeListe = try await vorperiodeErgebnis
            let juengsteListe = try await juengsteErgebnis
            let kategorienListe = try await kategorienErgebnis
            let haendlerListe = try await haendlerErgebnis

            // Ein währenddessen gestarteter, neuerer Durchlauf hat bereits gewonnen – dieser hier
            // verwirft sein eigenes, jetzt veraltetes Ergebnis.
            guard istAktuell() else { return }

            ausgaben = hauptListe
            vorperiodeAusgaben = vorperiodeListe
            juengsteAusgaben = juengsteListe
            kategorienNachID = Dictionary(
                kategorienListe.map { ($0.metadaten.id, $0) },
                uniquingKeysWith: { erste, _ in erste }
            )
            haendlerNachID = Dictionary(
                haendlerListe.map { ($0.metadaten.id, $0) },
                uniquingKeysWith: { erste, _ in erste }
            )
        } catch {
            guard istAktuell() else { return }
            fehlermeldung = error.localizedDescription
        }
    }
}

/// Eine Zeile der Kategorie-Verteilung: Symbol/Farbe und Name der Kategorie, Summe rechtsbündig.
/// `kategorie == nil` (Stammdaten noch nicht geladen oder inzwischen gelöscht) zeigt einen leeren
/// Namen statt abzustürzen – Farbe/Symbol sind laut Produktspezifikation nie alleiniger
/// Bedeutungsträger.
private struct KategorieAnteilZeile: View {
    let kategorie: Kategorie?
    let summeCent: Int64

    var body: some View {
        LabeledContent {
            Text(Geldbetrag.formatiert(cent: summeCent))
        } label: {
            Label {
                Text(kategorie?.name ?? "")
            } icon: {
                Image(systemName: kategorie?.symbol ?? "circle")
                    .foregroundStyle(StammdatenAuswahl.farbe(fuerHex: kategorie?.farbe) ?? Color.accentColor)
            }
        }
    }
}

/// Eine Zeile „Jüngste Ausgaben“ (S-8, E-14, seit P9.1 Schritt 10): Händlername primär, Kategorie
/// sekundär, sofern der Händler auflösbar ist; sonst Kategorie als primärer Fallback, ohne Unterzeile
/// (keine Dopplung). Führendes Symbol über `HaendlerDarstellung` (E-7-Fallbackkette, unverändert
/// wiederverwendet – keine eigene Logo-Fallbacklogik), sonst das Kategoriesymbol wie bisher.
private struct JuengsteAusgabeZeile: View {
    let ausgabe: Ausgabe
    let haendler: Haendler?
    let kategorie: Kategorie?
    let logoSpeicher: any HaendlerLogoSpeicher

    private var titel: String {
        haendler?.anzeigename ?? kategorie?.name ?? ""
    }

    /// Kategorie erscheint nur als Unterzeile, wenn der Titel bereits der Händlername ist – ist der
    /// Titel selbst schon die Kategorie (kein auflösbarer Händler), gäbe es sonst denselben Text
    /// zweimal.
    private var zeigtKategorieAlsUntertitel: Bool {
        haendler != nil
    }

    var body: some View {
        LabeledContent {
            Text(ausgabe.betrag.formatiert())
        } label: {
            HStack {
                if let haendler {
                    HaendlerDarstellung(haendler: haendler, logoSpeicher: logoSpeicher)
                } else {
                    Image(systemName: kategorie?.symbol ?? "circle")
                        .foregroundStyle(StammdatenAuswahl.farbe(fuerHex: kategorie?.farbe) ?? Color.accentColor)
                        .frame(width: 24, height: 24)
                }
                VStack(alignment: .leading) {
                    Text(titel)
                    if zeigtKategorieAlsUntertitel {
                        Text(kategorie?.name ?? "")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
}
