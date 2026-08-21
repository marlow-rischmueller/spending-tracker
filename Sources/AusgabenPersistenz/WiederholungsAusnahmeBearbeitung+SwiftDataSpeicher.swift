import AusgabenDomain
import Foundation
import SwiftData

/// SwiftData-Umsetzung von `WiederholungsAusnahmeBearbeitung`.
///
/// Aktualisiert die `SDAusgabe`-Zeile und markiert die `SDWiederholungsVorkommnis`-Zeile im selben
/// `ModelContext`, bevor **ein einziges** `sichernMitRollback()` beide gemeinsam speichert
/// (Invariante 14).
extension SwiftDataSpeicher: WiederholungsAusnahmeBearbeitung {
    @discardableResult
    public func bearbeiten(
        ausgabe: Ausgabe,
        vorkommnisID: UUID,
        heute: Kalendertag
    ) async throws -> (ausgabe: Ausgabe, vorkommnis: WiederholungsVorkommnis) {
        guard let vorkommnisZeile = try zeile(vorkommnisID: vorkommnisID) else {
            throw WiederholungsAusnahmeBearbeitungFehler.vorkommnisNichtGefunden
        }
        guard vorkommnisZeile.ausgabeID == ausgabe.metadaten.id else {
            throw WiederholungsAusnahmeBearbeitungFehler.ausgabeVorkommnisInkonsistent
        }
        let bestehendeVorkommnis = try domaene(vorkommnisZeile)
        let aktualisiertesVorkommnis = bestehendeVorkommnis.alsAusnahmeMarkiert()

        let bestehendeAusgabeZeile = try zeile(ausgabeID: ausgabe.metadaten.id)
        let bestehendeAusgabeMetadaten = try bestehendeAusgabeZeile.map(leseMetadaten)

        do {
            let ausgabeMetadaten = try metadatenFuerSchreiben(
                id: ausgabe.metadaten.id,
                bestehend: bestehendeAusgabeMetadaten,
                heute: heute
            )
            let ausgabeZeile = bestehendeAusgabeZeile ?? neueLeereAusgabeZeile(id: ausgabe.metadaten.id)
            schreibeFachfelder(ausgabeZeile, ausgabe)
            schreibeMetadaten(ausgabeZeile, ausgabeMetadaten)

            let vorkommnisMetadaten = try metadatenFuerSchreiben(
                id: aktualisiertesVorkommnis.metadaten.id,
                bestehend: bestehendeVorkommnis.metadaten,
                heute: heute
            )
            schreibeFachfelder(vorkommnisZeile, aktualisiertesVorkommnis)
            schreibeMetadaten(vorkommnisZeile, vorkommnisMetadaten)

            try sichernMitRollback()
            return (ausgabe.mitMetadaten(ausgabeMetadaten), aktualisiertesVorkommnis.mitMetadaten(vorkommnisMetadaten))
        } catch {
            context.rollback()
            throw error
        }
    }
}
