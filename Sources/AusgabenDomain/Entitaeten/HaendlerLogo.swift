import CryptoKit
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
/// Die Dateioperationen selbst führt `HaendlerLogoSpeicher` aus (P9.1 Schritt 7); dieser Typ ist
/// ausschließlich der persistierte und exportierte Beschreibungswert.
public struct HaendlerLogo: Equatable, Hashable, Sendable, Codable {
    /// Das einzige unterstützte Bildformat (E-5). Fotos ohne Alphakanal – fest kodiert, damit
    /// `format` nie mehrdeutig ist.
    public static let formatJpeg = "jpeg"
    /// Zielkantenlänge des quadratischen Bildes in Pixeln (E-5).
    public static let standardKantenlaenge = 512
    /// Harte Obergrenze je Datei (E-5). Wird sie mit Qualität 0,8 überschritten, folgt genau ein
    /// zweiter Versuch mit 0,6; bleibt sie überschritten, wird das Bild abgelehnt.
    public static let maximaleByteGroesse = 256 * 1024

    /// Bildformat der abgelegten Datei. Fest `formatJpeg` (E-5) – als Feld geführt, damit ein
    /// späterer Formatwechsel bestehende Deskriptoren nicht mehrdeutig macht.
    public let format: String
    /// Kantenlänge des quadratischen Bildes in Pixeln. Fest `standardKantenlaenge` (E-5).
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

    /// Der Deskriptor, der zu diesen Bytes gehört – die einzige Stelle, an der ein Deskriptor
    /// entsteht. Dadurch können Prüfsumme und Bytegröße nie versehentlich auseinanderlaufen.
    public static func fuer(daten: Data, kantenlaenge: Int = HaendlerLogo.standardKantenlaenge) -> HaendlerLogo {
        HaendlerLogo(
            format: formatJpeg,
            kantenlaenge: kantenlaenge,
            byteGroesse: daten.count,
            pruefsumme: pruefsumme(fuer: daten)
        )
    }

    /// SHA-256 über den vollständigen Byte-Inhalt, hexadezimal in Kleinschreibung.
    ///
    /// Als statische Funktion an dieser Stelle, damit Anzeige, Import, Export und Dateispeicher
    /// **denselben** Wert nach derselben Regel berechnen – zwei getrennte Implementierungen wären
    /// genau die Art von Abweichung, die eine Prüfsummenprüfung wertlos macht.
    public static func pruefsumme(fuer daten: Data) -> String {
        SHA256.hash(data: daten).map { String(format: "%02x", $0) }.joined()
    }

    /// Ob dieser Deskriptor zu den gegebenen Bytes passt (Format, Kantenlänge, Größe, Prüfsumme).
    public func passtZu(daten: Data) -> Bool {
        byteGroesse == daten.count && pruefsumme == Self.pruefsumme(fuer: daten)
    }
}
