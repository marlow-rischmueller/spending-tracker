import Foundation

/// Eine Pause einer `WiederholungsSerie` (F-15, ADR-005 §4.4).
///
/// Wirkt dauerhaft historisch, erzeugt aber keine materialisierten `WiederholungsVorkommnis`-Zeilen
/// (Entscheidung 4 der P7-Akzeptanzmatrix) – ein Termin innerhalb `[von, bis]` einer beliebigen, auch
/// längst beendeten Pause wird nie erzeugt, auch nicht nach dem Fortsetzen (Invariante 8).
public struct Wiederholungspause: Equatable, Hashable, Sendable {
    public let metadaten: EntitaetsMetadaten
    public let serieID: UUID
    public let von: Kalendertag
    /// `nil` bedeutet: offen/andauernd.
    public let bis: Kalendertag?

    public init(
        metadaten: EntitaetsMetadaten,
        serieID: UUID,
        von: Kalendertag,
        bis: Kalendertag?
    ) throws(WiederholungspauseFehler) {
        if let bis, bis < von {
            throw WiederholungspauseFehler.zeitraumUngueltig
        }
        self.metadaten = metadaten
        self.serieID = serieID
        self.von = von
        self.bis = bis
    }

    /// Interner, nicht validierender Initialisierer für Wither-Methoden (analog `Ausgabe.init(geprueft:...)`).
    private init(geprueft metadaten: EntitaetsMetadaten, serieID: UUID, von: Kalendertag, bis: Kalendertag?) {
        self.metadaten = metadaten
        self.serieID = serieID
        self.von = von
        self.bis = bis
    }

    /// Beendet eine offene Pause zum gegebenen Fortsetzungsdatum: `bis` deckt bis einschließlich des
    /// Vortags von `ab` ab. Aufrufer setzen dies laut Vertrag nur für eine tatsächlich offene Pause
    /// mit `ab` nach `von` ein – die Wither-Methode selbst validiert das nicht erneut, weil der
    /// Aufrufer (Repository-/Anwendungsschicht) die fachliche Vorbedingung bereits kennt.
    public func fortgesetzt(ab: Kalendertag) -> Wiederholungspause {
        Wiederholungspause(geprueft: metadaten, serieID: serieID, von: von, bis: ab.plus(tage: -1))
    }
}

extension Wiederholungspause: EntitaetMitMetadaten {
    public func mitMetadaten(_ metadaten: EntitaetsMetadaten) -> Wiederholungspause {
        Wiederholungspause(geprueft: metadaten, serieID: serieID, von: von, bis: bis)
    }
}

extension Wiederholungspause: Codable {
    private enum CodingKeys: String, CodingKey {
        case metadaten, serieID, von, bis
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        do {
            try self.init(
                metadaten: try container.decode(EntitaetsMetadaten.self, forKey: .metadaten),
                serieID: try container.decode(UUID.self, forKey: .serieID),
                von: try container.decode(Kalendertag.self, forKey: .von),
                bis: try container.decodeIfPresent(Kalendertag.self, forKey: .bis)
            )
        } catch let fehler as WiederholungspauseFehler {
            throw DecodingError.dataCorruptedError(
                forKey: .bis,
                in: container,
                debugDescription: "Wiederholungspause ist fachlich ungültig: \(fehler)"
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(metadaten, forKey: .metadaten)
        try container.encode(serieID, forKey: .serieID)
        try container.encode(von, forKey: .von)
        try container.encodeIfPresent(bis, forKey: .bis)
    }
}

/// Fehler rund um die Erzeugung von `Wiederholungspause`.
public enum WiederholungspauseFehler: Error, Equatable, Sendable {
    case zeitraumUngueltig
}

extension WiederholungspauseFehler: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .zeitraumUngueltig:
            return "Das Ende einer Pause darf nicht vor ihrem Beginn liegen."
        }
    }
}
