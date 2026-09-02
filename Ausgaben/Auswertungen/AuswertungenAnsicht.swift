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

    @State private var ausgaben: [Ausgabe] = []
    @State private var vorperiodeAusgaben: [Ausgabe] = []
    @State private var groessteAusgaben: [Ausgabe] = []
    @State private var kategorienNachID: [UUID: Kategorie] = [:]
    @State private var unterkategorienNachID: [UUID: Unterkategorie] = [:]
    /// Der zum Ladezeitpunkt tatsächlich aufgelöste Zeitraum (aus `AusgabenFilter.zeitraum` des
    /// Haupt-Fetches) – separat vom `@State`, damit Monatsverlauf/Tagesansicht exakt den Zeitraum der
    /// gerade angezeigten Daten verwenden, nicht einen zwischenzeitlich neu berechneten.
    @State private var geladenerZeitraum: Kalenderzeitraum?
    @State private var fehlermeldung: String?
    /// Serialisiert `laden()` gegen sich selbst – identisches Muster wie `AusgabenListeAnsicht`/
    /// `UebersichtAnsicht` (P8-Akzeptanzmatrix Abschnitt 3.4 Punkt 3).
    @State private var ladekoordinator = Ladekoordinator()
    /// Schützt `drillDown(in:)` gegen veraltete Ergebnisse (Opus-Review-Befund I-13, Runde 2, P9):
    /// `drillDown(in:)` lädt die gültigen Unterkategorien der Zielkategorie asynchron, bevor es
    /// `filterkontext.mitKategorie(...)` anwendet. Ohne Generationsprüfung könnte ein für eine ältere
    /// Kategorie gestarteter, aber erst danach abgeschlossener Aufruf einen inzwischen durch einen
    /// neueren Kategorie-Tap, einen Zeitraumwechsel oder den Rücksprung „alle Kategorien" gesetzten
    /// Zustand wieder überschreiben. `kategorieZuruecksetzen()` und `drillDown(in:)` teilen sich diese
    /// eine Instanz, damit **jede** konkurrierende Zustandsänderung eine noch laufende Kategorie-Anfrage
    /// invalidiert – unabhängig davon, wo sie ausgelöst wurde.
    @State private var drillDownLadekoordinator = Ladekoordinator()

    @State private var zeigeMonatsauswahl = false
    @State private var zeigeBenutzerdefiniertenZeitraum = false

    // MARK: - Abgeleitete Kennzahlen (rein aus geladenen Ausgaben, Auswertung.swift)

    private var gesamtsummeCent: Int64 { Auswertung.gesamtsummeCent(ausgaben) }
    private var vorperiodeSummeCent: Int64 { Auswertung.gesamtsummeCent(vorperiodeAusgaben) }
    private var vergleich: Vergleichswert {
        Vergleichswert.berechnen(aktuellCent: gesamtsummeCent, vorperiodeCent: vorperiodeSummeCent)
    }
    private var kategorieVerteilung: [Auswertung.KategorieAnteil] { Auswertung.verteilungNachKategorie(ausgaben) }
    private var unterkategorieVerteilung: [Auswertung.UnterkategorieAnteil] {
        guard let kategorieID = filterkontext.kategorieID else { return [] }
        return Auswertung.verteilungNachUnterkategorie(ausgaben, hauptkategorieID: kategorieID)
    }
    private var monatsverlaufDaten: [Auswertung.Monatssumme] {
        guard let zeitraum = geladenerZeitraum else { return [] }
        return Auswertung.monatsverlauf(ausgaben: ausgaben, zeitraum: zeitraum)
    }
    /// Tagesansicht ist laut F-19 „innerhalb eines Monats“ gemeint – bei einem Zeitraum, der nicht
    /// exakt einen Kalendermonat umfasst (Kalenderjahr, YTD, 365 Tage, mehrmonatig benutzerdefiniert),
    /// zeigt die Ansicht stattdessen einen erklärenden Hinweis statt einer irreführenden Tagesreihe
    /// über mehrere Monate hinweg (reversible, kleine UX-Entscheidung, CLAUDE.md §13).
    private var zeitraumIstEinzelnerMonat: Bool {
        guard let zeitraum = geladenerZeitraum else { return false }
        return zeitraum.start.tag == 1 && zeitraum.ende == zeitraum.start.letzterTagDesMonats()
    }
    private var tagesansichtDaten: [Auswertung.Tagessumme] {
        guard zeitraumIstEinzelnerMonat, let zeitraum = geladenerZeitraum else { return [] }
        return Auswertung.tagesansicht(ausgaben: ausgaben, monat: zeitraum)
    }
    private var herkunftAufteilung: Auswertung.HerkunftAufteilung { Auswertung.herkunftAufteilung(ausgaben) }

    var body: some View {
        NavigationStack {
            List {
                zeitraumAbschnitt
                kennzahlenAbschnitt
                kategorienAbschnitt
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
                Text(String(Auswertung.anzahl(ausgaben)))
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

    private var kategorienAbschnitt: some View {
        Section("auswertungen.kategorien.titel") {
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
                            Self.chartBeschriftungKategorie, kategorienNachID[anteil.kategorieID]?.name ?? "")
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
                            kategorie: kategorienNachID[anteil.kategorieID], summeCent: anteil.summeCent)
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
        return unterkategorienNachID[unterkategorieID]?.name ?? ""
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
            if groessteAusgaben.isEmpty {
                Text("auswertungen.groesste.leer")
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("auswertungen.groesste.leer")
            } else {
                ForEach(groessteAusgaben, id: \.metadaten.id) { ausgabe in
                    LabeledContent {
                        Text(ausgabe.betrag.formatiert())
                    } label: {
                        Text(kategorienNachID[ausgabe.kategorieID]?.name ?? "")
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

    /// Setzt die Hauptkategorie für den Kreisdiagramm-Drill-down (Entscheidung 7). Lädt dafür zuerst
    /// die tatsächlichen Unterkategorien der neu gewählten `kategorieID`, statt wie zuvor stets ein
    /// leeres Set zu übergeben (Opus-Review-Befund I-13, P9, Entscheidung 15): `unterkategorieID` wird
    /// in dieser Ansicht nie über einen eigenen Picker gesetzt, sondern ausschließlich durch
    /// `mitKategorie(...)` selbst – ein leeres Set war deshalb bislang folgenlos, entsprach aber nicht
    /// dem in Entscheidung 15 vorgesehenen Vertrag „echte, geladene Stammdaten des Aufrufers“.
    private func drillDown(in kategorieID: UUID) {
        let (_, istAktuell) = drillDownLadekoordinator.neuerDurchlauf()
        Task {
            let gueltigeUnterkategorienIDs: Set<UUID>
            if let unterkategorien = try? await repositories.unterkategorien.fuerKategorie(
                kategorieID, einschliesslichArchivierter: true)
            {
                gueltigeUnterkategorienIDs = Set(unterkategorien.map(\.metadaten.id))
            } else {
                gueltigeUnterkategorienIDs = []
            }
            // Eine währenddessen gestartete neuere Kategorie-Anfrage oder ein währenddessen erfolgter
            // Rücksprung/Zeitraumwechsel (`kategorieZuruecksetzen()`) hat bereits gewonnen – dieser
            // Durchlauf verwirft sein eigenes, jetzt veraltetes Ergebnis (I-13, Runde 2).
            guard istAktuell() else { return }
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
        _ = drillDownLadekoordinator.neuerDurchlauf()
        filterkontext = filterkontext.mitKategorie(nil, gueltigeUnterkategorienIDs: [])
    }

    // MARK: - Laden

    private func laden() async {
        let (_, istAktuell) = ladekoordinator.neuerDurchlauf()
        let heute = uhr.heute()

        let aktuellerFilter: AusgabenFilter
        let vorperiodeFilter: AusgabenFilter
        do {
            aktuellerFilter = try filterkontext.aktuellerFilter(heute: heute)
            vorperiodeFilter = try filterkontext.vorperiodeFilter(heute: heute)
        } catch {
            // Strukturell nicht erreichbar: `AuswertungenBenutzerdefinierterZeitraumAuswahl` validiert
            // bereits vor der Übernahme (Invariante 9) – dennoch zur Verteidigung in der Tiefe
            // behandelt statt erzwungen, analog `AusgabenListeAnsicht.laden()`. Vorherige Werte bleiben
            // sichtbar (Fehlerfall-Vorgabe: Ladefehler leeren keine bestehende Anzeige).
            guard istAktuell() else { return }
            fehlermeldung = error.localizedDescription
            return
        }

        do {
            async let hauptErgebnis = repositories.ausgaben.suchen(aktuellerFilter, sortierung: .datumAbsteigend)
            async let vorperiodeErgebnis = repositories.ausgaben.suchen(vorperiodeFilter, sortierung: .datumAbsteigend)
            async let groessteErgebnis = repositories.ausgaben.suchen(
                aktuellerFilter, sortierung: .betragAbsteigend, limit: anzahlGroessteAusgaben)
            async let kategorienErgebnis = repositories.kategorien.alle(einschliesslichArchivierter: true)

            let hauptListe = try await hauptErgebnis
            let vorperiodeListe = try await vorperiodeErgebnis
            let groessteListe = try await groessteErgebnis
            let kategorienListe = try await kategorienErgebnis

            // Unterkategorien werden nur bei aktivem Drill-down gebraucht (Namen der
            // Unterkategorie-Verteilung) – ein zusätzlicher Roundtrip nur in diesem Fall.
            var unterkategorienListe: [Unterkategorie] = []
            if let kategorieID = filterkontext.kategorieID {
                unterkategorienListe = try await repositories.unterkategorien.fuerKategorie(
                    kategorieID, einschliesslichArchivierter: true)
            }

            // Ein währenddessen gestarteter, neuerer Durchlauf hat bereits gewonnen – dieser hier
            // verwirft sein eigenes, jetzt veraltetes Ergebnis.
            guard istAktuell() else { return }

            ausgaben = hauptListe
            vorperiodeAusgaben = vorperiodeListe
            groessteAusgaben = groessteListe
            geladenerZeitraum = aktuellerFilter.zeitraum
            kategorienNachID = Dictionary(
                kategorienListe.map { ($0.metadaten.id, $0) }, uniquingKeysWith: { erste, _ in erste })
            unterkategorienNachID = Dictionary(
                unterkategorienListe.map { ($0.metadaten.id, $0) }, uniquingKeysWith: { erste, _ in erste })
        } catch {
            guard istAktuell() else { return }
            fehlermeldung = error.localizedDescription
        }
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
