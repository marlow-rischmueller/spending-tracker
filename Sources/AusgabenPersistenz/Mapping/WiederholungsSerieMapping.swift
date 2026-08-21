import AusgabenDomain
import Foundation

/// Liest eine `WiederholungsSerie` aus ihrer SwiftData-Abbildung.
func domaene(_ sd: SDWiederholungsSerie) throws -> WiederholungsSerie {
    WiederholungsSerie(
        metadaten: try leseMetadaten(sd),
        name: sd.name,
        erzeugungAb: try Kalendertag(ausUTCDatum: sd.erzeugungAb),
        beendetAm: try sd.beendetAm.map { try Kalendertag(ausUTCDatum: $0) }
    )
}

/// Schreibt die Fachfelder von `serie` in `sd`.
func schreibeFachfelder(_ sd: SDWiederholungsSerie, _ serie: WiederholungsSerie) {
    sd.name = serie.name
    sd.erzeugungAb = serie.erzeugungAb.alsUTCDatum()
    sd.beendetAm = serie.beendetAm?.alsUTCDatum()
}
