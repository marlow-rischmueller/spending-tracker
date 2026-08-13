import Foundation

/// Kapselt den verwendeten `Calendar` samt Zeitzone für Stellen der Fachlogik, die tatsächlich einen
/// Foundation-Kalender benötigen (z. B. `SystemUhr`, um die reale Systemzeit in einen `Kalendertag`
/// zu übersetzen).
///
/// Warum eine eigene Abstraktion statt `Calendar.current`: Die globale Singleton-Instanz ist
/// autoupdatierend und damit über die Laufzeit der App veränderlich – ein Testfall könnte zwischen
/// Aufbau und Auswertung unbemerkt einen anderen Kalender sehen. Das Prüfskript unterbindet den
/// direkten Zugriff auf `Calendar.current` in `Sources/` ohnehin (K13, ADR-006).
public protocol KalenderProvider: Sendable {
    /// Der zu verwendende Kalender, mit bereits gesetzter Zeitzone.
    var kalender: Calendar { get }
}

/// Produktive Umsetzung: baut den Kalender ausdrücklich selbst auf (gregorianisch, explizit gesetzte
/// Zeitzone) statt die globale `Calendar.current`-Instanz zu verwenden. Die Zeitzone ist injizierbar,
/// damit sowohl der produktive Fall (Gerätezeitzone) als auch Tests mit fest gewählten, stark
/// unterschiedlichen Zeitzonen denselben Typ verwenden können.
public struct SystemKalenderProvider: KalenderProvider {
    public let kalender: Calendar

    /// - Parameter zeitzone: Die zu verwendende Zeitzone. Der Vorgabewert `.current` liest die
    ///   tatsächliche Zeitzone des Geräts – das ist eine bewusste, einmalige Werteabfrage bei der
    ///   Erzeugung dieses Providers, keine fortlaufende Bindung an eine autoupdatierende Singleton
    ///   wie `Calendar.current`.
    public init(zeitzone: TimeZone = .current) {
        var kalender = Calendar(identifier: .gregorian)
        kalender.timeZone = zeitzone
        self.kalender = kalender
    }
}
