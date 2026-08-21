import Foundation

/// Der Status eines materialisierten Termins einer Wiederholungsserie.
public enum WiederholungsVorkommnisStatus: Equatable, Hashable, Sendable, Codable {
    /// Eine `Ausgabe` wurde erzeugt (`ausgabeID` ist gesetzt).
    case erzeugt
    /// Der Termin wurde bewusst übersprungen (F-15) – keine `Ausgabe`, aber ein materialisierter
    /// Eintrag, damit der Termin nicht bei einem künftigen Lauf erneut als fällig erscheint.
    case uebersprungen
}

/// Ein materialisierter Termin einer `WiederholungsSerie` (ADR-005 §4.1).
///
/// Der Eindeutigkeitsschlüssel ist `(serieID, faelligkeitsdatum)` – unabhängig von der erzeugenden
/// Version (Invariante 1, K1). `erzeugendeVersionID` ist reiner Nachweis, kein Teil dieses Schlüssels.
public struct WiederholungsVorkommnis: Equatable, Hashable, Sendable {
    public let metadaten: EntitaetsMetadaten
    public let serieID: UUID
    public let faelligkeitsdatum: Kalendertag
    public let status: WiederholungsVorkommnisStatus
    /// Die Version, deren Vorlage bei der Erzeugung inhaltlich zuständig war – reiner Nachweis, geht
    /// nicht in den Eindeutigkeitsschlüssel ein (ADR-005 §4.1/K1).
    public let erzeugendeVersionID: UUID
    public let ausgabeID: UUID?
    /// `true`, wenn dieser Termin über `WiederholungsAusnahmeBearbeitung` individuell bearbeitet wurde
    /// (F-14). Vorgabewert `false`.
    public let istAusnahme: Bool

    public init(
        metadaten: EntitaetsMetadaten,
        serieID: UUID,
        faelligkeitsdatum: Kalendertag,
        status: WiederholungsVorkommnisStatus,
        erzeugendeVersionID: UUID,
        ausgabeID: UUID?,
        istAusnahme: Bool = false
    ) throws(WiederholungsVorkommnisFehler) {
        guard (status == .erzeugt) == (ausgabeID != nil) else {
            throw WiederholungsVorkommnisFehler.ausgabeBezugInkonsistent
        }
        self.metadaten = metadaten
        self.serieID = serieID
        self.faelligkeitsdatum = faelligkeitsdatum
        self.status = status
        self.erzeugendeVersionID = erzeugendeVersionID
        self.ausgabeID = ausgabeID
        self.istAusnahme = istAusnahme
    }

    /// Interner, nicht validierender Initialisierer für Wither-Methoden (analog `Ausgabe.init(geprueft:...)`).
    private init(
        geprueft metadaten: EntitaetsMetadaten,
        serieID: UUID,
        faelligkeitsdatum: Kalendertag,
        status: WiederholungsVorkommnisStatus,
        erzeugendeVersionID: UUID,
        ausgabeID: UUID?,
        istAusnahme: Bool
    ) {
        self.metadaten = metadaten
        self.serieID = serieID
        self.faelligkeitsdatum = faelligkeitsdatum
        self.status = status
        self.erzeugendeVersionID = erzeugendeVersionID
        self.ausgabeID = ausgabeID
        self.istAusnahme = istAusnahme
    }

    /// Markiert dieses Vorkommnis als Ausnahme (F-14) – reine Wither-Methode, die Verknüpfung mit der
    /// bearbeiteten Ausgabe bleibt Aufgabe von `WiederholungsAusnahmeBearbeitung`.
    public func alsAusnahmeMarkiert() -> WiederholungsVorkommnis {
        WiederholungsVorkommnis(
            geprueft: metadaten,
            serieID: serieID,
            faelligkeitsdatum: faelligkeitsdatum,
            status: status,
            erzeugendeVersionID: erzeugendeVersionID,
            ausgabeID: ausgabeID,
            istAusnahme: true
        )
    }
}

extension WiederholungsVorkommnis: EntitaetMitMetadaten {
    public func mitMetadaten(_ metadaten: EntitaetsMetadaten) -> WiederholungsVorkommnis {
        WiederholungsVorkommnis(
            geprueft: metadaten,
            serieID: serieID,
            faelligkeitsdatum: faelligkeitsdatum,
            status: status,
            erzeugendeVersionID: erzeugendeVersionID,
            ausgabeID: ausgabeID,
            istAusnahme: istAusnahme
        )
    }
}

extension WiederholungsVorkommnis: Codable {
    private enum CodingKeys: String, CodingKey {
        case metadaten, serieID, faelligkeitsdatum, status, erzeugendeVersionID, ausgabeID, istAusnahme
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        do {
            try self.init(
                metadaten: try container.decode(EntitaetsMetadaten.self, forKey: .metadaten),
                serieID: try container.decode(UUID.self, forKey: .serieID),
                faelligkeitsdatum: try container.decode(Kalendertag.self, forKey: .faelligkeitsdatum),
                status: try container.decode(WiederholungsVorkommnisStatus.self, forKey: .status),
                erzeugendeVersionID: try container.decode(UUID.self, forKey: .erzeugendeVersionID),
                ausgabeID: try container.decodeIfPresent(UUID.self, forKey: .ausgabeID),
                istAusnahme: try container.decodeIfPresent(Bool.self, forKey: .istAusnahme) ?? false
            )
        } catch let fehler as WiederholungsVorkommnisFehler {
            throw DecodingError.dataCorruptedError(
                forKey: .ausgabeID,
                in: container,
                debugDescription: "WiederholungsVorkommnis ist fachlich ungültig: \(fehler)"
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(metadaten, forKey: .metadaten)
        try container.encode(serieID, forKey: .serieID)
        try container.encode(faelligkeitsdatum, forKey: .faelligkeitsdatum)
        try container.encode(status, forKey: .status)
        try container.encode(erzeugendeVersionID, forKey: .erzeugendeVersionID)
        try container.encodeIfPresent(ausgabeID, forKey: .ausgabeID)
        try container.encode(istAusnahme, forKey: .istAusnahme)
    }
}

/// Fehler rund um `WiederholungsVorkommnis`.
public enum WiederholungsVorkommnisFehler: Error, Equatable, Sendable {
    /// `status`/`ausgabeID` widersprechen sich (siehe validierender Initialisierer).
    case ausgabeBezugInkonsistent
    /// K1-Verletzung: `(serieID, faelligkeitsdatum)` existiert bereits (Repository-Ebene).
    case terminBereitsVorhanden
}

extension WiederholungsVorkommnisFehler: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .ausgabeBezugInkonsistent:
            return "Der Status eines Vorkommnisses muss zur verknüpften Ausgabe passen."
        case .terminBereitsVorhanden:
            return "Für dieses Datum existiert bereits ein Termin dieser Serie."
        }
    }
}
