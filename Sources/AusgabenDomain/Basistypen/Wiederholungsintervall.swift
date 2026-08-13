import Foundation

/// Die Zeiteinheit eines Wiederholungsintervalls. „Vierteljährlich“ ist bewusst keine eigene
/// Einheit, sondern die Oberflächenabkürzung für `.monate` mit Vielfachem 3 (F-11).
public enum Wiederholungseinheit: Equatable, Hashable, Sendable, Codable {
    case tage
    case wochen
    case monate
    case jahre
}

/// Der Terminanker einer Wiederholung – trägt je Einheit genau so viel Information, wie zur
/// eindeutigen Bestimmung eines Termins nötig ist (ADR-005, Abschnitt „Umfang des Terminankers je
/// Einheit"):
///
/// | Einheit | Anker |
/// |---|---|
/// | Tage | keiner |
/// | Wochen | Wochentag |
/// | Monate | Tag im Monat (1...31) |
/// | Jahre | Monat **und** Tag im Monat |
///
/// Als Enum mit je einem Case pro Einheit lässt sich eine falsche Kombination (z. B. ein
/// Monatsanker, der einem Jahresintervall untergeschoben wird) nicht mehr unbemerkt im Typ selbst
/// verstecken – anders als bei einem einzelnen `tag`-Feld, das für Monate und Jahre gleichermaßen
/// (und damit für Jahre unvollständig) benutzt worden wäre. Für tagesbasierte Intervalle gibt es
/// keinen Case: Dort bestimmt allein das Referenzdatum den nächsten Termin, ein Anker ist
/// bedeutungslos.
///
/// Fällt ein Monats- oder Jahresanker in einem kürzeren Monat auf einen nicht vorhandenen Tag, wird
/// nach der Monatsende-Regel (ADR-006, ADR-005 §4.3) der letzte Kalendertag des betroffenen Monats
/// verwendet, ohne dass sich der Anker selbst ändert.
public enum Terminanker: Equatable, Hashable, Sendable {
    /// Wochentag-Anker für wochenbasierte Wiederholungen, nach ISO 8601: 1 = Montag ... 7 = Sonntag
    /// (siehe `Kalendertag.wochentag()`).
    case wochentag(Int)
    /// Tag-im-Monat-Anker (1...31) für monatsbasierte Wiederholungen.
    case tagImMonat(Int)
    /// Monat (1...12) und Tag im Monat (1...31) für jahresbasierte Wiederholungen. Der Tag gilt im
    /// jeweiligen Zieljahr entweder direkt oder – bei Monatsende-Fällen wie dem 29. Februar – nach
    /// der Monatsende-Regel.
    case monatUndTag(monat: Int, tag: Int)

    /// Validierender Initialisierer für einen Wochentag-Anker.
    public init(wochentag: Int) throws(TerminankerFehler) {
        guard (1...7).contains(wochentag) else {
            throw TerminankerFehler.ungueltigerWochentag(wochentag: wochentag)
        }
        self = .wochentag(wochentag)
    }

    /// Validierender Initialisierer für einen Tag-im-Monat-Anker.
    public init(tagImMonat tag: Int) throws(TerminankerFehler) {
        guard (1...31).contains(tag) else {
            throw TerminankerFehler.ungueltigerTag(tag: tag)
        }
        self = .tagImMonat(tag)
    }

    /// Validierender Initialisierer für einen Monat-und-Tag-Anker.
    public init(monat: Int, tag: Int) throws(TerminankerFehler) {
        guard (1...12).contains(monat) else {
            throw TerminankerFehler.ungueltigerMonat(monat: monat)
        }
        guard (1...31).contains(tag) else {
            throw TerminankerFehler.ungueltigerTag(tag: tag)
        }
        self = .monatUndTag(monat: monat, tag: tag)
    }
}

/// Ein Wiederholungsintervall aus Einheit und positivem Vielfachen (F-11).
///
/// Kennt ausschließlich Kalenderarithmetik – nichts über Serien, Regelversionen, Vorkommnisse,
/// Pausen oder Kündigungen (das ist Aufgabe der Erzeugungslogik in einem späteren Paket).
public struct Wiederholungsintervall: Equatable, Hashable, Sendable, Codable {
    public let einheit: Wiederholungseinheit
    /// Das Vielfache der Einheit, mindestens 1 (z. B. „alle 3 Tage“).
    public let vielfaches: Int

    public init(einheit: Wiederholungseinheit, vielfaches: Int) throws(WiederholungsintervallFehler) {
        guard vielfaches >= 1 else {
            throw WiederholungsintervallFehler.vielfachesNichtPositiv(vielfaches: vielfaches)
        }
        self.einheit = einheit
        self.vielfaches = vielfaches
    }

    /// Der nächste Termin **nach** (nicht: auf oder nach) dem gegebenen Referenzdatum – ein Schritt
    /// des Intervalls von der Referenz aus.
    ///
    /// Für `.monate`/`.jahre` bleibt der übergebene `anker` über beliebig viele aufeinanderfolgende
    /// Aufrufe stabil, solange der Aufrufer ihn jedes Mal erneut mitgibt (siehe `Kalendertag.plus`);
    /// fehlt er (oder passt der Case nicht zur Einheit), wird ersatzweise der Tag des
    /// Referenzdatums verwendet. Für `.wochen` spielt der Anker hier keine Rolle: Ein Wochenschritt
    /// behält automatisch denselben Wochentag wie die Referenz bei; der Wochentag-Anker wirkt sich
    /// nur auf die Suche nach dem allerersten Termin in `ersterTermin` aus, nicht auf die
    /// Fortschreibung von einem bereits gültigen Referenzdatum.
    public func naechsterTermin(nach referenz: Kalendertag, anker: Terminanker? = nil) -> Kalendertag {
        switch einheit {
        case .tage:
            return referenz.plus(tage: vielfaches)
        case .wochen:
            return referenz.plus(wochen: vielfaches)
        case .monate:
            let ankerTag = Self.tagImMonat(aus: anker) ?? referenz.tag
            return referenz.plus(monate: vielfaches, anker: ankerTag)
        case .jahre:
            let ankerTag = Self.tagAusMonatUndTag(aus: anker) ?? referenz.tag
            return referenz.plus(jahre: vielfaches, anker: ankerTag)
        }
    }

    /// Der früheste Termin dieses Zeitplans, der **auf oder nach** dem gegebenen Stichtag liegt
    /// (ADR-005, §4.3.1). Berechnet ausschließlich aus Intervall und Anker – unabhängig von einer
    /// etwaigen früheren Kadenz. Ist der Stichtag selbst bereits ein gültiger Termin, ist er das
    /// Ergebnis.
    ///
    /// Für `.tage` gibt es ohne Terminanker keinen einschränkenden Bezugspunkt außer dem Stichtag
    /// selbst: Der Stichtag ist damit immer der erste Termin des neu gestarteten Zeitplans.
    ///
    /// Für `.wochen` bestimmt der Wochentag-Anker (standardmäßig der Wochentag des Stichtags selbst)
    /// den gesuchten Wochentag; das Ergebnis ist der früheste Tag auf oder nach dem Stichtag mit
    /// diesem Wochentag.
    ///
    /// Für `.monate`/`.jahre` wird der Anker – standardmäßig aus dem Stichtag selbst abgeleitet – so
    /// oft um ein Intervall vorwärtsgesetzt, bis das Ergebnis nicht mehr vor dem Stichtag liegt. Für
    /// `.jahre` kommt der Kandidatenmonat dabei aus dem Anker selbst (`Terminanker.monatUndTag`),
    /// nicht aus dem Monat des Stichtags: Ein Jahresanker kann damit eine über Jahre hinweg stabile
    /// Monat-und-Tag-Kombination ausdrücken (z. B. „jedes Jahr am 15. Januar“), unabhängig davon, in
    /// welchem Monat der Stichtag selbst liegt.
    public func ersterTermin(aufOderNach stichtag: Kalendertag, anker: Terminanker? = nil) -> Kalendertag {
        switch einheit {
        case .tage:
            return stichtag

        case .wochen:
            let zielWochentag = Self.wochentag(aus: anker) ?? stichtag.wochentag()
            let tageBisZielwochentag = Self.floorMod(zielWochentag - stichtag.wochentag(), 7)
            return stichtag.plus(tage: tageBisZielwochentag)

        case .monate:
            let ankerTag = Self.tagImMonat(aus: anker) ?? stichtag.tag
            let maxTagImStartmonat = Kalendertag.tageImMonat(jahr: stichtag.jahr, monat: stichtag.monat)
            var kandidat = Kalendertag(geprueft: stichtag.jahr, stichtag.monat, min(ankerTag, maxTagImStartmonat))
            while kandidat < stichtag {
                kandidat = kandidat.plus(monate: vielfaches, anker: ankerTag)
            }
            return kandidat

        case .jahre:
            let (ankerMonat, ankerTag) = Self.monatUndTag(aus: anker) ?? (monat: stichtag.monat, tag: stichtag.tag)
            let maxTagImAnkermonat = Kalendertag.tageImMonat(jahr: stichtag.jahr, monat: ankerMonat)
            var kandidat = Kalendertag(geprueft: stichtag.jahr, ankerMonat, min(ankerTag, maxTagImAnkermonat))
            while kandidat < stichtag {
                kandidat = kandidat.plus(jahre: vielfaches, anker: ankerTag)
            }
            return kandidat
        }
    }

    // MARK: - Anker-Extraktion

    /// Liefert den Wochentag eines `.wochentag`-Ankers, oder `nil`, wenn kein Anker übergeben wurde
    /// oder der Case nicht zur Einheit passt (Aufrufer-Fehler – wird wie „kein Anker“ behandelt,
    /// analog zum bisherigen Verhalten bei fehlendem Anker).
    private static func wochentag(aus anker: Terminanker?) -> Int? {
        guard case .wochentag(let wert) = anker else { return nil }
        return wert
    }

    /// Liefert den Tag eines `.tagImMonat`-Ankers, oder `nil` (siehe `wochentag(aus:)`).
    private static func tagImMonat(aus anker: Terminanker?) -> Int? {
        guard case .tagImMonat(let wert) = anker else { return nil }
        return wert
    }

    /// Liefert Monat und Tag eines `.monatUndTag`-Ankers, oder `nil` (siehe `wochentag(aus:)`).
    private static func monatUndTag(aus anker: Terminanker?) -> (monat: Int, tag: Int)? {
        guard case .monatUndTag(let monat, let tag) = anker else { return nil }
        return (monat, tag)
    }

    /// Nur der Tag eines `.monatUndTag`-Ankers, für `naechsterTermin(nach:anker:)` bei `.jahre`: Dort
    /// bestimmt der Monat der (bereits konsistenten) Referenz den Zielmonat, nur der Tag wird für die
    /// Monatsende-Regel gebraucht.
    private static func tagAusMonatUndTag(aus anker: Terminanker?) -> Int? {
        monatUndTag(aus: anker)?.tag
    }

    /// Ganzzahlige Modulo-Operation, die – anders als der eingebaute `%`-Operator bei negativem
    /// Operanden – immer ein Ergebnis im Bereich `[0, b)` liefert. Wird für die Wochentagssuche in
    /// `ersterTermin` gebraucht (Differenz zweier Wochentage kann negativ werden).
    private static func floorMod(_ a: Int, _ b: Int) -> Int {
        let rest = a % b
        return rest < 0 ? rest + b : rest
    }
}

/// Fehler rund um die Erzeugung von `Terminanker`.
public enum TerminankerFehler: Error, Equatable, Sendable {
    case ungueltigerWochentag(wochentag: Int)
    case ungueltigerTag(tag: Int)
    case ungueltigerMonat(monat: Int)
}

extension TerminankerFehler: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .ungueltigerWochentag:
            return "Der Wochentag-Anker muss zwischen 1 (Montag) und 7 (Sonntag) liegen."
        case .ungueltigerTag:
            return "Der Terminanker muss einen Tag zwischen 1 und 31 verwenden."
        case .ungueltigerMonat:
            return "Der Terminanker muss einen Monat zwischen 1 und 12 verwenden."
        }
    }
}

/// Fehler rund um die Erzeugung von `Wiederholungsintervall`.
public enum WiederholungsintervallFehler: Error, Equatable, Sendable {
    case vielfachesNichtPositiv(vielfaches: Int)
}

extension WiederholungsintervallFehler: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .vielfachesNichtPositiv:
            return "Das Vielfache eines Wiederholungsintervalls muss mindestens 1 sein."
        }
    }
}

// MARK: - Codable

extension Terminanker: Codable {
    private enum CodingKeys: String, CodingKey {
        case typ, wochentag, monat, tag
    }

    private enum Typ: String, Codable {
        case wochentag, tagImMonat, monatUndTag
    }

    /// Validiert auch beim Dekodieren, damit ein manipulierter oder fehlerhafter externer Datensatz
    /// keinen fachlich ungültigen Terminanker ins Modell einschleusen kann (analog zu
    /// `Kalendertag`/`Geldbetrag`).
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let typ = try container.decode(Typ.self, forKey: .typ)
        do {
            switch typ {
            case .wochentag:
                let wert = try container.decode(Int.self, forKey: .wochentag)
                try self.init(wochentag: wert)
            case .tagImMonat:
                let wert = try container.decode(Int.self, forKey: .tag)
                try self.init(tagImMonat: wert)
            case .monatUndTag:
                let monat = try container.decode(Int.self, forKey: .monat)
                let tag = try container.decode(Int.self, forKey: .tag)
                try self.init(monat: monat, tag: tag)
            }
        } catch let fehler as TerminankerFehler {
            throw DecodingError.dataCorruptedError(
                forKey: .tag,
                in: container,
                debugDescription: "Terminanker ist fachlich ungültig: \(fehler)"
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .wochentag(let wert):
            try container.encode(Typ.wochentag, forKey: .typ)
            try container.encode(wert, forKey: .wochentag)
        case .tagImMonat(let wert):
            try container.encode(Typ.tagImMonat, forKey: .typ)
            try container.encode(wert, forKey: .tag)
        case .monatUndTag(let monat, let tag):
            try container.encode(Typ.monatUndTag, forKey: .typ)
            try container.encode(monat, forKey: .monat)
            try container.encode(tag, forKey: .tag)
        }
    }
}
