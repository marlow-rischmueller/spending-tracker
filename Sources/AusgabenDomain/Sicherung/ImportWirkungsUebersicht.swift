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

/// Die Wirkung eines Imports auf die Standard-Zahlungsquelle (P9.1, E-10).
///
/// Wird **vor** der finalen Bestätigung angezeigt: E-10 verlangt ausdrücklich, dass eine durch den
/// Import verworfene Standardmarkierung ausgewiesen wird, „damit der Wechsel nicht still geschieht".
///
/// Berechnet über exakt dieselben reinen Funktionen, die der Schreibvorgang anschließend auf den
/// tatsächlich geschriebenen Zeilen anwendet (`StandardZahlungsquelle.normalisieren(_:)` bzw.
/// `.ermitteln(_:)`), angewendet auf denselben maßgeblichen Endbestand. Welche Markierungen verworfen
/// werden und welche Quelle danach wirksam ist, kann deshalb nicht auseinanderlaufen.
///
/// **Eine Einschränkung, die die Zusicherung nicht aufhebt:** Ein „beide behalten"-Duplikat erhält
/// seine endgültige UUID erst beim Schreiben. Ist ein solches Duplikat nach dem Merge die einzige
/// aktive Quelle, benennt `wirksameStandardquelleDanach` es mit korrektem Namen, aber mit einer
/// anderen Identität als die später geschriebene Zeile. Siehe
/// `ImportOrchestrierung.zahlungsquellenAufloesen(entscheidungen:heute:)`.
public struct StandardquellenWirkung: Equatable, Sendable {
    /// Quellen des Endbestands, deren persistierte Markierung die Normalisierung löscht – weil
    /// mehrere aktive Quellen sie tragen (I-5) oder weil die Quelle archiviert ist (I-6).
    public let verworfenDurchNormalisierung: [Zahlungsquelle]
    /// Eingehende, markierte Fassungen, deren „beide behalten"-Duplikat bewusst **unmarkiert**
    /// entsteht (Neuanlage-Semantik aus E-10 Regel 2, siehe
    /// `ImportKonfliktAnwendung.beideBehalten(zahlungsquelle:heute:)`). Ohne eigenen Ausweis bliebe
    /// genau diese Verwerfung still: Die Normalisierung sieht sie nicht, weil das Duplikat die
    /// Markierung gar nicht erst erhält.
    public let verworfenDurchDuplikat: [Zahlungsquelle]
    /// Die wirksame Standardquelle **nach** dem Import (`StandardZahlungsquelle.ermitteln(_:)`) –
    /// `nil`, wenn es danach keine gibt. Erst diese Angabe macht die Folge einer verworfenen
    /// Markierung für eine Person lesbar.
    public let wirksameStandardquelleDanach: Zahlungsquelle?

    public init(
        verworfenDurchNormalisierung: [Zahlungsquelle],
        verworfenDurchDuplikat: [Zahlungsquelle],
        wirksameStandardquelleDanach: Zahlungsquelle?
    ) {
        self.verworfenDurchNormalisierung = verworfenDurchNormalisierung
        self.verworfenDurchDuplikat = verworfenDurchDuplikat
        self.wirksameStandardquelleDanach = wirksameStandardquelleDanach
    }

    /// `true`, wenn der Import keine einzige Standardmarkierung verwirft – der Regelfall, in dem die
    /// Oberfläche nichts Zusätzliches anzeigen muss.
    public var ohneVerworfeneMarkierung: Bool {
        verworfenDurchNormalisierung.isEmpty && verworfenDurchDuplikat.isEmpty
    }
}

/// Modusabhängige Wirkungsübersicht vor einem Import (ADR-007 §4.6).
public enum ImportWirkungsUebersicht: Equatable, Sendable {
    case vollstaendigWiederherstellen(VollstaendigWiederherstellenUebersicht)
    case zusammenfuehren(ZusammenfuehrenUebersicht)
}
