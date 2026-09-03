import AusgabenDomain
import Foundation

/// Fehler bei der Abbildung einer `SDHaendler`-Zeile auf `Haendler`.
///
/// Wie `AusgabeMappingFehler` deutet dieser Fall auf eine beschädigte Datenbank oder eine fehlerhafte
/// künftige Migration hin – die Repository-Schicht schreibt die vier Logo-Deskriptorfelder
/// ausschließlich gemeinsam (`schreibeFachfelder`) und kann über die bekannten Schreibpfade nie eine
/// Mischform erzeugen.
enum HaendlerMappingFehler: Error, Equatable, Sendable {
    /// Von den vier Logo-Deskriptorfeldern war ein Teil gesetzt und ein Teil `nil` (T-13). Bewusst ein
    /// gemeldeter Lesefehler statt eines stillschweigend verworfenen halben Deskriptors: Der
    /// Deskriptor ist der Anker, an dem ein erneuter Import die Logodatei wiederherstellt (E-9) – ihn
    /// unbemerkt fallen zu lassen wäre ein stiller Datenverlust.
    case unvollstaendigerLogoDeskriptor(haendlerID: UUID)
}

extension HaendlerMappingFehler: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .unvollstaendigerLogoDeskriptor:
            return "Die Logo-Angaben dieses Händlers sind unvollständig gespeichert."
        }
    }
}

/// Liest einen `Haendler` aus seiner SwiftData-Abbildung.
func domaene(_ sd: SDHaendler) throws -> Haendler {
    try Haendler(
        metadaten: try leseMetadaten(sd),
        anzeigename: sd.anzeigename,
        standardKategorieID: sd.standardKategorieID,
        symbol: sd.symbol,
        logo: try logoDeskriptor(sd),
        archiviert: sd.archiviert
    )
}

/// Setzt die vier flachen Deskriptorfelder zu `HaendlerLogo?` zusammen (E-3).
///
/// Alle vier gesetzt → Deskriptor, alle vier `nil` → kein Logo, jede Mischform → Lesefehler.
private func logoDeskriptor(_ sd: SDHaendler) throws -> HaendlerLogo? {
    switch (sd.logoFormat, sd.logoKantenlaenge, sd.logoByteGroesse, sd.logoPruefsumme) {
    case (nil, nil, nil, nil):
        return nil
    case (let format?, let kantenlaenge?, let byteGroesse?, let pruefsumme?):
        return HaendlerLogo(
            format: format,
            kantenlaenge: kantenlaenge,
            byteGroesse: byteGroesse,
            pruefsumme: pruefsumme
        )
    default:
        throw HaendlerMappingFehler.unvollstaendigerLogoDeskriptor(haendlerID: sd.id)
    }
}

/// Schreibt die Fachfelder von `haendler` in `sd`. `normalisierterSuchwert()` wird nicht
/// gespeichert (siehe `SchemaV1.SDHaendler`-Dokumentation).
///
/// Die vier Logo-Felder werden stets gemeinsam gesetzt bzw. gemeinsam gelöscht – nur so kann über
/// diesen Schreibpfad keine Mischform entstehen, die `domaene(_:)` als Lesefehler melden müsste.
func schreibeFachfelder(_ sd: SDHaendler, _ haendler: Haendler) {
    sd.anzeigename = haendler.anzeigename
    sd.standardKategorieID = haendler.standardKategorieID
    sd.symbol = haendler.symbol
    sd.logoFormat = haendler.logo?.format
    sd.logoKantenlaenge = haendler.logo?.kantenlaenge
    sd.logoByteGroesse = haendler.logo?.byteGroesse
    sd.logoPruefsumme = haendler.logo?.pruefsumme
    sd.archiviert = haendler.archiviert
}
