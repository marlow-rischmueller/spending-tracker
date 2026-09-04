import Foundation

/// Fehler bei der Aufbereitung eines gewählten Bildes zum Händlerlogo (E-5, Abschnitt 6 der Matrix).
public enum LogoAufbereitungsFehler: Error, Equatable, Sendable {
    /// Die vom `PhotosPicker` gelieferten Daten ließen sich nicht als Bild dekodieren.
    case bildNichtLesbar
    /// Das Zuschneiden bzw. Kodieren schlug fehl.
    case kodierungFehlgeschlagen
    /// Auch nach dem einen zulässigen zweiten Versuch mit geringerer Qualität blieb die Datei zu groß.
    case zuGross(byteGroesse: Int)
}

extension LogoAufbereitungsFehler: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .bildNichtLesbar:
            return "Das gewählte Bild konnte nicht gelesen werden. Bitte ein anderes Bild wählen."
        case .kodierungFehlgeschlagen:
            return "Das Bild konnte nicht als Logo gespeichert werden. Bitte ein anderes Bild wählen."
        case .zuGross(let byteGroesse):
            let grenzeKB = HaendlerLogo.maximaleByteGroesse / 1024
            return "Das Logo ist mit \(byteGroesse / 1024) KB auch nach der Verkleinerung größer als die "
                + "zulässigen \(grenzeKB) KB. Bitte ein anderes Bild wählen."
        }
    }
}

/// Die Qualitätskaskade für das Logo-JPEG (E-5) – reine Regel, ohne Bildbibliothek.
///
/// Das eigentliche Kodieren ist plattformabhängig (`UIImage.jpegData(compressionQuality:)`) und wird
/// als Funktion hineingereicht. Dadurch ist die **Entscheidung** – erst 0,8, bei Überschreitung
/// genau ein zweiter Versuch mit 0,6, danach Ablehnung – ohne UIKit und ohne Simulator prüfbar,
/// einschließlich der Anzahl der Kodierversuche.
public enum LogoKompression {
    /// Erste, reguläre Qualitätsstufe (E-5).
    public static let ersteQualitaet = 0.8
    /// Einmalige Ausweichstufe, wenn die erste die Größengrenze überschreitet (E-5).
    public static let zweiteQualitaet = 0.6

    /// Kodiert mit `ersteQualitaet` und – nur bei Überschreitung der Größengrenze – **genau einmal**
    /// erneut mit `zweiteQualitaet`.
    ///
    /// Die Grenze ist als „größer als" zu lesen: Eine Datei von exakt
    /// `HaendlerLogo.maximaleByteGroesse` Bytes ist zulässig und löst keinen zweiten Versuch aus.
    ///
    /// - Parameter kodieren: Liefert die JPEG-Daten für die übergebene Qualität, oder `nil`, wenn
    ///   das Kodieren fehlschlägt.
    /// - Throws: `LogoAufbereitungsFehler.kodierungFehlgeschlagen` oder `.zuGross`.
    public static func kodierenMitGrenze(_ kodieren: (Double) throws -> Data?) throws -> Data {
        guard let ersterVersuch = try kodieren(ersteQualitaet) else {
            throw LogoAufbereitungsFehler.kodierungFehlgeschlagen
        }
        if ersterVersuch.count <= HaendlerLogo.maximaleByteGroesse { return ersterVersuch }

        guard let zweiterVersuch = try kodieren(zweiteQualitaet) else {
            throw LogoAufbereitungsFehler.kodierungFehlgeschlagen
        }
        guard zweiterVersuch.count <= HaendlerLogo.maximaleByteGroesse else {
            throw LogoAufbereitungsFehler.zuGross(byteGroesse: zweiterVersuch.count)
        }
        return zweiterVersuch
    }
}
