import Foundation

/// Ein Eintrag im Sicherungs-Manifest (ADR-007 §4.3) – Metadaten eines lokalen Sicherungsstands,
/// getrennt von dessen tatsächlichem Dateiinhalt (`SicherungsVerwaltung.daten(fuer:)`).
public struct SicherungsEintrag: Equatable, Sendable {
    public let id: UUID
    public let erstelltAm: Kalendertag
    /// Installationsweit monoton – stabile Ordnung bei mehreren Sicherungen am selben Tag.
    public let sequenz: Int
    public let grund: SicherungsGrund
    public let dateiname: String
    public let formatVersion: Int
    public let angeheftet: Bool

    public init(
        id: UUID,
        erstelltAm: Kalendertag,
        sequenz: Int,
        grund: SicherungsGrund,
        dateiname: String,
        formatVersion: Int,
        angeheftet: Bool
    ) {
        self.id = id
        self.erstelltAm = erstelltAm
        self.sequenz = sequenz
        self.grund = grund
        self.dateiname = dateiname
        self.formatVersion = formatVersion
        self.angeheftet = angeheftet
    }

    /// Liefert eine Kopie mit geändertem Anheften-Status (`SicherungsVerwaltung.anheften(id:)`/
    /// `loesen(id:)`).
    public func mitAngeheftet(_ angeheftet: Bool) -> SicherungsEintrag {
        SicherungsEintrag(
            id: id,
            erstelltAm: erstelltAm,
            sequenz: sequenz,
            grund: grund,
            dateiname: dateiname,
            formatVersion: formatVersion,
            angeheftet: angeheftet
        )
    }
}

extension SicherungsEintrag: Codable {
    private enum CodingKeys: String, CodingKey {
        case id, erstelltAm, sequenz, grund, dateiname, formatVersion, angeheftet
    }
}
