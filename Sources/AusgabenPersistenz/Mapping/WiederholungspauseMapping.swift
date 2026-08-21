import AusgabenDomain
import Foundation

/// Liest eine `Wiederholungspause` aus ihrer SwiftData-Abbildung.
func domaene(_ sd: SDWiederholungspause) throws -> Wiederholungspause {
    try Wiederholungspause(
        metadaten: try leseMetadaten(sd),
        serieID: sd.serieID,
        von: try Kalendertag(ausUTCDatum: sd.von),
        bis: try sd.bis.map { try Kalendertag(ausUTCDatum: $0) }
    )
}

/// Schreibt die Fachfelder von `pause` in `sd`.
func schreibeFachfelder(_ sd: SDWiederholungspause, _ pause: Wiederholungspause) {
    sd.serieID = pause.serieID
    sd.von = pause.von.alsUTCDatum()
    sd.bis = pause.bis?.alsUTCDatum()
}
