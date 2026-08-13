import Foundation

/// Eine rein organisatorische Zahlungsquelle – Name und optionales Symbol, keine Salden, IBANs oder
/// Kartendaten (F-08).
public struct Zahlungsquelle: Equatable, Hashable, Sendable {
    public let metadaten: EntitaetsMetadaten
    public let name: String
    public let symbol: String?
    public let sortierung: Int
    public let archiviert: Bool

    public init(
        metadaten: EntitaetsMetadaten,
        name: String,
        symbol: String? = nil,
        sortierung: Int,
        archiviert: Bool = false
    ) throws(ZahlungsquelleFehler) {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ZahlungsquelleFehler.nameLeer
        }
        self.metadaten = metadaten
        self.name = name
        self.symbol = symbol
        self.sortierung = sortierung
        self.archiviert = archiviert
    }

    private init(
        geprueft metadaten: EntitaetsMetadaten,
        name: String,
        symbol: String?,
        sortierung: Int,
        archiviert: Bool
    ) {
        self.metadaten = metadaten
        self.name = name
        self.symbol = symbol
        self.sortierung = sortierung
        self.archiviert = archiviert
    }

    /// Liefert eine archivierte Kopie.
    public func archivieren() -> Zahlungsquelle {
        Zahlungsquelle(geprueft: metadaten, name: name, symbol: symbol, sortierung: sortierung, archiviert: true)
    }

    /// Liefert eine nicht mehr archivierte Kopie.
    public func entarchivieren() -> Zahlungsquelle {
        Zahlungsquelle(geprueft: metadaten, name: name, symbol: symbol, sortierung: sortierung, archiviert: false)
    }
}

extension Zahlungsquelle: EntitaetMitMetadaten {
    public func mitMetadaten(_ metadaten: EntitaetsMetadaten) -> Zahlungsquelle {
        Zahlungsquelle(geprueft: metadaten, name: name, symbol: symbol, sortierung: sortierung, archiviert: archiviert)
    }
}

extension Zahlungsquelle: Codable {
    private enum CodingKeys: String, CodingKey {
        case metadaten, name, symbol, sortierung, archiviert
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        do {
            try self.init(
                metadaten: try container.decode(EntitaetsMetadaten.self, forKey: .metadaten),
                name: try container.decode(String.self, forKey: .name),
                symbol: try container.decodeIfPresent(String.self, forKey: .symbol),
                sortierung: try container.decode(Int.self, forKey: .sortierung),
                archiviert: try container.decode(Bool.self, forKey: .archiviert)
            )
        } catch let fehler as ZahlungsquelleFehler {
            throw DecodingError.dataCorruptedError(
                forKey: .name,
                in: container,
                debugDescription: "Zahlungsquelle ist fachlich ungültig: \(fehler)"
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(metadaten, forKey: .metadaten)
        try container.encode(name, forKey: .name)
        try container.encodeIfPresent(symbol, forKey: .symbol)
        try container.encode(sortierung, forKey: .sortierung)
        try container.encode(archiviert, forKey: .archiviert)
    }
}

/// Fehler rund um die Erzeugung von `Zahlungsquelle`.
public enum ZahlungsquelleFehler: Error, Equatable, Sendable {
    case nameLeer
}

extension ZahlungsquelleFehler: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .nameLeer:
            return "Der Name der Zahlungsquelle darf nicht leer sein."
        }
    }
}
