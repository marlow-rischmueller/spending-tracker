import AusgabenDomain
import UIKit

/// Wandelt ein gewähltes Foto in die einzige Form um, die je gespeichert wird: ein quadratisches
/// 512-px-JPEG innerhalb der Größengrenze (E-5).
///
/// **Das unbearbeitete Originalfoto wird nie geschrieben.** Der `PhotosPicker` liefert die Rohdaten
/// in den Prozessspeicher, hier entsteht daraus das Zielbild, und ausschließlich dieses erreicht den
/// `HaendlerLogoSpeicher`. Es gibt keinen Zwischenspeicher-Pfad für das Original.
///
/// Dieser Typ enthält bewusst **keine eigene Regel**: Das Quellrechteck liefert `LogoZuschnitt`, die
/// Qualitätskaskade `LogoKompression`. Hier liegt nur das, was ohne UIKit nicht geht – Dekodieren,
/// Orientierung normalisieren, Zeichnen und JPEG-Kodieren.
enum HaendlerLogoAufbereiter {

    /// Dekodiert die Rohdaten des Bildauswahl-Vorgangs.
    static func bildLaden(_ daten: Data) throws -> UIImage {
        guard let bild = UIImage(data: daten) else {
            throw LogoAufbereitungsFehler.bildNichtLesbar
        }
        return normalisiert(bild)
    }

    /// Schneidet nach `LogoZuschnitt` zu, skaliert auf `HaendlerLogo.standardKantenlaenge` und
    /// kodiert nach `LogoKompression`.
    ///
    /// - Parameters:
    ///   - rahmen: Seitenlänge des quadratischen Zuschnittsrahmens in Punkten – derselbe Wert, den
    ///     die Zuschnittsansicht darstellt, damit die Vorschau exakt dem Ergebnis entspricht.
    static func zuschneiden(bild: UIImage, rahmen: CGFloat, zoom: CGFloat, versatz: CGPoint) throws -> Data {
        guard let quellBild = bild.cgImage else {
            throw LogoAufbereitungsFehler.bildNichtLesbar
        }
        let bildgroesse = CGSize(width: quellBild.width, height: quellBild.height)
        let quellrechteck = LogoZuschnitt.quellrechteck(
            bildgroesse: bildgroesse,
            rahmen: rahmen,
            zoom: zoom,
            versatz: versatz
        )
        // `integral` rundet auf ganze Pixel; der Schnitt mit den Bildgrenzen fängt ab, dass diese
        // Rundung um einen Pixel über den Rand hinausführt.
        let pixelrechteck = quellrechteck.integral.intersection(CGRect(origin: .zero, size: bildgroesse))
        guard pixelrechteck.width >= 1, pixelrechteck.height >= 1,
            let ausschnitt = quellBild.cropping(to: pixelrechteck)
        else {
            throw LogoAufbereitungsFehler.kodierungFehlgeschlagen
        }

        let seite = CGFloat(HaendlerLogo.standardKantenlaenge)
        let zielbild = zeichnen(ausschnitt, seitenlaenge: seite)
        return try LogoKompression.kodierenMitGrenze { qualitaet in
            zielbild.jpegData(compressionQuality: qualitaet)
        }
    }

    /// Zeichnet die Bytes einer bereits abgelegten Logodatei.
    static func bild(ausLogodaten daten: Data) -> UIImage? {
        UIImage(data: daten)
    }

    // MARK: - Intern

    /// Dreht das Bild in die Orientierung `.up`.
    ///
    /// Nötig, weil `UIImage.cgImage` die Rohpixel **ohne** die EXIF-Orientierung liefert: Ein
    /// hochkant aufgenommenes Foto läge sonst quer im Zuschnitt, und das berechnete Quellrechteck
    /// zeigte auf den falschen Bildbereich.
    private static func normalisiert(_ bild: UIImage) -> UIImage {
        guard bild.imageOrientation != .up else { return bild }
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = bild.scale
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: bild.size, format: format)
        return renderer.image { _ in
            bild.draw(in: CGRect(origin: .zero, size: bild.size))
        }
    }

    private static func zeichnen(_ ausschnitt: CGImage, seitenlaenge: CGFloat) -> UIImage {
        let format = UIGraphicsImageRendererFormat.default()
        // Fester Maßstab 1: Die Zielkantenlänge ist eine Pixel-, keine Punktangabe (E-5). Ohne diese
        // Festlegung entstünden auf @2x-/@3x-Geräten 1024- bzw. 1536-px-Bilder und damit Dateien
        // jenseits der 256-KB-Grenze.
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(
            size: CGSize(width: seitenlaenge, height: seitenlaenge), format: format)
        return renderer.image { _ in
            UIImage(cgImage: ausschnitt).draw(
                in: CGRect(x: 0, y: 0, width: seitenlaenge, height: seitenlaenge))
        }
    }
}
