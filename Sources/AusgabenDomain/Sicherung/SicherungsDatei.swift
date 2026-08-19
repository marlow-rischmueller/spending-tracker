import Foundation

/// Der vollständige Inhalt eines JSON-Exports/einer Sicherung (F-21, F-22, ADR-007 §4.1).
///
/// Enthält **alle** sechs Entitäts-/Grabsteinbestände vollständig – inklusive archivierter
/// Stammdaten, Papierkorb-Ausgaben und Ausgaben-Grabsteine (ADR-007 §4.1: „Ein Import in eine leere
/// Installation muss den Zustand exakt rekonstruieren").
public struct SicherungsDatei: Equatable, Sendable {
    /// Die aktuell von dieser App erzeugte und unterstützte Formatversion.
    public static let aktuelleFormatVersion = 1

    // MARK: Kopf

    public let formatVersion: Int
    public let erstelltAm: Kalendertag
    public let appVersion: String
    /// Rein informativ (Invariante 4/14) – wird von keinem Import gelesen, um Entscheidungen zu
    /// treffen, sondern ausschließlich zu Diagnosezwecken mitgeführt.
    public let geraeteID: UUID

    // MARK: Inhalt

    public let kategorien: [Kategorie]
    public let unterkategorien: [Unterkategorie]
    public let haendler: [Haendler]
    public let zahlungsquellen: [Zahlungsquelle]
    /// Inklusive Papierkorb-Einträgen (`geloeschtAm != nil`).
    public let ausgaben: [Ausgabe]
    public let ausgabenGrabsteine: [Grabstein]

    public init(
        formatVersion: Int = SicherungsDatei.aktuelleFormatVersion,
        erstelltAm: Kalendertag,
        appVersion: String,
        geraeteID: UUID,
        kategorien: [Kategorie],
        unterkategorien: [Unterkategorie],
        haendler: [Haendler],
        zahlungsquellen: [Zahlungsquelle],
        ausgaben: [Ausgabe],
        ausgabenGrabsteine: [Grabstein]
    ) {
        self.formatVersion = formatVersion
        self.erstelltAm = erstelltAm
        self.appVersion = appVersion
        self.geraeteID = geraeteID
        self.kategorien = kategorien
        self.unterkategorien = unterkategorien
        self.haendler = haendler
        self.zahlungsquellen = zahlungsquellen
        self.ausgaben = ausgaben
        self.ausgabenGrabsteine = ausgabenGrabsteine
    }

    /// Die höchste Änderungskennungs-Revision über alle sechs Listen, oder `0` bei einer leeren
    /// Datei. Grundlage für die `lokalerZaehler`-Anhebung nach jedem Import (Invariante 4, ADR-009
    /// §4.4) – auch nach „vollständig wiederherstellen", das keinen Merge-Vergleich durchläuft.
    public func hoechsteRevision() -> Int64 {
        let alleRevisionen =
            kategorien.map { $0.metadaten.aenderungskennung.revision }
            + unterkategorien.map { $0.metadaten.aenderungskennung.revision }
            + haendler.map { $0.metadaten.aenderungskennung.revision }
            + zahlungsquellen.map { $0.metadaten.aenderungskennung.revision }
            + ausgaben.map { $0.metadaten.aenderungskennung.revision }
            + ausgabenGrabsteine.map { $0.aenderungskennung.revision }
        return alleRevisionen.max() ?? 0
    }
}

extension SicherungsDatei: Codable {
    private enum CodingKeys: String, CodingKey {
        case formatVersion, erstelltAm, appVersion, geraeteID, kategorien, unterkategorien, haendler,
            zahlungsquellen, ausgaben, ausgabenGrabsteine
    }

    /// Liest `formatVersion` als **erstes** Feld und lehnt eine unbekannte (neuere) Version sofort ab
    /// (Invariante 10: „vor jeder anderen Verarbeitung") – noch bevor die sechs potenziell großen
    /// Listen überhaupt dekodiert werden. Ohne diese Reihenfolge könnte eine strukturell abweichende
    /// künftige Formatversion einen verwirrenden „Schlüssel fehlt"-Fehler statt der klaren, deutschen
    /// Formatversions-Meldung erzeugen.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let formatVersion = try container.decode(Int.self, forKey: .formatVersion)
        guard formatVersion <= Self.aktuelleFormatVersion else {
            throw DecodingError.dataCorruptedError(
                forKey: .formatVersion,
                in: container,
                debugDescription:
                    "Unbekannte Formatversion \(formatVersion); unterstützt wird bis \(Self.aktuelleFormatVersion)."
            )
        }
        self.formatVersion = formatVersion
        self.erstelltAm = try container.decode(Kalendertag.self, forKey: .erstelltAm)
        self.appVersion = try container.decode(String.self, forKey: .appVersion)
        self.geraeteID = try container.decode(UUID.self, forKey: .geraeteID)
        self.kategorien = try container.decode([Kategorie].self, forKey: .kategorien)
        self.unterkategorien = try container.decode([Unterkategorie].self, forKey: .unterkategorien)
        self.haendler = try container.decode([Haendler].self, forKey: .haendler)
        self.zahlungsquellen = try container.decode([Zahlungsquelle].self, forKey: .zahlungsquellen)
        self.ausgaben = try container.decode([Ausgabe].self, forKey: .ausgaben)
        self.ausgabenGrabsteine = try container.decode([Grabstein].self, forKey: .ausgabenGrabsteine)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(formatVersion, forKey: .formatVersion)
        try container.encode(erstelltAm, forKey: .erstelltAm)
        try container.encode(appVersion, forKey: .appVersion)
        try container.encode(geraeteID, forKey: .geraeteID)
        try container.encode(kategorien, forKey: .kategorien)
        try container.encode(unterkategorien, forKey: .unterkategorien)
        try container.encode(haendler, forKey: .haendler)
        try container.encode(zahlungsquellen, forKey: .zahlungsquellen)
        try container.encode(ausgaben, forKey: .ausgaben)
        try container.encode(ausgabenGrabsteine, forKey: .ausgabenGrabsteine)
    }
}
