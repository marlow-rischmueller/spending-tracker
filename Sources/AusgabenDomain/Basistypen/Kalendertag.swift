import Foundation

/// Ein lokales Kalenderdatum aus Jahr, Monat und Tag – ausdrücklich ohne Uhrzeit und ohne Zeitzone.
///
/// Warum ein eigener Typ: Sobald irgendwo im Modell ein Zeitpunkt statt eines reinen Datums entsteht,
/// kann ein Zeitzonenwechsel oder eine Sommerzeitumstellung den Tag um eins verschieben. `Kalendertag`
/// macht diesen Fehler unmöglich, weil es schlicht keine Uhrzeit gibt, die verrutschen könnte
/// (ADR-006, Abschnitt „Zeit als Abhängigkeit“).
///
/// Die reine Kalenderarithmetik (Tage/Wochen/Monate/Jahre addieren, Monatsende, Differenz) ist
/// vollständig eigenständig implementiert und verwendet dafür bewusst **nicht** `Foundation.Calendar`,
/// damit sie unter keinen Umständen von der Zeitzone des ausführenden Prozesses abhängen kann. Nur die
/// beiden mit „Grenzübergang“ gekennzeichneten Methoden berühren `Date`/`Calendar` – ausschließlich mit
/// fest verdrahteter UTC-Zeitzone, nie mit `Calendar.current`.
public struct Kalendertag: Equatable, Hashable, Sendable {
    /// Kleinstes zulässiges Jahr. Eine Begrenzung auf ein plausibles, vierstelliges Jahr verhindert
    /// sinnlose Werte (z. B. Jahr 0 oder stark negative Jahre), die für eine private Finanz-App nie
    /// vorkommen können, aber ohne Prüfung stillschweigend akzeptiert würden.
    public static let minimumJahr = 1
    /// Größtes zulässiges Jahr (vierstellig, analog ISO 8601).
    public static let maximumJahr = 9999

    /// Das Jahr, z. B. 2026.
    public let jahr: Int
    /// Der Monat, 1 (Januar) bis 12 (Dezember).
    public let monat: Int
    /// Der Tag im Monat, 1 bis zur tatsächlichen Monatslänge.
    public let tag: Int

    /// Erzeugt einen validierten Kalendertag aus Benutzereingaben oder externen Daten.
    ///
    /// Prüft Jahresbereich, Monatsbereich (1...12) und dass der Tag im gegebenen Monat/Jahr
    /// tatsächlich existiert (kein 31. Februar, kein 30. Februar, Schaltjahre werden berücksichtigt).
    public init(jahr: Int, monat: Int, tag: Int) throws(KalendertagFehler) {
        guard (Self.minimumJahr...Self.maximumJahr).contains(jahr) else {
            throw KalendertagFehler.jahrAusserhalbDesBereichs(jahr: jahr)
        }
        guard (1...12).contains(monat) else {
            throw KalendertagFehler.ungueltigerMonat(monat: monat)
        }
        let tageImMonat = Self.tageImMonat(jahr: jahr, monat: monat)
        guard (1...tageImMonat).contains(tag) else {
            throw KalendertagFehler.ungueltigerTag(tag: tag, monat: monat, jahr: jahr)
        }
        self.jahr = jahr
        self.monat = monat
        self.tag = tag
    }

    /// Interner, nicht validierender Initialisierer für Werte, deren Gültigkeit bereits durch die
    /// umgebende Kalenderarithmetik dieser Datei mathematisch feststeht (z. B. Ergebnisse von
    /// `tageImMonat`/`civilFromDays`). Vermeidet doppelte Validierung und – wichtiger – jeden
    /// Force-Unwrap oder `try!` in den Rechenoperationen unten. Bewusst nicht öffentlich: Aufrufer
    /// außerhalb dieser Datei sollen immer den validierenden Initialisierer verwenden.
    init(geprueft jahr: Int, _ monat: Int, _ tag: Int) {
        self.jahr = jahr
        self.monat = monat
        self.tag = tag
    }

    // MARK: - Vergleich

    public static func < (lhs: Kalendertag, rhs: Kalendertag) -> Bool {
        if lhs.jahr != rhs.jahr { return lhs.jahr < rhs.jahr }
        if lhs.monat != rhs.monat { return lhs.monat < rhs.monat }
        return lhs.tag < rhs.tag
    }

    // MARK: - Kalenderregeln (reine Ganzzahlarithmetik, ohne Foundation)

    /// Schaltjahresregel des gregorianischen Kalenders: durch 4 teilbar, außer durch 100 teilbar,
    /// es sei denn, auch durch 400 teilbar.
    public static func istSchaltjahr(_ jahr: Int) -> Bool {
        (jahr % 4 == 0 && jahr % 100 != 0) || jahr % 400 == 0
    }

    /// Anzahl der Tage im gegebenen Monat/Jahr, unter Berücksichtigung von Schaltjahren.
    public static func tageImMonat(jahr: Int, monat: Int) -> Int {
        switch monat {
        case 1, 3, 5, 7, 8, 10, 12: return 31
        case 4, 6, 9, 11: return 30
        case 2: return istSchaltjahr(jahr) ? 29 : 28
        default: return 30  // Kann bei validiertem Monat (1...12) nicht eintreten.
        }
    }

    /// Der letzte Kalendertag desselben Monats.
    public func letzterTagDesMonats() -> Kalendertag {
        Kalendertag(geprueft: jahr, monat, Self.tageImMonat(jahr: jahr, monat: monat))
    }

    // MARK: - Tage/Wochen addieren

    /// Addiert eine (auch negative) Anzahl von Tagen. Basiert auf einer reinen Ganzzahlumrechnung
    /// in fortlaufende Tage seit einem festen Bezugspunkt (Rata-Die-Verfahren nach Howard Hinnant,
    /// https://howardhinnant.github.io/date_algorithms.html), damit auch große Sprünge über
    /// Monats- und Jahresgrenzen ohne Schleifen und ohne Rundungsfehler funktionieren.
    public func plus(tage anzahl: Int) -> Kalendertag {
        let (j, m, t) = Self.civilFromDays(Self.daysFromCivil(jahr: jahr, monat: monat, tag: tag) + anzahl)
        return Kalendertag(geprueft: j, m, t)
    }

    /// Addiert eine Anzahl von Wochen (= Anzahl * 7 Tage).
    public func plus(wochen anzahl: Int) -> Kalendertag {
        plus(tage: anzahl * 7)
    }

    /// Differenz in Tagen zu einem Zieldatum (positiv, wenn `ziel` später liegt).
    public func differenzInTagen(zu ziel: Kalendertag) -> Int {
        Self.daysFromCivil(jahr: ziel.jahr, monat: ziel.monat, tag: ziel.tag)
            - Self.daysFromCivil(jahr: jahr, monat: monat, tag: tag)
    }

    // MARK: - Monate/Jahre addieren (Monatsende-Regel, ADR-006)

    /// Addiert eine (auch negative) Anzahl von Monaten.
    ///
    /// `anker` ist der ursprünglich gewünschte Tag-im-Monat (1...31), unabhängig vom aktuellen
    /// `tag` dieses Kalendertags. Das ist bewusst getrennt: Fällt ein Anker von z. B. 31 in einem
    /// kürzeren Monat auf dessen letzten Tag (28./29./30.), bleibt der ursprüngliche Anker 31 für
    /// die nächste Addition erhalten – würde man stattdessen den bereits geklammerten `tag` als
    /// neuen Anker verwenden, ginge der Anker nach dem ersten kurzen Monat dauerhaft verloren
    /// (Beispiel: 31.01. → 28.02. → müsste 31.03. ergeben, nicht 28.03.).
    ///
    /// Fehlt `anker`, wird `self.tag` verwendet.
    public func plus(monate anzahl: Int, anker: Int? = nil) -> Kalendertag {
        let ankerTag = anker ?? tag
        let monateGesamt = jahr * 12 + (monat - 1) + anzahl
        let neuesJahr = Self.floorDiv(monateGesamt, 12)
        let neuerMonat = Self.floorMod(monateGesamt, 12) + 1
        let maxTag = Self.tageImMonat(jahr: neuesJahr, monat: neuerMonat)
        return Kalendertag(geprueft: neuesJahr, neuerMonat, min(ankerTag, maxTag))
    }

    /// Addiert eine (auch negative) Anzahl von Jahren, bei gleichbleibendem Monat.
    ///
    /// Gleiche Monatsende-Regel wie bei `plus(monate:anker:)`, angewendet auf den Jahresanker
    /// (z. B. 29.02. eines Schaltjahres bleibt über nicht-Schaltjahre hinweg als Anker erhalten).
    public func plus(jahre anzahl: Int, anker: Int? = nil) -> Kalendertag {
        let ankerTag = anker ?? tag
        let neuesJahr = jahr + anzahl
        let maxTag = Self.tageImMonat(jahr: neuesJahr, monat: monat)
        return Kalendertag(geprueft: neuesJahr, monat, min(ankerTag, maxTag))
    }

    // MARK: - Wochentag (ISO 8601)

    /// Der Wochentag dieses Kalendertags nach ISO 8601: 1 = Montag ... 7 = Sonntag.
    ///
    /// Reine Ganzzahlarithmetik auf Basis der bereits vorhandenen fortlaufenden Rata-Die-Tageszahl
    /// (`daysFromCivil`), ohne `Foundation`/`Calendar`. Die Konvention ist mit zwei unabhängig
    /// bekannten Referenzdaten belegt (siehe `KalendertagTests`): Der 1.1.1970 (Tag 0 der
    /// Rata-Die-Zählung) war ein Donnerstag (ISO 4), der 1.1.2000 ein Samstag (ISO 6).
    public func wochentag() -> Int {
        let tageSeitEpoche = Self.daysFromCivil(jahr: jahr, monat: monat, tag: tag)
        // Tag 0 (1.1.1970) ist ISO-Wochentag 4 (Donnerstag); +3 verschiebt die Rechnung so, dass
        // der Rest modulo 7 direkt auf den Bereich 0...6 relativ zu Montag (ISO 1) fällt.
        return Self.floorMod(tageSeitEpoche + 3, 7) + 1
    }

    // MARK: - Grenzübergang: Umwandlung nach/von `Date` (UTC-Mitternacht)

    /// UTC-Kalender für die Persistenzgrenze. Bewusst fest auf UTC verdrahtet statt `Calendar.current`
    /// oder einer injizierten Zeitzone zu verwenden: Ein `Kalendertag` wird laut ADR-006 „nie mit der
    /// lokalen Zeitzone gerendert". Wird ausschließlich von `init(ausUTCDatum:)` gebraucht – der
    /// einzigen verbleibenden Stelle in diesem Typ, die `Foundation.Calendar` berührt; `alsUTCDatum()`
    /// kommt seit der reinen Rata-Die-Umrechnung ganz ohne `Calendar` aus.
    private static let utcZeitzone: TimeZone =
        TimeZone(identifier: "UTC") ?? TimeZone(secondsFromGMT: 0) ?? Calendar(identifier: .gregorian).timeZone

    private static let utcKalender: Calendar = {
        var kalender = Calendar(identifier: .gregorian)
        kalender.timeZone = utcZeitzone
        return kalender
    }()

    /// **Grenzübergang (Persistenz):** Wandelt diesen Kalendertag in ein `Date` auf UTC-Mitternacht um.
    /// Ausschließlich für die Repository-Grenze gedacht (ADR-006) – Fachlogik soll mit `Kalendertag`
    /// weiterrechnen, nicht mit `Date`.
    ///
    /// Berechnet die Sekundenzahl seit der Unix-Epoche direkt aus der bereits validierten
    /// Rata-Die-Tageszahl (`daysFromCivil`) – vollständig total, ganz ohne `Calendar`/`DateComponents`
    /// und ohne Optional-Rückfall: Für einen gültigen `Kalendertag` (Invariante durch den
    /// validierenden Initialisierer sichergestellt) entspricht jede Tageszahl exakt einem
    /// UTC-Zeitpunkt, es gibt also keinen Fehlerfall, der einen Ersatzwert nötig machen würde.
    public func alsUTCDatum() -> Date {
        let tageSeitEpoche = Self.daysFromCivil(jahr: jahr, monat: monat, tag: tag)
        return Date(timeIntervalSince1970: Double(tageSeitEpoche) * 86_400)
    }

    /// **Grenzübergang (Persistenz):** Liest ein an der UTC-Mitternacht gespeichertes `Date` zurück
    /// in einen `Kalendertag`. Gegenstück zu `alsUTCDatum()`.
    public init(ausUTCDatum datum: Date) throws(KalendertagFehler) {
        let komponenten = Self.utcKalender.dateComponents([.year, .month, .day], from: datum)
        guard let jahr = komponenten.year, let monat = komponenten.month, let tag = komponenten.day else {
            throw KalendertagFehler.datumKonnteNichtGelesenWerden
        }
        try self.init(jahr: jahr, monat: monat, tag: tag)
    }

    // MARK: - Rata-Die-Umrechnung (Howard Hinnant, "days_from_civil" / "civil_from_days")

    /// Fortlaufende Tage seit dem 1.1.1970 (kann negativ sein). Reine Ganzzahlarithmetik, funktioniert
    /// für den gesamten proleptischen gregorianischen Kalender ohne Sonderfälle an Monats- oder
    /// Jahresgrenzen.
    private static func daysFromCivil(jahr: Int, monat: Int, tag: Int) -> Int {
        let y = monat <= 2 ? jahr - 1 : jahr
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = y - era * 400
        let mp = (monat + 9) % 12
        let doy = (153 * mp + 2) / 5 + tag - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146_097 + doe - 719_468
    }

    /// Umkehrfunktion zu `daysFromCivil`. Modulintern (nicht `private`), weil `SystemUhr.heute()`
    /// (in `Uhr.swift`) sie ebenfalls braucht, um die Systemzeit total – ohne `Calendar`-Optional-
    /// Rückfall – in einen `Kalendertag` umzurechnen.
    static func civilFromDays(_ tageSeitEpoche: Int) -> (jahr: Int, monat: Int, tag: Int) {
        let z = tageSeitEpoche + 719_468
        let era = (z >= 0 ? z : z - 146_096) / 146_097
        let doe = z - era * 146_097
        let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146_096) / 365
        let y = yoe + era * 400
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
        let mp = (5 * doy + 2) / 153
        let d = doy - (153 * mp + 2) / 5 + 1
        let m = mp < 10 ? mp + 3 : mp - 9
        let jahr = m <= 2 ? y + 1 : y
        return (jahr, m, d)
    }

    /// Ganzzahlige Division, die zur negativen Unendlichkeit hin abrundet (statt wie `/` zur Null hin
    /// abzuschneiden). Wird für die Monatsaddition mit negativem Vielfachen benötigt.
    private static func floorDiv(_ a: Int, _ b: Int) -> Int {
        let quotient = a / b
        let rest = a % b
        return (rest != 0 && (rest < 0) != (b < 0)) ? quotient - 1 : quotient
    }

    /// Passender Rest zu `floorDiv`, immer im Bereich `[0, b)` für positives `b`.
    private static func floorMod(_ a: Int, _ b: Int) -> Int {
        a - floorDiv(a, b) * b
    }
}

extension Kalendertag: Comparable {}

extension Kalendertag: Codable {
    private enum CodingKeys: String, CodingKey {
        case jahr, monat, tag
    }

    /// Validiert auch beim Dekodieren (z. B. aus einem JSON-Import), damit ein manipulierter oder
    /// fehlerhafter externer Datensatz keinen ungültigen Kalendertag ins Modell einschleusen kann.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let jahr = try container.decode(Int.self, forKey: .jahr)
        let monat = try container.decode(Int.self, forKey: .monat)
        let tag = try container.decode(Int.self, forKey: .tag)
        do {
            try self.init(jahr: jahr, monat: monat, tag: tag)
        } catch {
            throw DecodingError.dataCorruptedError(
                forKey: .tag,
                in: container,
                debugDescription: "Kalendertag ist fachlich ungültig."
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(jahr, forKey: .jahr)
        try container.encode(monat, forKey: .monat)
        try container.encode(tag, forKey: .tag)
    }
}

/// Fehler rund um die Erzeugung und Umwandlung von `Kalendertag`.
public enum KalendertagFehler: Error, Equatable, Sendable {
    case jahrAusserhalbDesBereichs(jahr: Int)
    case ungueltigerMonat(monat: Int)
    case ungueltigerTag(tag: Int, monat: Int, jahr: Int)
    case datumKonnteNichtGelesenWerden
}

extension KalendertagFehler: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .jahrAusserhalbDesBereichs:
            let bereich = "\(Kalendertag.minimumJahr)–\(Kalendertag.maximumJahr)"
            return "Das Jahr liegt außerhalb des unterstützten Bereichs \(bereich)."
        case .ungueltigerMonat:
            return "Der Monat muss zwischen 1 und 12 liegen."
        case .ungueltigerTag(_, let monat, let jahr):
            let maxTag = Kalendertag.tageImMonat(jahr: jahr, monat: monat)
            return "Der Tag muss zwischen 1 und \(maxTag) liegen."
        case .datumKonnteNichtGelesenWerden:
            return "Das gespeicherte Datum konnte nicht gelesen werden."
        }
    }
}
