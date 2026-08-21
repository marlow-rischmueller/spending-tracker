import Foundation

/// Eine versionierte Zeitplan-/Inhaltsregel einer `WiederholungsSerie` (F-11 bis F-13, ADR-005 §4.2).
///
/// Aufeinanderfolgende Versionen einer Serie überlappen sich nie und lassen keine Lücke (Invariante
/// 6 der P7-Akzeptanzmatrix): `vorgänger.wirksamBis == nachfolger.wirksamAb.plus(tage: -1)`. Genau
/// eine Version je Serie hat `wirksamBis == nil` (die aktuell offene Version) – das Durchsetzen dieser
/// Kette ist Aufgabe von `WiederholungsRegelAnlage`/`WiederholungsRegelAenderung`, nicht dieses Typs.
public struct WiederholungsRegelVersion: Equatable, Hashable, Sendable {
    public let metadaten: EntitaetsMetadaten
    public let serieID: UUID
    public let wirksamAb: Kalendertag
    /// `nil` bedeutet: aktuell offene Version (ADR-005 §4.4).
    public let wirksamBis: Kalendertag?
    public let intervall: Wiederholungsintervall
    /// `nil` ist nur bei `intervall.einheit == .tage` gültig (ADR-005, Terminanker-Tabelle).
    public let anker: Terminanker?
    public let vorlage: WiederholungsVorlage

    public init(
        metadaten: EntitaetsMetadaten,
        serieID: UUID,
        wirksamAb: Kalendertag,
        wirksamBis: Kalendertag?,
        intervall: Wiederholungsintervall,
        anker: Terminanker?,
        vorlage: WiederholungsVorlage
    ) throws(WiederholungsRegelVersionFehler) {
        if let wirksamBis, wirksamBis < wirksamAb {
            throw WiederholungsRegelVersionFehler.zeitraumUngueltig
        }
        guard Self.ankerPasstZurEinheit(anker: anker, einheit: intervall.einheit) else {
            throw WiederholungsRegelVersionFehler.ankerPasstNichtZurEinheit
        }
        self.metadaten = metadaten
        self.serieID = serieID
        self.wirksamAb = wirksamAb
        self.wirksamBis = wirksamBis
        self.intervall = intervall
        self.anker = anker
        self.vorlage = vorlage
    }

    /// Interner, nicht validierender Initialisierer für Wither-Methoden, bei denen die Invariante
    /// bereits durch die Konstruktion feststeht (analog `Ausgabe.init(geprueft:...)`).
    private init(
        geprueft metadaten: EntitaetsMetadaten,
        serieID: UUID,
        wirksamAb: Kalendertag,
        wirksamBis: Kalendertag?,
        intervall: Wiederholungsintervall,
        anker: Terminanker?,
        vorlage: WiederholungsVorlage
    ) {
        self.metadaten = metadaten
        self.serieID = serieID
        self.wirksamAb = wirksamAb
        self.wirksamBis = wirksamBis
        self.intervall = intervall
        self.anker = anker
        self.vorlage = vorlage
    }

    private static func ankerPasstZurEinheit(anker: Terminanker?, einheit: Wiederholungseinheit) -> Bool {
        switch einheit {
        case .tage:
            return anker == nil
        case .wochen:
            if case .wochentag = anker { return true }
            return false
        case .monate:
            if case .tagImMonat = anker { return true }
            return false
        case .jahre:
            if case .monatUndTag = anker { return true }
            return false
        }
    }
}

extension WiederholungsRegelVersion: EntitaetMitMetadaten {
    public func mitMetadaten(_ metadaten: EntitaetsMetadaten) -> WiederholungsRegelVersion {
        WiederholungsRegelVersion(
            geprueft: metadaten,
            serieID: serieID,
            wirksamAb: wirksamAb,
            wirksamBis: wirksamBis,
            intervall: intervall,
            anker: anker,
            vorlage: vorlage
        )
    }
}

extension WiederholungsRegelVersion: Codable {
    private enum CodingKeys: String, CodingKey {
        case metadaten, serieID, wirksamAb, wirksamBis, intervall, anker, vorlage
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        do {
            try self.init(
                metadaten: try container.decode(EntitaetsMetadaten.self, forKey: .metadaten),
                serieID: try container.decode(UUID.self, forKey: .serieID),
                wirksamAb: try container.decode(Kalendertag.self, forKey: .wirksamAb),
                wirksamBis: try container.decodeIfPresent(Kalendertag.self, forKey: .wirksamBis),
                intervall: try container.decode(Wiederholungsintervall.self, forKey: .intervall),
                anker: try container.decodeIfPresent(Terminanker.self, forKey: .anker),
                vorlage: try container.decode(WiederholungsVorlage.self, forKey: .vorlage)
            )
        } catch let fehler as WiederholungsRegelVersionFehler {
            throw DecodingError.dataCorruptedError(
                forKey: .wirksamBis,
                in: container,
                debugDescription: "WiederholungsRegelVersion ist fachlich ungültig: \(fehler)"
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(metadaten, forKey: .metadaten)
        try container.encode(serieID, forKey: .serieID)
        try container.encode(wirksamAb, forKey: .wirksamAb)
        try container.encodeIfPresent(wirksamBis, forKey: .wirksamBis)
        try container.encode(intervall, forKey: .intervall)
        try container.encodeIfPresent(anker, forKey: .anker)
        try container.encode(vorlage, forKey: .vorlage)
    }
}

/// Fehler rund um die Erzeugung von `WiederholungsRegelVersion`.
public enum WiederholungsRegelVersionFehler: Error, Equatable, Sendable {
    case zeitraumUngueltig
    case ankerPasstNichtZurEinheit
}

extension WiederholungsRegelVersionFehler: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .zeitraumUngueltig:
            return "Das Ende einer Regelversion darf nicht vor ihrem Beginn liegen."
        case .ankerPasstNichtZurEinheit:
            return "Der Terminanker passt nicht zur gewählten Zeiteinheit."
        }
    }
}
