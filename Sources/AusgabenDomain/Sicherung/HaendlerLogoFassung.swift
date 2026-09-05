import Foundation

/// Ein Händlerlogo in der Sicherungsdatei (P9.1 Schritt 8, Formatversion 2, E-4).
///
/// **Eigene Top-Level-Liste statt eines Felds an `Haendler`.** `HaendlerRepository.alle(...)` wird von
/// Filterleiste, Auswertung und Export aufgerufen; lägen die Bytes in der Händlerfassung, würde jeder
/// dieser Aufrufe sämtliche Bilder materialisieren (E-3, K14). Die Zuordnung läuft deshalb über
/// `haendlerID`, nicht über Verschachtelung.
///
/// Der Eintrag führt Format, Kantenlänge und Prüfsumme **mit**, obwohl sie auch im Deskriptor der
/// Händlerfassung stehen: Der Import prüft die Bytes gegen die Angaben desselben Eintrags, bevor er
/// die Zuordnung zur Händlerzeile überhaupt herstellt. Eine Datei, die schon in sich nicht stimmt,
/// wird damit abgelehnt, ohne dass sie je einer Händlerzeile zugeschrieben würde.
public struct HaendlerLogoFassung: Equatable, Sendable, Codable {
    public let haendlerID: UUID
    /// Fest `HaendlerLogo.formatJpeg`.
    public let format: String
    /// Fest `HaendlerLogo.standardKantenlaenge`.
    public let kantenlaenge: Int
    /// SHA-256-Hexwert der **dekodierten** Bytes.
    public let pruefsumme: String
    public let datenBase64: String

    public init(haendlerID: UUID, format: String, kantenlaenge: Int, pruefsumme: String, datenBase64: String) {
        self.haendlerID = haendlerID
        self.format = format
        self.kantenlaenge = kantenlaenge
        self.pruefsumme = pruefsumme
        self.datenBase64 = datenBase64
    }

    /// Baut den Eintrag aus den gelesenen Bytes und dem zugehörigen Deskriptor.
    ///
    /// Prüfsumme und Kantenlänge stammen aus dem Deskriptor der Händlerzeile, nicht aus einer zweiten
    /// Berechnung – so kann der exportierte Eintrag nicht von dem abweichen, was die Datenbank über
    /// dieselbe Datei aussagt.
    public init(haendlerID: UUID, deskriptor: HaendlerLogo, daten: Data) {
        self.init(
            haendlerID: haendlerID,
            format: deskriptor.format,
            kantenlaenge: deskriptor.kantenlaenge,
            pruefsumme: deskriptor.pruefsumme,
            datenBase64: daten.base64EncodedString()
        )
    }

    /// Die dekodierten Bytes, oder `nil`, wenn `datenBase64` beschädigt ist.
    public func daten() -> Data? {
        Data(base64Encoded: datenBase64)
    }

    /// Der Deskriptor, den dieser Eintrag beschreibt – zum Vergleich mit dem Deskriptor der
    /// zugehörigen Händlerzeile.
    public func deskriptor(byteGroesse: Int) -> HaendlerLogo {
        HaendlerLogo(
            format: format,
            kantenlaenge: kantenlaenge,
            byteGroesse: byteGroesse,
            pruefsumme: pruefsumme
        )
    }
}
