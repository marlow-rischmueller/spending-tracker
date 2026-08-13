import AusgabenDomain
import Foundation

/// Liest einen `Haendler` aus seiner SwiftData-Abbildung.
func domaene(_ sd: SDHaendler) throws -> Haendler {
    try Haendler(
        metadaten: try leseMetadaten(sd),
        anzeigename: sd.anzeigename,
        archiviert: sd.archiviert
    )
}

/// Schreibt die Fachfelder von `haendler` in `sd`. `normalisierterSuchwert()` wird nicht
/// gespeichert (siehe `SchemaV1.SDHaendler`-Dokumentation).
func schreibeFachfelder(_ sd: SDHaendler, _ haendler: Haendler) {
    sd.anzeigename = haendler.anzeigename
    sd.archiviert = haendler.archiviert
}
