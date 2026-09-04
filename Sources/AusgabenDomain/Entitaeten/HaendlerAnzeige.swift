import Foundation

/// Die Fallbackkette für die Darstellung eines Händlers (E-7) als reine Regel.
///
/// Die Reihenfolge ist an **genau einer** Stelle festgelegt, damit sie nicht je Aufrufstelle
/// auseinanderläuft:
///
/// 1. Logodatei vorhanden, lesbar und prüfsummenrichtig → Logo,
/// 2. sonst, falls ein Systemsymbol gesetzt ist → Symbol,
/// 3. sonst das feste Ersatzsymbol `storefront`.
///
/// **In keinem Fall verändert die Anzeige den Datensatz** (I-7). Insbesondere wird ein
/// `logo`-Deskriptor ohne passende Datei nicht stillschweigend auf `nil` gesetzt: Genau dieser
/// Deskriptor ist der Anker, an dem ein erneuter Import die Datei wiederherstellt (E-9).
///
/// Die Regel steht bewusst hier und nicht in der SwiftUI-Ansicht: So ist sie ohne Simulator prüfbar,
/// und die Ansicht bleibt eine reine Darstellung des Ergebnisses.
public enum HaendlerAnzeige: Equatable, Sendable {
    /// Das eigene Logo ist darstellbar.
    case logo
    /// Das gesetzte Systemsymbol.
    case symbol(String)
    /// Das feste Ersatzsymbol.
    case ersatzsymbol

    /// Name des festen Ersatzsymbols (E-7 Stufe 3).
    public static let ersatzsymbolName = "storefront"

    /// Der tatsächlich zu zeichnende Name eines Systemsymbols, oder `nil`, wenn das Logo gilt.
    public var symbolname: String? {
        switch self {
        case .logo: return nil
        case .symbol(let name): return name
        case .ersatzsymbol: return Self.ersatzsymbolName
        }
    }

    /// Wendet die Kette auf einen Händler an.
    ///
    /// - Parameter logoBefund: Das Ergebnis der Dateiprüfung, oder `nil`, wenn der Händler keinen
    ///   Logo-Deskriptor trägt bzw. die Prüfung (noch) nicht vorliegt. Bewusst hineingereicht statt
    ///   hier ermittelt: Diese Regel bleibt dadurch rein und ohne Dateisystemzugriff.
    public static func ermitteln(haendler: Haendler, logoBefund: LogoBefund?) -> HaendlerAnzeige {
        if haendler.logo != nil, logoBefund?.istGueltig == true { return .logo }
        if let symbol = haendler.symbol { return .symbol(symbol) }
        return .ersatzsymbol
    }

    /// Ob dem Händler ein Logo zugeordnet ist, dessen Datei aber nicht verwendbar ist – der in der
    /// Händlerverwaltung sichtbare Zustand „Logo nicht lesbar" mit den Aktionen „Neu wählen" und
    /// „Entfernen" (E-7, R-10).
    public static func logoNichtLesbar(haendler: Haendler, logoBefund: LogoBefund?) -> Bool {
        guard haendler.logo != nil, let logoBefund else { return false }
        return !logoBefund.istGueltig
    }
}
