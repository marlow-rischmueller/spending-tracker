import AusgabenDomain
import SwiftUI

/// Filterleiste der Ausgabenliste (F-20): Zeitraum, Kategorie/Unterkategorie, Händler,
/// Zahlungsquelle, Herkunft und Volltextsuche.
///
/// Alle Felder außer dem Zeitraum sind ein direkter Ausschnitt aus `AuswertungsFilterkontext` – der
/// Aufrufer (`AusgabenListeAnsicht`) leitet daraus über `aktuellerFilter(heute:)` denselben
/// `AusgabenFilter` ab wie jeder andere Repository-Aufruf dieser Ansicht (P9-Akzeptanzmatrix
/// Entscheidung 3). Ein Kategoriewechsel läuft ausschließlich über `mitKategorie(...)`, nie über eine
/// direkte Feldzuweisung (Entscheidung 15, Invariante 13): Da eine `Unterkategorie` eindeutig nur
/// einer einzigen Elternkategorie gehört, macht ein Kategoriewechsel eine zuvor gewählte
/// Unterkategorie strukturell immer ungültig – `gueltigeUnterkategorienIDs: []` setzt sie deshalb in
/// jedem Fall zurück, ohne vorher asynchron die Unterkategorien der neuen Kategorie laden zu müssen.
struct AusgabenListeFilterleiste: View {
    @Binding var filterkontext: AuswertungsFilterkontext
    let repositories: AppRepositories
    let kategorien: [Kategorie]
    let haendler: [Haendler]
    let zahlungsquellen: [Zahlungsquelle]
    let heute: Kalendertag
    let onFehler: (String) -> Void
    /// Opus-Review-Befund (Runde 2, P9): Die beiden Sheets wurden ursprünglich mit lokalem `@State`
    /// direkt auf dem `Group` dieser Ansicht präsentiert (`.sheet(isPresented:)` auf einer als
    /// `List`/`Section`-Inhalt eingebetteten Kindview). Das präsentierte dort reproduzierbar **nie**
    /// ein Sheet – der Picker-Tap wurde zugestellt, `zeigeMonatsauswahl`/`zeigeBenutzerdefiniertenZeitraum`
    /// wurden nachweislich `true`, aber SwiftUI zeigte keine der beiden Sheets an. Behoben durch
    /// Auslagerung von Zustand und Präsentation in den Aufrufer (`AusgabenListeAnsicht`), der die
    /// Sheets – wie im strukturell identischen, bereits funktionierenden `AuswertungenAnsicht` –
    /// direkt auf der äußeren `List` präsentiert statt auf einem verschachtelten Kindview-`Group`.
    @Binding var zeigeMonatsauswahl: Bool
    @Binding var zeigeBenutzerdefiniertenZeitraum: Bool

    @State private var unterkategorienDerGewaehltenKategorie: [Unterkategorie] = []
    /// Schützt `unterkategorienLaden(fuer:)` gegen veraltete Ergebnisse bei schnellem Kategoriewechsel
    /// (Opus-Review-Befund I-3, P9): Ohne Generationsprüfung könnte bei A→B→C ein für A gestarteter,
    /// aber erst nach C abgeschlossener Ladevorgang `unterkategorienDerGewaehltenKategorie` noch
    /// überschreiben, obwohl `filterkontext.kategorieID` inzwischen C ist – die Picker-Liste zeigte
    /// dann A's Unterkategorien für eine tatsächlich auf C gesetzte Hauptkategorie. Gleiches Muster wie
    /// `Ladekoordinator` (`Infrastruktur/Ladekoordinator.swift`), hier als eigene Instanz, weil dieser
    /// Ladevorgang unabhängig vom Haupt-Ladevorgang der Ansicht (`AusgabenListeAnsicht.laden()`) läuft.
    @State private var unterkategorienLadekoordinator = Ladekoordinator()

    private var kategorieAuswahl: Binding<UUID?> {
        Binding(
            get: { filterkontext.kategorieID },
            set: { neueKategorieID in
                filterkontext = filterkontext.mitKategorie(neueKategorieID, gueltigeUnterkategorienIDs: [])
                Task { await unterkategorienLaden(fuer: neueKategorieID) }
            }
        )
    }

    private var volltextEingabe: Binding<String> {
        Binding(get: { filterkontext.volltext ?? "" }, set: { filterkontext.volltext = $0 })
    }

    /// Über `mitUnterkategorie(...)` statt einer direkten Bindung an `$filterkontext.unterkategorieID`
    /// (Opus-Review-Befund I-3, P9, Invariante 13) – siehe dort für die Begründung.
    private var unterkategorieAuswahl: Binding<UUID?> {
        Binding(
            get: { filterkontext.unterkategorieID },
            set: { filterkontext = filterkontext.mitUnterkategorie($0) }
        )
    }

    /// Auswahlwerte des Zeitraum-`Picker`s. Getrennt von `Auswertungszeitraumart` selbst, weil zwei
    /// Fälle (gewählter Monat, benutzerdefiniert) zusätzliche Werte brauchen, die nicht direkt als
    /// statischer `Picker`-Tag taugen – ihre Auswahl öffnet stattdessen das passende Sheet, das den
    /// eigentlichen Wert liefert.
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
                switch neueOption {
                case .aktuellerMonat: filterkontext.zeitraumArt = .aktuellerMonat
                case .kalenderjahr: filterkontext.zeitraumArt = .kalenderjahr
                case .letztesKalenderjahr: filterkontext.zeitraumArt = .letztesKalenderjahr
                case .yearToDate: filterkontext.zeitraumArt = .yearToDate
                case .letzte365Tage: filterkontext.zeitraumArt = .letzte365Tage
                case .gewaehlterMonat: zeigeMonatsauswahl = true
                case .benutzerdefiniert: zeigeBenutzerdefiniertenZeitraum = true
                }
            }
        )
    }

    private var zeitraumAnzeigeText: String {
        switch filterkontext.zeitraumArt {
        case .aktuellerMonat:
            return String(localized: "ausgabenliste.filter.zeitraum.aktuellerMonat")
        case .kalenderjahr:
            return String(localized: "ausgabenliste.filter.zeitraum.kalenderjahr")
        case .letztesKalenderjahr:
            return String(localized: "ausgabenliste.filter.zeitraum.letztesKalenderjahr")
        case .yearToDate:
            return String(localized: "ausgabenliste.filter.zeitraum.yearToDate")
        case .letzte365Tage:
            return String(localized: "ausgabenliste.filter.zeitraum.letzte365Tage")
        case .gewaehlterMonat(let jahr, let monat):
            return Self.monatJahrText(jahr: jahr, monat: monat)
        case .benutzerdefiniert(let start, let ende):
            return "\(start.formatiertFuerAnzeige()) – \(ende.formatiertFuerAnzeige())"
        }
    }

    /// Bei `.gewaehlterMonat` und `.benutzerdefiniert` benennt der `Picker`-Wert selbst nur die
    /// Zeitraum**art**, nicht den konkreten Zeitraum – deshalb zeigt nur hier eine zugehörige
    /// Unterzeile den tatsächlich aufgelösten Zeitraum (z. B. „März 2026“ oder ein konkretes
    /// Start-/Enddatum). Bei den fünf übrigen Arten benennt der Picker-Wert den Zeitraum bereits
    /// vollständig, eine zusätzliche Zeile wäre eine reine Wiederholung (E-15).
    private var zeitraumZeigtUnterzeile: Bool {
        switch filterkontext.zeitraumArt {
        case .gewaehlterMonat, .benutzerdefiniert: return true
        default: return false
        }
    }

    var body: some View {
        Group {
            Picker("ausgabenliste.filter.zeitraum.titel", selection: zeitraumOptionAuswahl) {
                Text("ausgabenliste.filter.zeitraum.aktuellerMonat").tag(ZeitraumOption.aktuellerMonat)
                Text("ausgabenliste.filter.zeitraum.kalenderjahr").tag(ZeitraumOption.kalenderjahr)
                Text("ausgabenliste.filter.zeitraum.letztesKalenderjahr").tag(ZeitraumOption.letztesKalenderjahr)
                Text("ausgabenliste.filter.zeitraum.yearToDate").tag(ZeitraumOption.yearToDate)
                Text("ausgabenliste.filter.zeitraum.letzte365Tage").tag(ZeitraumOption.letzte365Tage)
                Text("ausgabenliste.filter.zeitraum.anderer_monat").tag(ZeitraumOption.gewaehlterMonat)
                Text("ausgabenliste.filter.zeitraum.benutzerdefiniert_waehlen").tag(ZeitraumOption.benutzerdefiniert)
            }
            .accessibilityIdentifier("ausgabenliste.filter.zeitraum")

            if zeitraumZeigtUnterzeile {
                Text(zeitraumAnzeigeText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("ausgabenliste.filter.zeitraum.anzeige")
            }

            Picker("ausgabenliste.filter.kategorie.titel", selection: kategorieAuswahl) {
                Text("ausgabenliste.filter.kategorie.alle").tag(UUID?.none)
                ForEach(kategorien, id: \.metadaten.id) { kategorie in
                    Text(kategorie.name).tag(Optional(kategorie.metadaten.id))
                }
            }
            .accessibilityIdentifier("ausgabenliste.filter.kategorie")

            if !unterkategorienDerGewaehltenKategorie.isEmpty {
                Picker("ausgabenliste.filter.unterkategorie.titel", selection: unterkategorieAuswahl) {
                    Text("ausgabenliste.filter.unterkategorie.alle").tag(UUID?.none)
                    ForEach(unterkategorienDerGewaehltenKategorie, id: \.metadaten.id) { unterkategorie in
                        Text(unterkategorie.name).tag(Optional(unterkategorie.metadaten.id))
                    }
                }
                .accessibilityIdentifier("ausgabenliste.filter.unterkategorie")
            }

            Picker("ausgabenliste.filter.haendler.titel", selection: $filterkontext.haendlerID) {
                Text("ausgabenliste.filter.haendler.alle").tag(UUID?.none)
                ForEach(haendler, id: \.metadaten.id) { eintrag in
                    Text(eintrag.anzeigename).tag(Optional(eintrag.metadaten.id))
                }
            }
            .accessibilityIdentifier("ausgabenliste.filter.haendler")

            Picker("ausgabenliste.filter.zahlungsquelle.titel", selection: $filterkontext.zahlungsquelleID) {
                Text("ausgabenliste.filter.zahlungsquelle.alle").tag(UUID?.none)
                ForEach(zahlungsquellen, id: \.metadaten.id) { zahlungsquelle in
                    Text(zahlungsquelle.name).tag(Optional(zahlungsquelle.metadaten.id))
                }
            }
            .accessibilityIdentifier("ausgabenliste.filter.zahlungsquelle")

            Picker("ausgabenliste.filter.herkunft.titel", selection: $filterkontext.herkunft) {
                Text("ausgabenliste.filter.herkunft.alle").tag(Herkunft?.none)
                Text("ausgabenliste.filter.herkunft.wiederkehrend").tag(Optional(Herkunft.wiederkehrend))
                Text("ausgabenliste.filter.herkunft.unregelmaessig").tag(Optional(Herkunft.manuell))
            }
            .accessibilityIdentifier("ausgabenliste.filter.herkunft")

            TextField("ausgabenliste.filter.volltext.platzhalter", text: volltextEingabe)
                .autocorrectionDisabled()
                .accessibilityIdentifier("ausgabenliste.filter.volltext")
        }
        .task { await unterkategorienLaden(fuer: filterkontext.kategorieID) }
    }

    private func unterkategorienLaden(fuer kategorieID: UUID?) async {
        let (_, istAktuell) = unterkategorienLadekoordinator.neuerDurchlauf()

        guard let kategorieID else {
            guard istAktuell() else { return }
            unterkategorienDerGewaehltenKategorie = []
            return
        }
        do {
            let ergebnis = try await repositories.unterkategorien.fuerKategorie(
                kategorieID, einschliesslichArchivierter: true)
            guard istAktuell() else { return }
            unterkategorienDerGewaehltenKategorie = ergebnis
        } catch {
            guard istAktuell() else { return }
            unterkategorienDerGewaehltenKategorie = []
            onFehler(error.localizedDescription)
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
}

/// Sheet zur Auswahl eines beliebigen Kalendermonats (`Auswertungszeitraumart.gewaehlterMonat`).
struct GewaehlterMonatAuswahl: View {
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
                Picker("ausgabenliste.filter.zeitraum.monat_sheet.jahr", selection: $jahr) {
                    ForEach(jahre, id: \.self) { Text(String($0)).tag($0) }
                }
                .accessibilityIdentifier("ausgabenliste.filter.zeitraum.monat_sheet.jahr")
                Picker("ausgabenliste.filter.zeitraum.monat_sheet.monat", selection: $monat) {
                    ForEach(1...12, id: \.self) { Text(String($0)).tag($0) }
                }
                .accessibilityIdentifier("ausgabenliste.filter.zeitraum.monat_sheet.monat")
            }
            .navigationTitle("ausgabenliste.filter.zeitraum.monat_sheet.titel")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("allgemein.abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("ausgabenliste.filter.zeitraum.uebernehmen") {
                        onUebernehmen(jahr, monat)
                        dismiss()
                    }
                    .accessibilityIdentifier("ausgabenliste.filter.zeitraum.monat_sheet.uebernehmen")
                }
            }
        }
    }
}

/// Sheet zur Auswahl eines benutzerdefinierten Zeitraums (`Auswertungszeitraumart.benutzerdefiniert`).
///
/// Validiert über die echte `Auswertungszeitraum`-Auflösung, **bevor** der neue Zeitraum in den
/// Filterkontext übernommen wird (Invariante 9): Ein ungültiger Zeitraum (Ende vor Start, länger als
/// ein Jahr) löst dadurch nie einen Ladevorgang mit einem später scheiternden `AusgabenFilter` aus,
/// sondern bleibt bereits im Sheet mit einer deutschen Fehlermeldung stehen.
struct BenutzerdefinierterZeitraumAuswahl: View {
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
                    "ausgabenliste.filter.zeitraum.start",
                    selection: $start,
                    in: ...heute.alsUTCDatum(),
                    displayedComponents: .date
                )
                .environment(\.timeZone, TimeZone(identifier: "UTC") ?? .gmt)
                .accessibilityIdentifier("ausgabenliste.filter.zeitraum.benutzerdefiniert_sheet.start")

                DatePicker(
                    "ausgabenliste.filter.zeitraum.ende",
                    selection: $ende,
                    in: ...heute.alsUTCDatum(),
                    displayedComponents: .date
                )
                .environment(\.timeZone, TimeZone(identifier: "UTC") ?? .gmt)
                .accessibilityIdentifier("ausgabenliste.filter.zeitraum.benutzerdefiniert_sheet.ende")

                if let fehlermeldung {
                    Text(fehlermeldung)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .accessibilityIdentifier("ausgabenliste.filter.zeitraum.benutzerdefiniert_sheet.fehlermeldung")
                }
            }
            .navigationTitle("ausgabenliste.filter.zeitraum.benutzerdefiniert_sheet.titel")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("allgemein.abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("ausgabenliste.filter.zeitraum.uebernehmen") { uebernehmen() }
                        .accessibilityIdentifier("ausgabenliste.filter.zeitraum.benutzerdefiniert_sheet.uebernehmen")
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
