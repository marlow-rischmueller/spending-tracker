import Foundation

/// Eine Serie wiederkehrender Ausgaben (F-11 bis F-16, ADR-005).
///
/// Trägt selbst keine Zeitplan- oder Inhaltsangaben – die liefert die jeweils gültige
/// `WiederholungsRegelVersion` (Kapitel 5, ADR-005 §4.2: „Eine Serie kennt ihre Versionen, nicht
/// umgekehrt eine Version ihre Nachfolger").
public struct WiederholungsSerie: Equatable, Hashable, Sendable {
    public let metadaten: EntitaetsMetadaten
    /// Optionaler Anzeigename (Kapitel 5 „Name/Anzeige"). `nil` bedeutet: kein eigener Name, die
    /// Oberfläche zeigt ersatzweise die Kategorie der aktuellen Vorlage.
    public let name: String?
    /// Frühestes Datum, ab dem Termine tatsächlich erzeugt werden (F-16, K2). Nach Anlage der Serie
    /// unveränderlich (Entscheidung 5 der P7-Akzeptanzmatrix).
    public let erzeugungAb: Kalendertag
    /// `nil` bedeutet: aktiv. Ein gesetztes Datum kündigt die Serie (ADR-005 §4.4) – einmalig, keine
    /// Reaktivierung in P7 (Entscheidung 6).
    public let beendetAm: Kalendertag?

    public init(
        metadaten: EntitaetsMetadaten,
        name: String?,
        erzeugungAb: Kalendertag,
        beendetAm: Kalendertag? = nil
    ) {
        self.metadaten = metadaten
        self.name = name
        self.erzeugungAb = erzeugungAb
        self.beendetAm = beendetAm
    }
}

extension WiederholungsSerie: EntitaetMitMetadaten {
    public func mitMetadaten(_ metadaten: EntitaetsMetadaten) -> WiederholungsSerie {
        WiederholungsSerie(metadaten: metadaten, name: name, erzeugungAb: erzeugungAb, beendetAm: beendetAm)
    }
}

extension WiederholungsSerie: Codable {
    private enum CodingKeys: String, CodingKey {
        case metadaten, name, erzeugungAb, beendetAm
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            metadaten: try container.decode(EntitaetsMetadaten.self, forKey: .metadaten),
            name: try container.decodeIfPresent(String.self, forKey: .name),
            erzeugungAb: try container.decode(Kalendertag.self, forKey: .erzeugungAb),
            beendetAm: try container.decodeIfPresent(Kalendertag.self, forKey: .beendetAm)
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(metadaten, forKey: .metadaten)
        try container.encodeIfPresent(name, forKey: .name)
        try container.encode(erzeugungAb, forKey: .erzeugungAb)
        try container.encodeIfPresent(beendetAm, forKey: .beendetAm)
    }
}
