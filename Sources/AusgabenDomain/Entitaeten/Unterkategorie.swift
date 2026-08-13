import Foundation

/// Eine Unterkategorie unterhalb genau einer Hauptkategorie (F-06, Kapitel 5).
///
/// `elternKategorieID` ist unveränderlich: Es gibt bewusst keine Methode, die sie ersetzt. Laut den
/// „Kleineren Präzisierungen" des Spezifikations-Reviews können Unterkategorien im MVP nicht in eine
/// andere Hauptkategorie verschoben werden – das ist damit nicht nur eine UI-Regel, sondern strukturell
/// in der API nicht ausdrückbar.
public struct Unterkategorie: Equatable, Hashable, Sendable {
    public let metadaten: EntitaetsMetadaten
    public let elternKategorieID: UUID
    public let name: String
    public let symbol: String?
    public let farbe: String?
    public let sortierung: Int
    public let archiviert: Bool

    /// Erzeugt eine validierte Unterkategorie. Lehnt einen leeren Namen ab. Eindeutigkeit des Namens
    /// innerhalb der Elternkategorie ist eine Bestandsprüfung über mehrere Datensätze hinweg und
    /// bleibt der Repository-Schicht vorbehalten (ab P3).
    public init(
        metadaten: EntitaetsMetadaten,
        elternKategorieID: UUID,
        name: String,
        symbol: String? = nil,
        farbe: String? = nil,
        sortierung: Int,
        archiviert: Bool = false
    ) throws(UnterkategorieFehler) {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw UnterkategorieFehler.nameLeer
        }
        self.metadaten = metadaten
        self.elternKategorieID = elternKategorieID
        self.name = name
        self.symbol = symbol
        self.farbe = farbe
        self.sortierung = sortierung
        self.archiviert = archiviert
    }

    private init(
        geprueft metadaten: EntitaetsMetadaten,
        elternKategorieID: UUID,
        name: String,
        symbol: String?,
        farbe: String?,
        sortierung: Int,
        archiviert: Bool
    ) {
        self.metadaten = metadaten
        self.elternKategorieID = elternKategorieID
        self.name = name
        self.symbol = symbol
        self.farbe = farbe
        self.sortierung = sortierung
        self.archiviert = archiviert
    }

    /// Liefert eine archivierte Kopie.
    public func archivieren() -> Unterkategorie {
        Unterkategorie(
            geprueft: metadaten,
            elternKategorieID: elternKategorieID,
            name: name,
            symbol: symbol,
            farbe: farbe,
            sortierung: sortierung,
            archiviert: true
        )
    }

    /// Liefert eine nicht mehr archivierte Kopie.
    public func entarchivieren() -> Unterkategorie {
        Unterkategorie(
            geprueft: metadaten,
            elternKategorieID: elternKategorieID,
            name: name,
            symbol: symbol,
            farbe: farbe,
            sortierung: sortierung,
            archiviert: false
        )
    }
}

extension Unterkategorie: EntitaetMitMetadaten {
    public func mitMetadaten(_ metadaten: EntitaetsMetadaten) -> Unterkategorie {
        Unterkategorie(
            geprueft: metadaten,
            elternKategorieID: elternKategorieID,
            name: name,
            symbol: symbol,
            farbe: farbe,
            sortierung: sortierung,
            archiviert: archiviert
        )
    }
}

extension Unterkategorie: Codable {
    private enum CodingKeys: String, CodingKey {
        case metadaten, elternKategorieID, name, symbol, farbe, sortierung, archiviert
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        do {
            try self.init(
                metadaten: try container.decode(EntitaetsMetadaten.self, forKey: .metadaten),
                elternKategorieID: try container.decode(UUID.self, forKey: .elternKategorieID),
                name: try container.decode(String.self, forKey: .name),
                symbol: try container.decodeIfPresent(String.self, forKey: .symbol),
                farbe: try container.decodeIfPresent(String.self, forKey: .farbe),
                sortierung: try container.decode(Int.self, forKey: .sortierung),
                archiviert: try container.decode(Bool.self, forKey: .archiviert)
            )
        } catch let fehler as UnterkategorieFehler {
            throw DecodingError.dataCorruptedError(
                forKey: .name,
                in: container,
                debugDescription: "Unterkategorie ist fachlich ungültig: \(fehler)"
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(metadaten, forKey: .metadaten)
        try container.encode(elternKategorieID, forKey: .elternKategorieID)
        try container.encode(name, forKey: .name)
        try container.encodeIfPresent(symbol, forKey: .symbol)
        try container.encodeIfPresent(farbe, forKey: .farbe)
        try container.encode(sortierung, forKey: .sortierung)
        try container.encode(archiviert, forKey: .archiviert)
    }
}

/// Fehler rund um die Erzeugung von `Unterkategorie`.
public enum UnterkategorieFehler: Error, Equatable, Sendable {
    case nameLeer
}

extension UnterkategorieFehler: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .nameLeer:
            return "Der Name der Unterkategorie darf nicht leer sein."
        }
    }
}
