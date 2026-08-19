import Foundation

/// Anzahl an Datensätzen je Entitätstyp (P6).
public struct AnzahlJeTyp: Equatable, Sendable {
    public let kategorien: Int
    public let unterkategorien: Int
    public let haendler: Int
    public let zahlungsquellen: Int
    public let ausgaben: Int
    public let ausgabenGrabsteine: Int

    public init(
        kategorien: Int,
        unterkategorien: Int,
        haendler: Int,
        zahlungsquellen: Int,
        ausgaben: Int,
        ausgabenGrabsteine: Int
    ) {
        self.kategorien = kategorien
        self.unterkategorien = unterkategorien
        self.haendler = haendler
        self.zahlungsquellen = zahlungsquellen
        self.ausgaben = ausgaben
        self.ausgabenGrabsteine = ausgabenGrabsteine
    }
}

/// Wirkungsübersicht für den Modus „vollständig wiederherstellen" (ADR-007 §4.6): reine
/// Ersetzungs-Erklärung, **keine** Konfliktangabe – der Modus vergleicht keine Fassungen.
public struct VollstaendigWiederherstellenUebersicht: Equatable, Sendable {
    public let anzahlAktuellJeTyp: AnzahlJeTyp
    public let anzahlInDateiJeTyp: AnzahlJeTyp
    public let erstelltAmDerDatei: Kalendertag
    public let formatVersionDerDatei: Int

    public init(
        anzahlAktuellJeTyp: AnzahlJeTyp,
        anzahlInDateiJeTyp: AnzahlJeTyp,
        erstelltAmDerDatei: Kalendertag,
        formatVersionDerDatei: Int
    ) {
        self.anzahlAktuellJeTyp = anzahlAktuellJeTyp
        self.anzahlInDateiJeTyp = anzahlInDateiJeTyp
        self.erstelltAmDerDatei = erstelltAmDerDatei
        self.formatVersionDerDatei = formatVersionDerDatei
    }
}

/// Wirkungsübersicht für einen einzelnen Entitätstyp im Modus „zusammenführen".
public struct TypUebersicht<F: Aenderungsfassung>: Equatable, Sendable {
    public let neu: Int
    public let aktualisiert: Int
    public let unveraendert: Int
    public let konflikte: [Konflikt<F>]

    public init(neu: Int, aktualisiert: Int, unveraendert: Int, konflikte: [Konflikt<F>]) {
        self.neu = neu
        self.aktualisiert = aktualisiert
        self.unveraendert = unveraendert
        self.konflikte = konflikte
    }
}

/// Wirkungsübersicht für den Modus „zusammenführen" (ADR-007 §4.6): je Typ (inklusive
/// Ausgaben-Grabsteine, zusammengefasst in `ausgaben: TypUebersicht<AusgabeFassung>`) die Zählung
/// neu/aktualisiert/unverändert sowie die Liste der Konflikte.
public struct ZusammenfuehrenUebersicht: Equatable, Sendable {
    public let kategorien: TypUebersicht<Kategorie>
    public let unterkategorien: TypUebersicht<Unterkategorie>
    public let haendler: TypUebersicht<Haendler>
    public let zahlungsquellen: TypUebersicht<Zahlungsquelle>
    public let ausgaben: TypUebersicht<AusgabeFassung>

    public init(
        kategorien: TypUebersicht<Kategorie>,
        unterkategorien: TypUebersicht<Unterkategorie>,
        haendler: TypUebersicht<Haendler>,
        zahlungsquellen: TypUebersicht<Zahlungsquelle>,
        ausgaben: TypUebersicht<AusgabeFassung>
    ) {
        self.kategorien = kategorien
        self.unterkategorien = unterkategorien
        self.haendler = haendler
        self.zahlungsquellen = zahlungsquellen
        self.ausgaben = ausgaben
    }

    /// Alle Konflikte über alle fünf Typen hinweg, für eine typunabhängige „ist noch etwas offen?"-
    /// Prüfung in der Oberfläche (z. B. „Fortfahren" sperren, solange nicht jeder Konflikt entschieden
    /// ist).
    public var anzahlKonflikteGesamt: Int {
        kategorien.konflikte.count + unterkategorien.konflikte.count + haendler.konflikte.count
            + zahlungsquellen.konflikte.count + ausgaben.konflikte.count
    }
}

/// Modusabhängige Wirkungsübersicht vor einem Import (ADR-007 §4.6).
public enum ImportWirkungsUebersicht: Equatable, Sendable {
    case vollstaendigWiederherstellen(VollstaendigWiederherstellenUebersicht)
    case zusammenfuehren(ZusammenfuehrenUebersicht)
}
