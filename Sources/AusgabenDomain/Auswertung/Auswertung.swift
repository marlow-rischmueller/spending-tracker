import Foundation

/// Reine Aggregationsfunktionen für F-17/F-18/F-19 auf einer bereits über
/// `AusgabeRepository.suchen(...)` geladenen `[Ausgabe]`-Menge (P9-Akzeptanzmatrix Entscheidung 5).
///
/// Kein Persistenzbezug – wie `Aenderungskennungsvergabe`/`WiederholungsSerieStatus` testbar ohne
/// Fake/SwiftData. Summen werden als `Int64`-Cent statt `Geldbetrag` geliefert: Eine Summe über
/// mehrere (auch null) Ausgaben ist legitim `0`, ein Wert, den `Geldbetrag` selbst nicht darstellen
/// darf (F-03 gilt für eine einzelne Ausgabe, nicht für eine Summe). `Geldbetrag.formatiert(cent:)`
/// formatiert diese Summen im deutschen Euroformat.
public enum Auswertung {
    /// Summe der Beträge aller übergebenen Ausgaben, in Cent. `0` für eine leere Menge.
    public static func gesamtsummeCent(_ ausgaben: [Ausgabe]) -> Int64 {
        ausgaben.reduce(0) { $0 + $1.betrag.cent }
    }

    /// Anzahl der übergebenen Ausgaben (F-17).
    public static func anzahl(_ ausgaben: [Ausgabe]) -> Int {
        ausgaben.count
    }

    // MARK: - Verteilung nach Kategorie/Unterkategorie (F-19)

    /// Ein Anteil der Kategorie-Verteilung: eine Hauptkategorie mit der Summe aller ihr direkt oder
    /// über eine Unterkategorie zugeordneten Ausgaben.
    public struct KategorieAnteil: Equatable, Hashable, Sendable {
        public let kategorieID: UUID
        public let summeCent: Int64

        public init(kategorieID: UUID, summeCent: Int64) {
            self.kategorieID = kategorieID
            self.summeCent = summeCent
        }
    }

    /// Verteilung der übergebenen Ausgaben nach Hauptkategorie, absteigend nach Summe sortiert.
    /// Kategorien ohne jede übergebene Ausgabe erscheinen nicht (anders als Monatsverlauf/Tagesansicht
    /// gibt es hier keine vollständige, vorab bekannte Kategorienliste, gegen die aufgefüllt werden
    /// könnte – die UI kombiniert das Ergebnis bei Bedarf mit den geladenen Kategorie-Stammdaten).
    public static func verteilungNachKategorie(_ ausgaben: [Ausgabe]) -> [KategorieAnteil] {
        var summenNachKategorie: [UUID: Int64] = [:]
        for ausgabe in ausgaben {
            summenNachKategorie[ausgabe.kategorieID, default: 0] += ausgabe.betrag.cent
        }
        return
            summenNachKategorie
            .map { KategorieAnteil(kategorieID: $0.key, summeCent: $0.value) }
            .sorted(by: kategorieAnteilVorSortierschluessel)
    }

    /// Deterministischer Tie-Break bei Summengleichstand (Opus-Review-Befund I-7, P9): Ohne diesen
    /// zweiten Vergleich wäre die Reihenfolge zweier Kategorien mit exakt gleicher Summe von der
    /// Iterationsreihenfolge des internen `[UUID: Int64]`-Dictionaries abhängig – randomisiert je
    /// Prozessstart, nicht nur je Programmlauf identisch. Das beträfe sowohl die Zeilenreihenfolge als
    /// auch die Kreisdiagramm-Farbzuordnung (`repository-vertraege.md` begründet dieselbe
    /// Tie-Break-Notwendigkeit bereits für `AusgabenSortierung`).
    private static func kategorieAnteilVorSortierschluessel(_ erster: KategorieAnteil, _ zweiter: KategorieAnteil)
        -> Bool
    {
        if erster.summeCent != zweiter.summeCent { return erster.summeCent > zweiter.summeCent }
        return erster.kategorieID.uuidString < zweiter.kategorieID.uuidString
    }

    /// Ein Anteil der Unterkategorie-Verteilung innerhalb einer Hauptkategorie. `unterkategorieID ==
    /// nil` ist der Posten „ohne Unterkategorie“ (F-19: „Kategorien ohne Unterkategorie zählen zur
    /// Hauptkategorie“).
    public struct UnterkategorieAnteil: Equatable, Hashable, Sendable {
        public let unterkategorieID: UUID?
        public let summeCent: Int64

        public init(unterkategorieID: UUID?, summeCent: Int64) {
            self.unterkategorieID = unterkategorieID
            self.summeCent = summeCent
        }
    }

    /// Verteilung der einer bestimmten Hauptkategorie zugeordneten Ausgaben nach Unterkategorie,
    /// absteigend nach Summe sortiert. `ausgaben`, deren `kategorieID` nicht `hauptkategorieID`
    /// entspricht, werden ignoriert (der Aufrufer übergibt üblicherweise bereits eine über
    /// `AuswertungsFilterkontext.kategorieID` gefilterte Menge).
    public static func verteilungNachUnterkategorie(
        _ ausgaben: [Ausgabe], hauptkategorieID: UUID
    ) -> [UnterkategorieAnteil] {
        var summenNachUnterkategorie: [UUID?: Int64] = [:]
        for ausgabe in ausgaben where ausgabe.kategorieID == hauptkategorieID {
            summenNachUnterkategorie[ausgabe.unterkategorieID, default: 0] += ausgabe.betrag.cent
        }
        return
            summenNachUnterkategorie
            .map { UnterkategorieAnteil(unterkategorieID: $0.key, summeCent: $0.value) }
            .sorted(by: unterkategorieAnteilVorSortierschluessel)
    }

    /// Deterministischer Tie-Break bei Summengleichstand, analog `kategorieAnteilVorSortierschluessel`
    /// (Opus-Review-Befund I-7, P9). `nil` (Posten „ohne Unterkategorie“) sortiert dabei vor jeder
    /// echten `UUID`, da der leere String lexikografisch vor jedem UUID-String liegt – ein fester,
    /// reproduzierbarer Platz statt einer weiteren Zufallsquelle.
    private static func unterkategorieAnteilVorSortierschluessel(
        _ erster: UnterkategorieAnteil, _ zweiter: UnterkategorieAnteil
    ) -> Bool {
        if erster.summeCent != zweiter.summeCent { return erster.summeCent > zweiter.summeCent }
        return (erster.unterkategorieID?.uuidString ?? "") < (zweiter.unterkategorieID?.uuidString ?? "")
    }

    // MARK: - Monatsverlauf/Tagesansicht (F-19)

    /// Ein Monat mit seiner Ausgabensumme.
    public struct Monatssumme: Equatable, Hashable, Sendable {
        public let jahr: Int
        public let monat: Int
        public let summeCent: Int64

        public init(jahr: Int, monat: Int, summeCent: Int64) {
            self.jahr = jahr
            self.monat = monat
            self.summeCent = summeCent
        }
    }

    /// Summe je Kalendermonat über den gesamten `zeitraum`, einschließlich Monate ohne jede Ausgabe
    /// (Summe `0`).
    ///
    /// `zeitraum` ist ein eigenes Argument, nicht aus `ausgaben` abgeleitet: Ein Monat ganz ohne
    /// Ausgabe lässt sich aus der `[Ausgabe]`-Menge allein nicht von einem außerhalb des gewählten
    /// Zeitraums liegenden, nicht existierenden Monat unterscheiden – die Menge enthält per Definition
    /// keine Nullwerte, und ihr Wertebereich (kleinstes/größtes Datum der Treffer) wäre bei
    /// lückenhaften Daten ein zu enger Ersatz für den tatsächlich gewählten Zeitraum.
    public static func monatsverlauf(ausgaben: [Ausgabe], zeitraum: Kalenderzeitraum) -> [Monatssumme] {
        var ergebnis: [Monatssumme] = []
        var monatsstart = Kalendertag(geprueft: zeitraum.start.jahr, zeitraum.start.monat, 1)
        while monatsstart <= zeitraum.ende {
            let monatsende = monatsstart.letzterTagDesMonats()
            let summe =
                ausgaben
                .filter { zeitraum.enthaelt($0.datum) && $0.datum >= monatsstart && $0.datum <= monatsende }
                .reduce(Int64(0)) { $0 + $1.betrag.cent }
            ergebnis.append(Monatssumme(jahr: monatsstart.jahr, monat: monatsstart.monat, summeCent: summe))
            monatsstart = monatsstart.plus(monate: 1, anker: 1)
        }
        return ergebnis
    }

    /// Ein Tag mit seiner Ausgabensumme.
    public struct Tagessumme: Equatable, Hashable, Sendable {
        public let tag: Kalendertag
        public let summeCent: Int64

        public init(tag: Kalendertag, summeCent: Int64) {
            self.tag = tag
            self.summeCent = summeCent
        }
    }

    /// Summe je Kalendertag über den gesamten `monat`-Zeitraum, einschließlich Tage ohne jede Ausgabe
    /// (Summe `0`). Dieselbe Begründung wie bei `monatsverlauf(ausgaben:zeitraum:)`: `monat` ist ein
    /// eigenes Argument, weil ein Tag ohne Ausgabe sonst nicht von einem außerhalb des Monats
    /// liegenden Tag unterscheidbar wäre.
    public static func tagesansicht(ausgaben: [Ausgabe], monat: Kalenderzeitraum) -> [Tagessumme] {
        var ergebnis: [Tagessumme] = []
        var aktuellerTag = monat.start
        while aktuellerTag <= monat.ende {
            let tagFestgehalten = aktuellerTag
            let summe =
                ausgaben
                .filter { $0.datum == tagFestgehalten }
                .reduce(Int64(0)) { $0 + $1.betrag.cent }
            ergebnis.append(Tagessumme(tag: tagFestgehalten, summeCent: summe))
            aktuellerTag = aktuellerTag.plus(tage: 1)
        }
        return ergebnis
    }

    // MARK: - Wiederkehrend/unregelmäßig (F-19)

    /// Aufteilung der Gesamtsumme nach `Herkunft`. `wiederkehrendSummeCent + unregelmaessigSummeCent`
    /// ergibt immer `gesamtsummeCent(ausgaben)`.
    public struct HerkunftAufteilung: Equatable, Hashable, Sendable {
        public let wiederkehrendSummeCent: Int64
        public let unregelmaessigSummeCent: Int64

        public init(wiederkehrendSummeCent: Int64, unregelmaessigSummeCent: Int64) {
            self.wiederkehrendSummeCent = wiederkehrendSummeCent
            self.unregelmaessigSummeCent = unregelmaessigSummeCent
        }
    }

    public static func herkunftAufteilung(_ ausgaben: [Ausgabe]) -> HerkunftAufteilung {
        var wiederkehrend: Int64 = 0
        var unregelmaessig: Int64 = 0
        for ausgabe in ausgaben {
            switch ausgabe.herkunft {
            case .wiederkehrend: wiederkehrend += ausgabe.betrag.cent
            case .manuell: unregelmaessig += ausgabe.betrag.cent
            }
        }
        return HerkunftAufteilung(wiederkehrendSummeCent: wiederkehrend, unregelmaessigSummeCent: unregelmaessig)
    }
}
