import AusgabenDomain
import Foundation

/// Fehler bei der Abbildung einer `SDWiederholungsRegelVersion`-Zeile, wenn ein gespeicherter Rohwert
/// unbekannt oder unvollständig ist – deutet auf eine beschädigte Datenbank oder eine fehlerhafte
/// künftige Migration hin.
enum WiederholungsRegelVersionMappingFehler: Error, Equatable, Sendable {
    case unbekannteEinheit(String)
    case unbekannterAnkerTyp(String)
    case ankerFeldFehlt
}

private func leseEinheit(_ roh: String) throws -> Wiederholungseinheit {
    switch roh {
    case "tage": return .tage
    case "wochen": return .wochen
    case "monate": return .monate
    case "jahre": return .jahre
    default: throw WiederholungsRegelVersionMappingFehler.unbekannteEinheit(roh)
    }
}

private func schreibeEinheit(_ einheit: Wiederholungseinheit) -> String {
    switch einheit {
    case .tage: return "tage"
    case .wochen: return "wochen"
    case .monate: return "monate"
    case .jahre: return "jahre"
    }
}

/// Liest den Terminanker aus den vier flachen Anker-Feldern. `ankerTagImMonat` wird sowohl für
/// `.tagImMonat` als auch für den Tag-Anteil von `.monatUndTag` wiederverwendet (siehe `SchemaV5`).
private func leseAnker(_ sd: SDWiederholungsRegelVersion) throws -> Terminanker? {
    guard let typ = sd.ankerTyp else { return nil }
    switch typ {
    case "wochentag":
        guard let wert = sd.ankerWochentag else { throw WiederholungsRegelVersionMappingFehler.ankerFeldFehlt }
        return try Terminanker(wochentag: wert)
    case "tagImMonat":
        guard let wert = sd.ankerTagImMonat else { throw WiederholungsRegelVersionMappingFehler.ankerFeldFehlt }
        return try Terminanker(tagImMonat: wert)
    case "monatUndTag":
        guard let monat = sd.ankerMonat, let tag = sd.ankerTagImMonat else {
            throw WiederholungsRegelVersionMappingFehler.ankerFeldFehlt
        }
        return try Terminanker(monat: monat, tag: tag)
    default:
        throw WiederholungsRegelVersionMappingFehler.unbekannterAnkerTyp(typ)
    }
}

private func schreibeAnker(_ sd: SDWiederholungsRegelVersion, _ anker: Terminanker?) {
    switch anker {
    case nil:
        sd.ankerTyp = nil
        sd.ankerWochentag = nil
        sd.ankerTagImMonat = nil
        sd.ankerMonat = nil
    case .wochentag(let wert):
        sd.ankerTyp = "wochentag"
        sd.ankerWochentag = wert
        sd.ankerTagImMonat = nil
        sd.ankerMonat = nil
    case .tagImMonat(let wert):
        sd.ankerTyp = "tagImMonat"
        sd.ankerWochentag = nil
        sd.ankerTagImMonat = wert
        sd.ankerMonat = nil
    case .monatUndTag(let monat, let tag):
        sd.ankerTyp = "monatUndTag"
        sd.ankerWochentag = nil
        sd.ankerTagImMonat = tag
        sd.ankerMonat = monat
    }
}

/// Liest eine `WiederholungsRegelVersion` aus ihrer SwiftData-Abbildung.
func domaene(_ sd: SDWiederholungsRegelVersion) throws -> WiederholungsRegelVersion {
    let intervall = try Wiederholungsintervall(
        einheit: try leseEinheit(sd.intervallEinheit),
        vielfaches: sd.intervallVielfaches
    )
    let vorlage = WiederholungsVorlage(
        betrag: try Geldbetrag(cent: sd.vorlageBetragCent),
        kategorieID: sd.vorlageKategorieID,
        unterkategorieID: sd.vorlageUnterkategorieID,
        haendlerID: sd.vorlageHaendlerID,
        zahlungsquelleID: sd.vorlageZahlungsquelleID,
        notiz: sd.vorlageNotiz
    )
    return try WiederholungsRegelVersion(
        metadaten: try leseMetadaten(sd),
        serieID: sd.serieID,
        wirksamAb: try Kalendertag(ausUTCDatum: sd.wirksamAb),
        wirksamBis: try sd.wirksamBis.map { try Kalendertag(ausUTCDatum: $0) },
        intervall: intervall,
        anker: try leseAnker(sd),
        vorlage: vorlage
    )
}

/// Schreibt die Fachfelder von `version` in `sd`.
func schreibeFachfelder(_ sd: SDWiederholungsRegelVersion, _ version: WiederholungsRegelVersion) {
    sd.serieID = version.serieID
    sd.wirksamAb = version.wirksamAb.alsUTCDatum()
    sd.wirksamBis = version.wirksamBis?.alsUTCDatum()
    sd.intervallEinheit = schreibeEinheit(version.intervall.einheit)
    sd.intervallVielfaches = version.intervall.vielfaches
    schreibeAnker(sd, version.anker)
    sd.vorlageBetragCent = version.vorlage.betrag.cent
    sd.vorlageWaehrungscode = Geldbetrag.waehrung
    sd.vorlageKategorieID = version.vorlage.kategorieID
    sd.vorlageUnterkategorieID = version.vorlage.unterkategorieID
    sd.vorlageHaendlerID = version.vorlage.haendlerID
    sd.vorlageZahlungsquelleID = version.vorlage.zahlungsquelleID
    sd.vorlageNotiz = version.vorlage.notiz
}
