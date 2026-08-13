import Foundation

/// Abstraktion des heutigen Datums für die Fachlogik.
///
/// Ohne diese Abstraktion wären die risikoreichsten Testfälle der App – 29. Februar im Schaltjahr,
/// Monatsende bei Anker 31, Jahreswechsel – nicht reproduzierbar prüfbar, sondern hingen vom
/// tatsächlichen Ausführungstag ab (ADR-006, K13). Die Fachlogik greift deshalb nie direkt auf
/// `Date()` oder `Calendar.current` zu, sondern ausschließlich über eine injizierte `Uhr`.
public protocol Uhr: Sendable {
    /// Das heutige Datum als lokaler Kalendertag, ohne Uhrzeit.
    func heute() -> Kalendertag
}

/// Produktive Umsetzung: liest die tatsächliche Systemzeit.
///
/// Dies ist die einzige Stelle in `Sources/`, die direkt auf die Systemzeit zugreifen darf – der
/// vorgesehene, gekapselte Ort, den der Rest der Fachlogik nie direkt sehen soll. Das Prüfskript
/// (`scripts/pruefen.sh`, Schritt 4) erzwingt das: Es lehnt jeden Zugriff auf `Date()`, `Date.now`
/// oder `Calendar.current` in `Sources/` ab, außer auf der einen Zeile unten, die den
/// Architektur-Ausnahme-Kommentar für die Systemuhr trägt – und bricht zusätzlich ab, wenn dieser
/// Kommentar nicht exakt einmal in `Sources/` vorkommt. So fallen sowohl eine kopierte Ausnahme für
/// einen versteckten zweiten Zugriff als auch eine entfernte Markierung bei fortbestehendem Zugriff
/// auf.
public struct SystemUhr: Uhr {
    private let kalenderProvider: KalenderProvider

    public init(kalenderProvider: KalenderProvider = SystemKalenderProvider()) {
        self.kalenderProvider = kalenderProvider
    }

    /// Berechnet den heutigen `Kalendertag` in der Zeitzone des injizierten `KalenderProvider`, ohne
    /// `Calendar`/`DateComponents`: Sekunden seit der Unix-Epoche plus Zonen-Offset, ganzzahlig durch
    /// 86.400 geteilt (abgerundet) ergibt die lokale Rata-Die-Tageszahl, die dieselbe
    /// `civilFromDays`-Umkehrfunktion wie `Kalendertag.plus(tage:)` in Jahr/Monat/Tag umrechnet.
    /// Vollständig total – kein `guard ... else` mit Ersatzwert nötig, weil jede reelle Sekundenzahl
    /// einer eindeutigen Tageszahl entspricht.
    public func heute() -> Kalendertag {
        let jetzt = Date.now  // ARCHITEKTUR-AUSNAHME-SYSTEMUHR: einzig erlaubter Systemzeitzugriff, siehe oben.
        let zonenOffsetSekunden = kalenderProvider.kalender.timeZone.secondsFromGMT(for: jetzt)
        let lokaleSekundenSeitEpoche = jetzt.timeIntervalSince1970 + Double(zonenOffsetSekunden)
        let lokaleTageSeitEpoche = Int((lokaleSekundenSeitEpoche / 86_400).rounded(.down))
        let (jahr, monat, tag) = Kalendertag.civilFromDays(lokaleTageSeitEpoche)
        return Kalendertag(geprueft: jahr, monat, tag)
    }
}

/// Testumsetzung mit fest einstellbarem Datum – der zentrale Baustein, um Kalenderlogik
/// reproduzierbar zu testen, ohne vom tatsächlichen Ausführungstag abzuhängen.
public struct TestUhr: Uhr {
    private let datum: Kalendertag

    public init(_ datum: Kalendertag) {
        self.datum = datum
    }

    public func heute() -> Kalendertag {
        datum
    }
}
