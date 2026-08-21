import AusgabenDomain
import Foundation
import SwiftData

/// SwiftData-Umsetzung von `WiederholungsErzeugung`.
///
/// **Entscheidung 7 der P7-Akzeptanzmatrix – ein vollständiger Erzeugungslauf ist eine einzige
/// Transaktion über alle betroffenen Serien, nicht pro Serie atomar:** Lädt `alle()` Serien und je
/// Serie ihre Versionen/Pausen/Vorkommnisse, berechnet je Serie über
/// `WiederholungsFaelligkeitsberechnung.faelligeTermine(...)` die fehlenden Termine, bereitet **alle**
/// daraus entstehenden `SDAusgabe`-/`SDWiederholungsVorkommnis`-Zeilen aller Serien im selben
/// `ModelContext` vor und ruft danach **ein einziges** `sichernMitRollback()` für den gesamten Lauf
/// auf (Invariante 13). Ein Fehler an beliebiger Stelle – unabhängig davon, bei welcher Serie er
/// auftritt – hinterlässt keinen Teilbestand für irgendeine Serie dieses Laufs.
///
/// Wird ausschließlich über `WiederholungsErzeugungsLauf` aufgerufen (Entscheidung 8) – diese
/// Implementierung kennt die Laufsperre selbst nicht.
extension SwiftDataSpeicher: WiederholungsErzeugung {
    public func vollstaendigenLaufDurchfuehren(heute: Kalendertag) async throws -> WiederholungsErzeugungsErgebnis {
        let alleSerien = try context.fetch(FetchDescriptor<SDWiederholungsSerie>()).map(domaene)
        do {
            var neueAusgabenJeSerie: [UUID: [Ausgabe]] = [:]
            for serie in alleSerien {
                let serieID = serie.metadaten.id
                let versionen =
                    try context.fetch(
                        FetchDescriptor<SDWiederholungsRegelVersion>(predicate: #Predicate { $0.serieID == serieID })
                    )
                    .map(domaene)
                    .sorted { $0.wirksamAb < $1.wirksamAb }
                guard !versionen.isEmpty else { continue }

                let pausen =
                    try context.fetch(
                        FetchDescriptor<SDWiederholungspause>(predicate: #Predicate { $0.serieID == serieID })
                    )
                    .map(domaene)
                let vorhandeneVorkommnisZeilen = try context.fetch(
                    FetchDescriptor<SDWiederholungsVorkommnis>(predicate: #Predicate { $0.serieID == serieID })
                )
                let bereitsVorhanden = Set(
                    try vorhandeneVorkommnisZeilen.map { try Kalendertag(ausUTCDatum: $0.faelligkeitsdatum) }
                )

                let faelligeTermine = WiederholungsFaelligkeitsberechnung.faelligeTermine(
                    serie: serie,
                    versionen: versionen,
                    pausen: pausen,
                    bereitsVorhanden: bereitsVorhanden,
                    bis: heute
                )
                guard !faelligeTermine.isEmpty else { continue }

                var neueAusgaben: [Ausgabe] = []
                for termin in faelligeTermine {
                    let ausgabeMetadaten = try metadatenFuerSchreiben(id: UUID(), bestehend: nil, heute: heute)
                    let ausgabe = try Ausgabe(
                        metadaten: ausgabeMetadaten,
                        betrag: termin.inhaltsVersion.vorlage.betrag,
                        datum: termin.datum,
                        heute: heute,
                        kategorieID: termin.inhaltsVersion.vorlage.kategorieID,
                        unterkategorieID: termin.inhaltsVersion.vorlage.unterkategorieID,
                        haendlerID: termin.inhaltsVersion.vorlage.haendlerID,
                        zahlungsquelleID: termin.inhaltsVersion.vorlage.zahlungsquelleID,
                        notiz: termin.inhaltsVersion.vorlage.notiz,
                        herkunft: .wiederkehrend
                    )
                    let ausgabeZeile = neueLeereAusgabeZeile(id: ausgabeMetadaten.id)
                    schreibeFachfelder(ausgabeZeile, ausgabe)
                    schreibeMetadaten(ausgabeZeile, ausgabeMetadaten)

                    let vorkommnisMetadaten = try metadatenFuerSchreiben(id: UUID(), bestehend: nil, heute: heute)
                    let vorkommnis = try WiederholungsVorkommnis(
                        metadaten: vorkommnisMetadaten,
                        serieID: serieID,
                        faelligkeitsdatum: termin.datum,
                        status: .erzeugt,
                        erzeugendeVersionID: termin.inhaltsVersion.metadaten.id,
                        ausgabeID: ausgabeMetadaten.id,
                        istAusnahme: false
                    )
                    let vorkommnisZeile = neueLeereVorkommnisZeile(id: vorkommnisMetadaten.id)
                    schreibeFachfelder(vorkommnisZeile, vorkommnis)
                    schreibeMetadaten(vorkommnisZeile, vorkommnisMetadaten)

                    neueAusgaben.append(ausgabe)
                }
                neueAusgabenJeSerie[serieID] = neueAusgaben
            }
            try sichernMitRollback()
            return WiederholungsErzeugungsErgebnis(neueAusgabenJeSerie: neueAusgabenJeSerie)
        } catch {
            context.rollback()
            throw error
        }
    }
}
