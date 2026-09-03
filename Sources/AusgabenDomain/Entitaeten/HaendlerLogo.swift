import Foundation

/// Deskriptor eines eigenen Händlerlogos (P9.1, E-3).
///
/// Bewusst **nur** ein Deskriptor: Die Bildbytes liegen als Datei im Dateisystem
/// (`Application Support/Haendlerlogos/<haendlerUUID>.jpg`), nicht in der Datenbank. Begründung
/// (E-3): `HaendlerRepository.alle(...)` wird von Filterleiste, Auswertung und Export aufgerufen –
/// lägen die Bytes in der Zeile, würde jeder dieser Aufrufe sämtliche Bilder materialisieren und die
/// bereits knappe K14-Marge des Auswertungsaggregats zusätzlich belasten.
///
/// Der **Dateiname wird aus `Haendler.metadaten.id` abgeleitet und nicht gespeichert**: Ein
/// gespeicherter absoluter Pfad liefe nach einer App-Neuinstallation (neuer Container-Pfad) ins Leere.
///
/// `pruefsumme` ist der SHA-256-Hexwert der Bilddatei und dient dreifach: Integritätsprüfung beim
/// Anzeigen (Fallbackkette E-7), Reparaturnachweis nach einem Import (E-9) und Vergleichswert beim
/// Zusammenführen (E-8).
///
/// Die Dateioperationen selbst (`HaendlerLogoSpeicher`) gehören zu einem späteren Arbeitspaket;
/// dieser Typ ist ausschließlich der persistierte und exportierte Beschreibungswert.
public struct HaendlerLogo: Equatable, Hashable, Sendable, Codable {
    /// Bildformat der abgelegten Datei. Fest `"jpeg"` (E-5) – als Feld geführt, damit ein späterer
    /// Formatwechsel bestehende Deskriptoren nicht mehrdeutig macht.
    public let format: String
    /// Kantenlänge des quadratischen Bildes in Pixeln. Fest `512` (E-5).
    public let kantenlaenge: Int
    /// Größe der abgelegten Datei in Bytes.
    public let byteGroesse: Int
    /// SHA-256-Prüfsumme der Bilddatei als Hex-Zeichenkette.
    public let pruefsumme: String

    public init(format: String, kantenlaenge: Int, byteGroesse: Int, pruefsumme: String) {
        self.format = format
        self.kantenlaenge = kantenlaenge
        self.byteGroesse = byteGroesse
        self.pruefsumme = pruefsumme
    }
}
