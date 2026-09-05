import AusgabenDomain
import Charts
import SwiftUI

/// Auswertungsbildschirm (F-18, F-19, UC-09): Zeitraumauswahl über alle sieben
/// `Auswertungszeitraumart`-Fälle, Kennzahlen mit K11-Vergleich zur Vorperiode, Kategorie-/
/// Unterkategorie-Aufteilung als Kreisdiagramm mit Drill-down, Monatsverlauf, Tagesansicht innerhalb
/// eines Monats, wiederkehrend gegenüber unregelmäßig sowie größte Einzel-Ausgaben.
///
/// Eigener `@State`-`AuswertungsFilterkontext` (P9-Akzeptanzmatrix Entscheidung 3) – Haupt-,
/// Vorperioden- und Top-N-Fetch leiten ihren `AusgabenFilter` ausschließlich aus diesem Kontextwert
/// ab, wie `UebersichtAnsicht` und `AusgabenListeAnsicht`. Kreisdiagramm-Drill-down und Rücksprung
/// laufen ausschließlich über `AuswertungsFilterkontext.mitKategorie(...)` (Entscheidung 15,
/// Invariante 13) – kein zweiter Filterzustand.
struct AuswertungenAnsicht: View {
    @Environment(\.appRepositories) private var repositories

    var body: some View {
        if let repositories {
            AuswertungenInhaltAnsicht(repositories: repositories)
        } else {
            ContentUnavailableView {
                Label("navigation.tab.auswertungen", systemImage: "chart.pie")
            } description: {
                Text("auswertungen.nicht_verfuegbar")
            }
            .accessibilityIdentifier("auswertungen.nicht_verfuegbar")
        }
    }
}

#Preview {
    AuswertungenAnsicht()
}

private struct AuswertungenInhaltAnsicht: View {
    let repositories: AppRepositories
    private let uhr: any Uhr = SystemUhr()
    private let anzahlGroessteAusgaben = 10

    /// Eigener Filterkontext dieser Ansicht (Entscheidung 3), expliziter Default `aktuellerMonat` wie
    /// Übersicht und Ausgabenliste. `kategorieID`/`unterkategorieID` werden ausschließlich über
    /// Kreisdiagramm-Drill-down gesetzt, nie über einen Picker – Auswertungen filtert bewusst nicht
    /// zusätzlich nach Händler/Zahlungsquelle/Herkunft/Volltext (Nicht-Scope, Kapitel 4: „Zahlungsquelle
    /// filterbar, aber kein eigener Diagramm-Schwerpunkt“ gilt nur für die Ausgabenliste).
    @State private var filterkontext = AuswertungsFilterkontext(zeitraumArt: .aktuellerMonat)

    /// Vollständiger Ladezustand (P9.1 Schritt 10) – siehe `AuswertungenLadezustand` für den Umfang und
    /// die Begründung der Extraktion (T-28, Beobachtbarkeit).
    @State private var ladezustand = AuswertungenLadezustand()

    /// Reiner Anzeigezustand der Verteilungsumschaltung (S-9, E-13, I-13): berührt `ladezustand` nie,
    /// ist an kein `.onChange` gebunden und löst deshalb keinen Repository-Aufruf aus (T-28).
    private enum Verteilungsmodus: Hashable {
        case kategorien, haendler
    }
    @State private var anzeigemodus: Verteilungsmodus = .kategorien

    @State private var zeigeMonatsauswahl = false
    @State private var zeigeBenutzerdefiniertenZeitraum = false

    // MARK: - Abgeleitete Kennzahlen (rein aus geladenen Ausgaben, Auswertung.swift)

    private var gesamtsummeCent: Int64 { Auswertung.gesamtsummeCent(ladezustand.ausgaben) }
    private var vorperiodeSummeCent: Int64 { Auswertung.gesamtsummeCent(ladezustand.vorperiodeAusgaben) }
    private var vergleich: Vergleichswert {
        Vergleichswert.berechnen(aktuellCent: gesamtsummeCent, vorperiodeCent: vorperiodeSummeCent)
    }
    private var kategorieVerteilung: [Auswertung.KategorieAnteil] {
        Auswertung.verteilungNachKategorie(ladezustand.ausgaben)
    }
    private var unterkategorieVerteilung: [Auswertung.UnterkategorieAnteil] {
        guard let kategorieID = filterkontext.kategorieID else { return [] }
        return Auswertung.verteilungNachUnterkategorie(ladezustand.ausgaben, hauptkategorieID: kategorieID)
    }
    private static let anzahlHaendlerTopN = 8
    /// Top 8 + „Weitere“ über dieselbe bereits geladene `ladezustand.ausgaben`-Menge wie die
    /// Kategorie-Verteilung – kein zweiter Fetch, keine zweite Filterung (S-9, I-13).
    private var haendlerTopNMitRest: [Auswertung.TopNMitRestPosten<Auswertung.HaendlerAnteil>] {
        Auswertung.topNMitRest(
            Auswertung.verteilungNachHaendler(ladezustand.ausgaben), n: Self.anzahlHaendlerTopN, summeCent: \.summeCent
        )
    }
    private var monatsverlaufDaten: [Auswertung.Monatssumme] {
        guard let zeitraum = ladezustand.geladenerZeitraum else { return [] }
        return Auswertung.monatsverlauf(ausgaben: ladezustand.ausgaben, zeitraum: zeitraum)
    }
    /// Tagesansicht ist laut F-19 „innerhalb eines Monats“ gemeint – bei einem Zeitraum, der nicht
    /// exakt einen Kalendermonat umfasst (Kalenderjahr, YTD, 365 Tage, mehrmonatig benutzerdefiniert),
    /// zeigt die Ansicht stattdessen einen erklärenden Hinweis statt einer irreführenden Tagesreihe
    /// über mehrere Monate hinweg (reversible, kleine UX-Entscheidung, CLAUDE.md §13).
    private var zeitraumIstEinzelnerMonat: Bool {
        guard let zeitraum = ladezustand.geladenerZeitraum else { return false }
        return zeitraum.start.tag == 1 && zeitraum.ende == zeitraum.start.letzterTagDesMonats()
    }
    private var tagesansichtDaten: [Auswertung.Tagessumme] {
        guard zeitraumIstEinzelnerMonat, let zeitraum = ladezustand.geladenerZeitraum else { return [] }
        return Auswertung.tagesansicht(ausgaben: ladezustand.ausgaben, monat: zeitraum)
    }
    private var herkunftAufteilung: Auswertung.HerkunftAufteilung {
        Auswertung.herkunftAufteilung(ladezustand.ausgaben)
    }

    var body: some View {
        NavigationStack {
            List {
                zeitraumAbschnitt
                kennzahlenAbschnitt
                verteilungAbschnitt
                monatsverlaufAbschnitt
                tagesansichtAbschnitt
                herkunftAbschnitt
                groessteAusgabenAbschnitt
            }
            .accessibilityIdentifier("auswertungen.ansicht")
            .navigationTitle("navigation.tab.auswertungen")
            .task { await laden() }
            .onChange(of: filterkontext) { _, _ in
                Task { await laden() }
            }
            .onReceive(NotificationCenter.default.publisher(for: .wiederholungsErzeugungAbgeschlossen)) { _ in
                Task { await laden() }
            }
            .sheet(isPresented: $zeigeMonatsauswahl) {
                AuswertungenGewaehlterMonatAuswahl(heute: uhr.heute(), bestehenderWert: filterkontext.zeitraumArt) {
                    jahr, monat in
                    // Zeitraumwechsel setzt immer auch die Kategorie-Auswahl zurück (Entscheidung 15) –
                    // wie die fünf übrigen Zeitraumarten unten in `zeitraumOptionAuswahl`
                    // (Opus-Review-Befund I-5, P9: vor dieser Nachbesserung fehlte der Reset für genau
                    // diese beiden Sheet-Fälle, weil der eigentliche Zeitraumwechsel erst hier im
                    // `onUebernehmen`-Callback stattfindet, nicht schon im `Picker`-Setter).
                    // `kategorieZuruecksetzen()` statt direktem `mitKategorie(...)` invalidiert dabei
                    // auch einen eventuell noch laufenden Drill-down-Ladevorgang (I-13, Runde 2).
                    kategorieZuruecksetzen()
                    filterkontext.zeitraumArt = .gewaehlterMonat(jahr: jahr, monat: monat)
                }
            }
            .sheet(isPresented: $zeigeBenutzerdefiniertenZeitraum) {
                AuswertungenBenutzerdefinierterZeitraumAuswahl(
                    heute: uhr.heute(), bestehenderWert: filterkontext.zeitraumArt
                ) {
                    start, ende in
                    kategorieZuruecksetzen()
                    filterkontext.zeitraumArt = .benutzerdefiniert(start: start, ende: ende)
                }
            }
            .alert(
                "fehler.laden.titel",
                isPresented: Binding(
                    get: { ladezustand.fehlermeldung != nil },
                    set: { istPraesentiert in
                        if !istPraesentiert { ladezustand.fehlermeldungAusblenden() }
                    }
                )
            ) {
                Button("allgemein.ok", role: .cancel) {}
            } message: {
                Text(ladezustand.fehlermeldung ?? "")
            }
        }
    }

    // MARK: - Abschnitte

    /// Bei `.gewaehlterMonat` und `.benutzerdefiniert` benennt der `Picker`-Wert selbst nur die
    /// Zeitraum**art**, nicht den konkreten Zeitraum – deshalb zeigt nur hier eine zugehörige
    /// Unterzeile den tatsächlich aufgelösten Zeitraum. Bei den fünf übrigen Arten benennt der
    /// Picker-Wert den Zeitraum bereits vollständig (E-15).
    private var zeitraumZeigtUnterzeile: Bool {
        switch filterkontext.zeitraumArt {
        case .gewaehlterMonat, .benutzerdefiniert: return true
        default: return false
        }
    }

    private var zeitraumAbschnitt: some View {
        Section {
            Picker("auswertungen.zeitraum.titel", selection: zeitraumOptionAuswahl) {
                Text("auswertungen.zeitraum.aktuellerMonat").tag(ZeitraumOption.aktuellerMonat)
                Text("auswertungen.zeitraum.kalenderjahr").tag(ZeitraumOption.kalenderjahr)
                Text("auswertungen.zeitraum.letztesKalenderjahr").tag(ZeitraumOption.letztesKalenderjahr)
                Text("auswertungen.zeitraum.yearToDate").tag(ZeitraumOption.yearToDate)
                Text("auswertungen.zeitraum.letzte365Tage").tag(ZeitraumOption.letzte365Tage)
                Text("auswertungen.zeitraum.anderer_monat").tag(ZeitraumOption.gewaehlterMonat)
                Text("auswertungen.zeitraum.benutzerdefiniert_waehlen").tag(ZeitraumOption.benutzerdefiniert)
            }
            .accessibilityIdentifier("auswertungen.zeitraum")

            if zeitraumZeigtUnterzeile {
                Text(zeitraumAnzeigeText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("auswertungen.zeitraum.anzeige")
            }
        }
    }

    private var kennzahlenAbschnitt: some View {
        Section("auswertungen.kennzahlen.titel") {
            LabeledContent("auswertungen.gesamtsumme.titel") {
                Text(Geldbetrag.formatiert(cent: gesamtsummeCent))
            }
            .accessibilityIdentifier("auswertungen.gesamtsumme")

            LabeledContent("auswertungen.anzahl.titel") {
                Text(String(Auswertung.anzahl(ladezustand.ausgaben)))
            }
            .accessibilityIdentifier("auswertungen.anzahl")

            LabeledContent("auswertungen.vergleich.titel") {
                Text(vergleich.formatiertFuerAnzeige)
            }
            .accessibilityIdentifier("auswertungen.vergleich")
        }
    }

    // MARK: - Diagramm-Beschriftungen (D-3)
    //
    // Swift Charts' `.value(_:_:)` besitzt zwar eine `LocalizedStringKey`-Überladung, intern wird das
    // Label aber nicht garantiert über die SwiftUI-Umgebung (Bundle/Locale) aufgelöst, sondern kann in
    // Legenden und der Accessibility-Ausgabe als reiner Schlüsseltext landen. Deshalb wird hier explizit
    // über `String(localized:)` aufgelöst und als fertiger `String` übergeben – einmalig pro Ansicht,
    // nicht bei jedem Chart-Neuaufbau.
    private static let chartBeschriftungSumme = String(localized: "auswertungen.chart.summe")
    private static let chartBeschriftungKategorie = String(localized: "auswertungen.chart.kategorie")
    private static let chartBeschriftungUnterkategorie = String(localized: "auswertungen.chart.unterkategorie")
    private static let chartBeschriftungMonat = String(localized: "auswertungen.chart.monat")
    private static let chartBeschriftungTag = String(localized: "auswertungen.chart.tag")
    private static let chartBeschriftungHaendler = String(localized: "auswertungen.chart.haendler")

    /// Umschaltung „Kategorien | Händler" (S-9, E-13): reiner Anzeigezustand (`anzeigemodus`), beide
    /// Zweige rechnen aus derselben `ladezustand.ausgaben`-Menge (I-13). Der Kategorie-Zweig bleibt
    /// **byteidentisch** zum bisherigen `kategorienAbschnitt` inklusive aller bestehenden
    /// `accessibilityIdentifier` (T-30-Regression); nur der Section-Titel wird generischer.
    private var verteilungAbschnitt: some View {
        Section("auswertungen.verteilung.titel") {
            Picker("auswertungen.verteilung.titel", selection: $anzeigemodus) {
                Text("auswertungen.verteilung.modus.kategorien").tag(Verteilungsmodus.kategorien)
                Text("auswertungen.verteilung.modus.haendler").tag(Verteilungsmodus.haendler)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("auswertungen.verteilung.modus")

            switch anzeigemodus {
            case .kategorien:
                kategorienInhalt
            case .haendler:
                haendlerInhalt
            }
        }
    }

    private var kategorienInhalt: some View {
        Group {
            if let ausgewaehlteKategorieID = filterkontext.kategorieID {
                Button("auswertungen.kategorien.zurueck") {
                    kategorieZuruecksetzen()
                }
                .accessibilityIdentifier("auswertungen.kategorien.zurueck")

                if unterkategorieVerteilung.isEmpty {
                    Text("auswertungen.unterkategorien.leer")
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("auswertungen.unterkategorien.leer")
                } else {
                    Chart(unterkategorieVerteilung, id: \.unterkategorieID) { anteil in
                        SectorMark(
                            angle: .value(Self.chartBeschriftungSumme, Double(anteil.summeCent) / 100),
                            innerRadius: .ratio(0.5),
                            angularInset: 1.5
                        )
                        .foregroundStyle(
                            by: .value(
                                Self.chartBeschriftungUnterkategorie,
                                unterkategorieName(anteil.unterkategorieID, in: ausgewaehlteKategorieID))
                        )
                        .cornerRadius(4)
                    }
                    .frame(height: 200)
                    .accessibilityIdentifier("auswertungen.unterkategorien.diagramm")

                    ForEach(unterkategorieVerteilung, id: \.unterkategorieID) { anteil in
                        LabeledContent {
                            Text(Geldbetrag.formatiert(cent: anteil.summeCent))
                        } label: {
                            Text(unterkategorieName(anteil.unterkategorieID, in: ausgewaehlteKategorieID))
                        }
                        .accessibilityIdentifier("auswertungen.unterkategorien.zeile")
                    }
                }
            } else if kategorieVerteilung.isEmpty {
                Text("auswertungen.kategorien.leer")
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("auswertungen.kategorien.leer")
            } else {
                Chart(kategorieVerteilung, id: \.kategorieID) { anteil in
                    SectorMark(
                        angle: .value(Self.chartBeschriftungSumme, Double(anteil.summeCent) / 100),
                        innerRadius: .ratio(0.5),
                        angularInset: 1.5
                    )
                    .foregroundStyle(
                        by: .value(
                            Self.chartBeschriftungKategorie,
                            ladezustand.kategorienNachID[anteil.kategorieID]?.name ?? "")
                    )
                    .cornerRadius(4)
                }
                .frame(height: 200)
                .accessibilityIdentifier("auswertungen.kategorien.diagramm")

                ForEach(kategorieVerteilung, id: \.kategorieID) { anteil in
                    Button {
                        drillDown(in: anteil.kategorieID)
                    } label: {
                        KategorieAnteilZeile(
                            kategorie: ladezustand.kategorienNachID[anteil.kategorieID], summeCent: anteil.summeCent)
                    }
                    .accessibilityIdentifier("auswertungen.kategorien.zeile")
                }
            }
        }
    }

    /// Name der Unterkategorie oder „Ohne Unterkategorie“-Posten (F-19, Invariante 4). Fällt auf einen
    /// leeren Namen zurück, falls die Unterkategorie inzwischen gelöscht wurde – analog
    /// `KategorieAnteilZeile`, Farbe/Symbol/Name sind laut Produktspezifikation nie alleiniger
    /// Bedeutungsträger.
    private func unterkategorieName(_ unterkategorieID: UUID?, in kategorieID: UUID) -> String {
        guard let unterkategorieID else {
            return String(localized: "auswertungen.unterkategorie.ohne")
        }
        return ladezustand.unterkategorienNachID[unterkategorieID]?.name ?? ""
    }

    // MARK: - Händlerverteilung (S-9, E-13)

    /// Eine Zeile der Top-N-Darstellung: entweder ein echter Händler-Posten oder der zusammengefasste
    /// Rest „Weitere“. Eigener, `Identifiable`er Typ statt eines direkten `ForEach` über
    /// `TopNMitRestPosten`, damit Chart und Liste dieselbe stabile Identität teilen.
    private struct HaendlerTopNZeile: Identifiable {
        let id: String
        let name: String
        let summeCent: Int64
    }

    /// Name eines Händlers für die Verteilungsdarstellung: `nil` → „Ohne Händler“ (E-13), ein
    /// gesetzter, aber nicht auflösbarer Verweis → „Unbekannter Händler“ (defensive Tiefe – strukturell
    /// nur erreichbar bei Dateninkonsistenz, da `HaendlerRepository.loeschen(...)` einen referenzierten
    /// Händler ablehnt), sonst der Anzeigename – auch für archivierte Händler, da `ladezustand` sie
    /// bewusst mitlädt (`einschliesslichArchivierter: true`).
    private func haendlerName(_ haendlerID: UUID?) -> String {
        guard let haendlerID else {
            return String(localized: "auswertungen.haendler.ohne")
        }
        guard let haendler = ladezustand.haendlerNachID[haendlerID] else {
            return String(localized: "auswertungen.haendler.unbekannt")
        }
        return haendler.anzeigename
    }

    private var haendlerTopNZeilen: [HaendlerTopNZeile] {
        haendlerTopNMitRest.map { posten in
            switch posten {
            case .einzelposten(let anteil):
                return HaendlerTopNZeile(
                    id: anteil.haendlerID?.uuidString ?? "ohne", name: haendlerName(anteil.haendlerID),
                    summeCent: anteil.summeCent)
            case .weitere(let summeCent, _):
                return HaendlerTopNZeile(
                    id: "weitere", name: String(localized: "auswertungen.haendler.weitere"), summeCent: summeCent)
            }
        }
    }

    /// Kein Drill-down (E-13: „Kein Händler-Drill-down“) – die Zeilen sind reine `LabeledContent`,
    /// keine `Button`, analog der bestehenden Unterkategorie-Liste. Kein Icon/Logo hier: `ladezustand`
    /// lädt für die Verteilung ausschließlich `HaendlerRepository.alle(...)` (keine Logo-Bytes), ein
    /// zusätzlicher Dateizugriff je Zeile wäre hier unnötig und von E-13 nicht gefordert.
    private var haendlerInhalt: some View {
        Group {
            if haendlerTopNZeilen.isEmpty {
                Text("auswertungen.haendler.leer")
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("auswertungen.haendler.leer")
            } else {
                Chart(haendlerTopNZeilen) { zeile in
                    SectorMark(
                        angle: .value(Self.chartBeschriftungSumme, Double(zeile.summeCent) / 100),
                        innerRadius: .ratio(0.5),
                        angularInset: 1.5
                    )
                    .foregroundStyle(by: .value(Self.chartBeschriftungHaendler, zeile.name))
                    .cornerRadius(4)
                }
                .frame(height: 200)
                .accessibilityIdentifier("auswertungen.haendler.diagramm")

                ForEach(haendlerTopNZeilen) { zeile in
                    LabeledContent {
                        Text(Geldbetrag.formatiert(cent: zeile.summeCent))
                    } label: {
                        Text(zeile.name)
                    }
                    .accessibilityIdentifier("auswertungen.haendler.zeile")
                }
            }
        }
    }

    private var monatsverlaufAbschnitt: some View {
        Section("auswertungen.monatsverlauf.titel") {
            Chart(monatsverlaufDaten, id: \.self) { eintrag in
                BarMark(
                    x: .value(
                        Self.chartBeschriftungMonat, Self.monatKurzText(jahr: eintrag.jahr, monat: eintrag.monat)),
                    y: .value(Self.chartBeschriftungSumme, Double(eintrag.summeCent) / 100)
                )
            }
            .frame(height: 180)
            .accessibilityIdentifier("auswertungen.monatsverlauf.diagramm")
        }
    }

    private var tagesansichtAbschnitt: some View {
        Section("auswertungen.tagesansicht.titel") {
            if !zeitraumIstEinzelnerMonat {
                Text("auswertungen.tagesansicht.nicht_verfuegbar")
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("auswertungen.tagesansicht.nicht_verfuegbar")
            } else {
                Chart(tagesansichtDaten, id: \.self) { eintrag in
                    BarMark(
                        x: .value(Self.chartBeschriftungTag, eintrag.tag.tag),
                        y: .value(Self.chartBeschriftungSumme, Double(eintrag.summeCent) / 100)
                    )
                }
                .frame(height: 180)
                .accessibilityIdentifier("auswertungen.tagesansicht.diagramm")
            }
        }
    }

    private var herkunftAbschnitt: some View {
        Section("auswertungen.herkunft.titel") {
            LabeledContent("auswertungen.herkunft.wiederkehrend.titel") {
                Text(Geldbetrag.formatiert(cent: herkunftAufteilung.wiederkehrendSummeCent))
            }
            .accessibilityIdentifier("auswertungen.herkunft.wiederkehrend")

            LabeledContent("auswertungen.herkunft.unregelmaessig.titel") {
                Text(Geldbetrag.formatiert(cent: herkunftAufteilung.unregelmaessigSummeCent))
            }
            .accessibilityIdentifier("auswertungen.herkunft.unregelmaessig")
        }
    }

    private var groessteAusgabenAbschnitt: some View {
        Section("auswertungen.groesste.titel") {
            if ladezustand.groessteAusgaben.isEmpty {
                Text("auswertungen.groesste.leer")
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("auswertungen.groesste.leer")
            } else {
                ForEach(ladezustand.groessteAusgaben, id: \.metadaten.id) { ausgabe in
                    LabeledContent {
                        Text(ausgabe.betrag.formatiert())
                    } label: {
                        Text(ladezustand.kategorienNachID[ausgabe.kategorieID]?.name ?? "")
                    }
                    .accessibilityIdentifier("auswertungen.groesste.zeile")
                }
            }
        }
    }

    // MARK: - Zeitraum-Auswahl (eigenständig für diese Ansicht, F-18 – alle sieben Arten)

    private enum ZeitraumOption: Hashable {
        case aktuellerMonat, kalenderjahr, letztesKalenderjahr, yearToDate, letzte365Tage
        case gewaehlterMonat, benutzerdefiniert
    }

    private var zeitraumOptionAuswahl: Binding<ZeitraumOption> {
        Binding(
            get: {
                switch filterkontext.zeitraumArt {
                case .aktuellerMonat: return .aktuellerMonat
                case .kalenderjahr: return .kalenderjahr
                case .letztesKalenderjahr: return .letztesKalenderjahr
                case .yearToDate: return .yearToDate
                case .letzte365Tage: return .letzte365Tage
                case .gewaehlterMonat: return .gewaehlterMonat
                case .benutzerdefiniert: return .benutzerdefiniert
                }
            },
            set: { neueOption in
                // Ein Zeitraumwechsel setzt immer auch die Kategorie-Auswahl zurück (Entscheidung 15):
                // Ein Drill-down aus einem vorherigen Zeitraum bliebe sonst für einen fachlich neuen
                // Zeitraum stehen, obwohl seine Unterkategorie-Verteilung sich auf die alten Daten bezog.
                // `kategorieZuruecksetzen()` invalidiert dabei auch einen eventuell noch laufenden
                // Drill-down-Ladevorgang (I-13, Runde 2).
                switch neueOption {
                case .aktuellerMonat:
                    kategorieZuruecksetzen()
                    filterkontext.zeitraumArt = .aktuellerMonat
                case .kalenderjahr:
                    kategorieZuruecksetzen()
                    filterkontext.zeitraumArt = .kalenderjahr
                case .letztesKalenderjahr:
                    kategorieZuruecksetzen()
                    filterkontext.zeitraumArt = .letztesKalenderjahr
                case .yearToDate:
                    kategorieZuruecksetzen()
                    filterkontext.zeitraumArt = .yearToDate
                case .letzte365Tage:
                    kategorieZuruecksetzen()
                    filterkontext.zeitraumArt = .letzte365Tage
                case .gewaehlterMonat:
                    zeigeMonatsauswahl = true
                case .benutzerdefiniert:
                    zeigeBenutzerdefiniertenZeitraum = true
                }
            }
        )
    }

    private var zeitraumAnzeigeText: String {
        switch filterkontext.zeitraumArt {
        case .aktuellerMonat:
            return String(localized: "auswertungen.zeitraum.aktuellerMonat")
        case .kalenderjahr:
            return String(localized: "auswertungen.zeitraum.kalenderjahr")
        case .letztesKalenderjahr:
            return String(localized: "auswertungen.zeitraum.letztesKalenderjahr")
        case .yearToDate:
            return String(localized: "auswertungen.zeitraum.yearToDate")
        case .letzte365Tage:
            return String(localized: "auswertungen.zeitraum.letzte365Tage")
        case .gewaehlterMonat(let jahr, let monat):
            return Self.monatJahrText(jahr: jahr, monat: monat)
        case .benutzerdefiniert(let start, let ende):
            return "\(start.formatiertFuerAnzeige()) – \(ende.formatiertFuerAnzeige())"
        }
    }

    private static let monatJahrFormat: Date.FormatStyle = {
        Date.FormatStyle(locale: Locale(identifier: "de_DE"), timeZone: TimeZone(identifier: "UTC") ?? .gmt)
            .month(.wide)
            .year()
    }()

    private static func monatJahrText(jahr: Int, monat: Int) -> String {
        guard let tag = try? Kalendertag(jahr: jahr, monat: monat, tag: 1) else {
            return "\(monat)/\(jahr)"
        }
        return tag.alsUTCDatum().formatted(monatJahrFormat)
    }

    private static let monatKurzFormat: Date.FormatStyle = {
        Date.FormatStyle(locale: Locale(identifier: "de_DE"), timeZone: TimeZone(identifier: "UTC") ?? .gmt)
            .month(.abbreviated)
            .year(.twoDigits)
    }()

    private static func monatKurzText(jahr: Int, monat: Int) -> String {
        guard let tag = try? Kalendertag(jahr: jahr, monat: monat, tag: 1) else {
            return "\(monat)/\(jahr)"
        }
        return tag.alsUTCDatum().formatted(monatKurzFormat)
    }

    // MARK: - Kreisdiagramm-Drill-down

    /// Setzt die Hauptkategorie für den Kreisdiagramm-Drill-down (Entscheidung 7). Lädt dafür über
    /// `ladezustand.gueltigeUnterkategorienIDs(...)` zuerst die tatsächlichen Unterkategorien der neu
    /// gewählten `kategorieID` (Opus-Review-Befund I-13, P9, Entscheidung 15): `unterkategorieID` wird
    /// in dieser Ansicht nie über einen eigenen Picker gesetzt, sondern ausschließlich durch
    /// `mitKategorie(...)` selbst.
    private func drillDown(in kategorieID: UUID) {
        Task {
            // `nil` bedeutet: ein währenddessen gestarteter neuerer Aufruf (oder ein Rücksprung/
            // Zeitraumwechsel über `kategorieZuruecksetzen()`) hat bereits gewonnen – dieser Aufruf
            // verwirft sein eigenes, jetzt veraltetes Ergebnis (I-13, Runde 2).
            guard
                let gueltigeUnterkategorienIDs = await ladezustand.gueltigeUnterkategorienIDs(
                    fuerKategorie: kategorieID, unterkategorien: repositories.unterkategorien)
            else { return }
            filterkontext = filterkontext.mitKategorie(
                kategorieID, gueltigeUnterkategorienIDs: gueltigeUnterkategorienIDs)
        }
    }

    /// Setzt die Kategorie-Auswahl auf „alle Kategorien" zurück und invalidiert dabei einen eventuell
    /// noch laufenden `drillDown(in:)`-Ladevorgang (I-13, Runde 2) – ohne diese Invalidierung könnte
    /// ein für eine ältere Kategorie gestarteter, aber erst danach abgeschlossener Aufruf genau diesen
    /// Rücksprung wieder überschreiben. Gemeinsamer Rückweg für den „Zurück"-Button, alle fünf direkten
    /// Zeitraumarten und die beiden Zeitraum-Sheets – dieselbe Stelle, die schon vor dieser
    /// Nachbesserung `mitKategorie(nil, …)` aufrief (Entscheidung 15/I-5).
    private func kategorieZuruecksetzen() {
        ladezustand.drillDownInvalidieren()
        filterkontext = filterkontext.mitKategorie(nil, gueltigeUnterkategorienIDs: [])
    }

    // MARK: - Laden

    private func laden() async {
        await ladezustand.laden(
            ausgaben: repositories.ausgaben,
            kategorien: repositories.kategorien,
            haendler: repositories.haendler,
            unterkategorien: repositories.unterkategorien,
            filterkontext: filterkontext,
            heute: uhr.heute(),
            anzahlGroessteAusgaben: anzahlGroessteAusgaben
        )
    }
}

/// Eine Zeile der Kategorie-Verteilung: Symbol/Farbe und Name der Kategorie, Summe rechtsbündig.
/// Analog `UebersichtAnsicht.KategorieAnteilZeile` – bewusst dupliziert statt geteilt (Entscheidung 3:
/// jede Ansicht hält ihre eigene, unabhängige UI).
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
        .foregroundStyle(.primary)
    }
}

/// Sheet zur Auswahl eines beliebigen Kalendermonats (`Auswertungszeitraumart.gewaehlterMonat`).
/// Eigenständige Kopie von `GewaehlterMonatAuswahl` (`AusgabenListeFilterleiste.swift`) mit eigenen
/// Accessibility-Identifiern für diese Ansicht (Entscheidung 3: kein geteilter UI-Zustand zwischen
/// den Bildschirmen).
private struct AuswertungenGewaehlterMonatAuswahl: View {
    let heute: Kalendertag
    let onUebernehmen: (Int, Int) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var jahr: Int
    @State private var monat: Int

    /// `bestehenderWert` (Opus-Review-Befund I-6, P9, am Simulator verifiziert): War der Zeitraum
    /// bereits auf `.gewaehlterMonat` gesetzt, öffnet dieses Sheet erneut mit genau diesem Jahr/Monat
    /// statt – wie vor der Nachbesserung – stets mit „heute". Nur wenn zuvor eine andere Zeitraumart
    /// galt (erste Auswahl von „Anderer Monat"), bleibt „heute" der sinnvolle Startwert.
    init(heute: Kalendertag, bestehenderWert: Auswertungszeitraumart, onUebernehmen: @escaping (Int, Int) -> Void) {
        self.heute = heute
        self.onUebernehmen = onUebernehmen
        if case .gewaehlterMonat(let jahr, let monat) = bestehenderWert {
            _jahr = State(initialValue: jahr)
            _monat = State(initialValue: monat)
        } else {
            _jahr = State(initialValue: heute.jahr)
            _monat = State(initialValue: heute.monat)
        }
    }

    private var jahre: [Int] { Array((heute.jahr - 10)...heute.jahr) }

    var body: some View {
        NavigationStack {
            Form {
                Picker("auswertungen.zeitraum.monat_sheet.jahr", selection: $jahr) {
                    ForEach(jahre, id: \.self) { Text(String($0)).tag($0) }
                }
                .accessibilityIdentifier("auswertungen.zeitraum.monat_sheet.jahr")
                Picker("auswertungen.zeitraum.monat_sheet.monat", selection: $monat) {
                    ForEach(1...12, id: \.self) { Text(String($0)).tag($0) }
                }
                .accessibilityIdentifier("auswertungen.zeitraum.monat_sheet.monat")
            }
            .navigationTitle("auswertungen.zeitraum.monat_sheet.titel")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("allgemein.abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("auswertungen.zeitraum.uebernehmen") {
                        onUebernehmen(jahr, monat)
                        dismiss()
                    }
                    .accessibilityIdentifier("auswertungen.zeitraum.monat_sheet.uebernehmen")
                }
            }
        }
    }
}

/// Sheet zur Auswahl eines benutzerdefinierten Zeitraums (`Auswertungszeitraumart.benutzerdefiniert`).
/// Eigenständige Kopie von `BenutzerdefinierterZeitraumAuswahl` (`AusgabenListeFilterleiste.swift`),
/// siehe dort für die Begründung der Vorab-Validierung (Invariante 9).
private struct AuswertungenBenutzerdefinierterZeitraumAuswahl: View {
    let heute: Kalendertag
    let onUebernehmen: (Kalendertag, Kalendertag) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var start: Date
    @State private var ende: Date
    @State private var fehlermeldung: String?

    /// `bestehenderWert` (Opus-Review-Befund I-6, P9, am Simulator verifiziert): War der Zeitraum
    /// bereits auf `.benutzerdefiniert` gesetzt, öffnet dieses Sheet erneut mit genau diesem
    /// Start-/Enddatum statt stets mit „heute" für beide Felder.
    init(
        heute: Kalendertag, bestehenderWert: Auswertungszeitraumart,
        onUebernehmen: @escaping (Kalendertag, Kalendertag) -> Void
    ) {
        self.heute = heute
        self.onUebernehmen = onUebernehmen
        if case .benutzerdefiniert(let start, let ende) = bestehenderWert {
            _start = State(initialValue: start.alsUTCDatum())
            _ende = State(initialValue: ende.alsUTCDatum())
        } else {
            _start = State(initialValue: heute.alsUTCDatum())
            _ende = State(initialValue: heute.alsUTCDatum())
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                DatePicker(
                    "auswertungen.zeitraum.start",
                    selection: $start,
                    in: ...heute.alsUTCDatum(),
                    displayedComponents: .date
                )
                .environment(\.timeZone, TimeZone(identifier: "UTC") ?? .gmt)
                .accessibilityIdentifier("auswertungen.zeitraum.benutzerdefiniert_sheet.start")

                DatePicker(
                    "auswertungen.zeitraum.ende",
                    selection: $ende,
                    in: ...heute.alsUTCDatum(),
                    displayedComponents: .date
                )
                .environment(\.timeZone, TimeZone(identifier: "UTC") ?? .gmt)
                .accessibilityIdentifier("auswertungen.zeitraum.benutzerdefiniert_sheet.ende")

                if let fehlermeldung {
                    Text(fehlermeldung)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .accessibilityIdentifier("auswertungen.zeitraum.benutzerdefiniert_sheet.fehlermeldung")
                }
            }
            .navigationTitle("auswertungen.zeitraum.benutzerdefiniert_sheet.titel")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("allgemein.abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("auswertungen.zeitraum.uebernehmen") { uebernehmen() }
                        .accessibilityIdentifier("auswertungen.zeitraum.benutzerdefiniert_sheet.uebernehmen")
                }
            }
        }
    }

    private func uebernehmen() {
        do {
            let startTag = try Kalendertag(ausUTCDatum: start)
            let endeTag = try Kalendertag(ausUTCDatum: ende)
            _ = try Auswertungszeitraum(art: .benutzerdefiniert(start: startTag, ende: endeTag), heute: heute)
            onUebernehmen(startTag, endeTag)
            dismiss()
        } catch {
            fehlermeldung = error.localizedDescription
        }
    }
}
