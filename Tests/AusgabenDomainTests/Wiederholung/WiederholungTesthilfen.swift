import AusgabenDomain
import Foundation

/// Gemeinsame Konstruktionshelfer für die P7-Testsuiten (analog `Entitaeten/Testhilfen.swift`).
func testSerie(
    erzeugungAb: Kalendertag,
    beendetAm: Kalendertag? = nil,
    name: String? = nil
) throws -> WiederholungsSerie {
    WiederholungsSerie(metadaten: try testMetadaten(), name: name, erzeugungAb: erzeugungAb, beendetAm: beendetAm)
}

func testVersion(
    serieID: UUID,
    wirksamAb: Kalendertag,
    wirksamBis: Kalendertag? = nil,
    intervall: Wiederholungsintervall,
    anker: Terminanker?,
    betragCent: Int64 = 999,
    kategorieID: UUID = UUID()
) throws -> WiederholungsRegelVersion {
    try WiederholungsRegelVersion(
        metadaten: try testMetadaten(),
        serieID: serieID,
        wirksamAb: wirksamAb,
        wirksamBis: wirksamBis,
        intervall: intervall,
        anker: anker,
        vorlage: WiederholungsVorlage(betrag: try Geldbetrag(cent: betragCent), kategorieID: kategorieID)
    )
}

func testPause(serieID: UUID, von: Kalendertag, bis: Kalendertag?) throws -> Wiederholungspause {
    try Wiederholungspause(metadaten: try testMetadaten(), serieID: serieID, von: von, bis: bis)
}

func tag(_ jahr: Int, _ monat: Int, _ tag: Int) throws -> Kalendertag {
    try Kalendertag(jahr: jahr, monat: monat, tag: tag)
}

func monatlich(vielfaches: Int = 1) throws -> Wiederholungsintervall {
    try Wiederholungsintervall(einheit: .monate, vielfaches: vielfaches)
}
