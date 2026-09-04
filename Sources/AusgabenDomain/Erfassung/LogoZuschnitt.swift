import CoreGraphics
import Foundation

/// Die reine Zuschnittsmathematik für Händlerlogos (E-6, Risiko R-6).
///
/// **Bewusst vollständig von der Gestenansicht getrennt.** Der Auftrag verlangt eine „reine, separat
/// testbare Zuschnittsberechnung": Die Ansicht führt nur Zoomfaktor und Versatz als Zustand und
/// fragt hier nach dem Quellrechteck. Dadurch sind Randbegrenzung, Zoomgrenzen und
/// Seitenverhältnisse ohne Simulator und ohne echte Gesten prüfbar – genau die Fehlerklasse, die R-6
/// benennt.
///
/// **Koordinatenmodell.** Der quadratische Zuschnittsrahmen hat die Seitenlänge `rahmen` (Punkte).
/// Das Bild wird mit dem Maßstab `basisMassstab * zoom` dargestellt; `basisMassstab` ist der
/// Maßstab, bei dem das Bild den Rahmen gerade vollständig ausfüllt („aspect fill"). `zoom == 1` ist
/// deshalb der Mindestzoom: Kleiner darf es nicht werden, sonst entstünden leere Ränder im Rahmen.
/// `versatz` ist die Verschiebung der Bildmitte gegenüber der Rahmenmitte in Punkten.
public enum LogoZuschnitt {
    /// Mindestzoom: Das Bild füllt den Rahmen gerade vollständig aus.
    public static let minimalerZoom: CGFloat = 1
    /// Höchstzoom. Vierfach ist bei einer 512-px-Ausgabe die Grenze, ab der ein Ausschnitt aus einem
    /// gewöhnlichen Foto sichtbar unscharf würde – ein höherer Wert verspräche Genauigkeit, die die
    /// Bildquelle nicht hergibt.
    public static let maximalerZoom: CGFloat = 4

    /// Der Maßstab, bei dem das Bild den quadratischen Rahmen gerade vollständig ausfüllt.
    ///
    /// Liefert `0` für ein leeres oder ungültiges Bild – die aufrufenden Funktionen behandeln diesen
    /// Fall als „kein Zuschnitt möglich" und liefern `.zero`, statt durch Null zu teilen.
    public static func basisMassstab(bildgroesse: CGSize, rahmen: CGFloat) -> CGFloat {
        guard bildgroesse.width > 0, bildgroesse.height > 0, rahmen > 0 else { return 0 }
        return max(rahmen / bildgroesse.width, rahmen / bildgroesse.height)
    }

    /// Begrenzt einen Zoomfaktor auf `[minimalerZoom, maximalerZoom]`.
    public static func begrenzterZoom(_ zoom: CGFloat) -> CGFloat {
        guard zoom.isFinite else { return minimalerZoom }
        return min(max(zoom, minimalerZoom), maximalerZoom)
    }

    /// Begrenzt den Versatz so, dass der Rahmen vollständig innerhalb des dargestellten Bildes
    /// bleibt – an allen vier Rändern. Ohne diese Begrenzung entstünden leere Bereiche im Zuschnitt.
    public static func begrenzterVersatz(
        _ versatz: CGPoint,
        bildgroesse: CGSize,
        rahmen: CGFloat,
        zoom: CGFloat
    ) -> CGPoint {
        let massstab = basisMassstab(bildgroesse: bildgroesse, rahmen: rahmen) * begrenzterZoom(zoom)
        guard massstab > 0 else { return .zero }
        let maximalX = max(0, (bildgroesse.width * massstab - rahmen) / 2)
        let maximalY = max(0, (bildgroesse.height * massstab - rahmen) / 2)
        let x = versatz.x.isFinite ? min(max(versatz.x, -maximalX), maximalX) : 0
        let y = versatz.y.isFinite ? min(max(versatz.y, -maximalY), maximalY) : 0
        return CGPoint(x: x, y: y)
    }

    /// Das auszuschneidende Quadrat **in Bildpunkten der Quelle** – der einzige Wert, den die
    /// Bildaufbereitung braucht.
    ///
    /// Zoom und Versatz werden hier erneut begrenzt, damit ein unbegrenzter Zustand aus der Ansicht
    /// niemals ein Rechteck außerhalb des Bildes erzeugen kann. Das Ergebnis liegt garantiert
    /// vollständig innerhalb von `bildgroesse`.
    public static func quellrechteck(
        bildgroesse: CGSize,
        rahmen: CGFloat,
        zoom: CGFloat,
        versatz: CGPoint
    ) -> CGRect {
        let sicherterZoom = begrenzterZoom(zoom)
        let massstab = basisMassstab(bildgroesse: bildgroesse, rahmen: rahmen) * sicherterZoom
        guard massstab > 0 else { return .zero }

        let seite = rahmen / massstab
        let sicherterVersatz = begrenzterVersatz(
            versatz, bildgroesse: bildgroesse, rahmen: rahmen, zoom: sicherterZoom)
        let x = bildgroesse.width / 2 - sicherterVersatz.x / massstab - seite / 2
        let y = bildgroesse.height / 2 - sicherterVersatz.y / massstab - seite / 2

        // Die Begrenzung des Versatzes hält das Rechteck bereits im Bild; dieses zusätzliche
        // Zurechtstutzen fängt ausschließlich Gleitkomma-Restfehler ab, damit ein Zuschnitt nie um
        // Bruchteile eines Pixels über den Rand ragt.
        return CGRect(
            x: min(max(0, x), max(0, bildgroesse.width - seite)),
            y: min(max(0, y), max(0, bildgroesse.height - seite)),
            width: min(seite, bildgroesse.width),
            height: min(seite, bildgroesse.height)
        )
    }
}
