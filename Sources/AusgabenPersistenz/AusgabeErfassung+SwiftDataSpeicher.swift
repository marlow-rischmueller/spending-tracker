import AusgabenDomain
import Foundation
import SwiftData

/// SwiftData-Umsetzung von `AusgabeErfassung`.
///
/// Bereitet die Ausgabe-Zeile und – falls `neuerHaendler` übergeben wurde – die neue Händler-Zeile
/// im selben `ModelContext` vor, bevor **ein einziges** `sichernMitRollback()` beide gemeinsam
/// speichert: dieselbe Zusicherung wie bei jeder einzelnen `speichern(_:heute:)`-Methode
/// (Typdokumentation `SwiftDataSpeicher`), hier über zwei Entitäten hinweg. Schlägt das eine
/// `save()` fehl, rollt `context.rollback()` sowohl die neue Händler-Zeile als auch die
/// Ausgabe-Zeile (und die fortgeschriebene `SDInstallationszustand`-Zeile) gemeinsam zurück – es
/// kann nie nur eine der beiden Entitäten übrig bleiben. Analog zu
/// `ErsteinrichtungAbschluss+SwiftDataSpeicher.swift` (P4-Nachbesserung), hier auf genau zwei
/// Entitäten statt einer variablen Menge zugeschnitten.
extension SwiftDataSpeicher: AusgabeErfassung {
    @discardableResult
    public func speichern(_ ausgabe: Ausgabe, neuerHaendler: Haendler?, heute: Kalendertag) async throws -> Ausgabe {
        if let neuerHaendler {
            guard ausgabe.haendlerID == neuerHaendler.metadaten.id else {
                throw AusgabeErfassungFehler.haendlerIDStimmtNichtUeberein
            }
            // `neuerHaendler` muss laut Vertrag stets eine Neuanlage sein: `id` trägt aus
            // CloudKit-Gründen bewusst kein `.unique`-Attribut (SchemaV3.swift), ohne diese Prüfung
            // entstünden bei einem Aufruf mit bereits vergebener ID stillschweigend zwei
            // `SDHaendler`-Zeilen mit identischer ID.
            guard try zeile(haendlerID: neuerHaendler.metadaten.id) == nil else {
                throw AusgabeErfassungFehler.haendlerExistiertBereits
            }
            // Zweiter Schreibpfad für `SDHaendler` neben `HaendlerRepository.speichern(...)` – die
            // referentielle Prüfung der Standardkategorie (E-1) muss deshalb auch hier stattfinden,
            // sonst wäre sie über diesen Pfad umgehbar. Relevant wird das mit E-2 (ein während der
            // Erfassung neu angelegter Händler übernimmt die dort gewählte Kategorie): Ohne die Prüfung
            // entstünde bei einer zwischenzeitlich gelöschten Kategorie eine hängende Referenz, deren
            // Händler sich anschließend nicht mehr speichern ließe.
            //
            // Wie dort **vor** jeder Kontextmutation und vor jeder Metadatenvergabe, damit ein rein
            // fachlicher Fehler weder eine Zeile noch den Installationszähler berührt.
            if let standardKategorieID = neuerHaendler.standardKategorieID {
                guard try zeile(kategorieID: standardKategorieID) != nil else {
                    throw HaendlerSpeichernFehler.standardKategorieUnbekannt
                }
            }
        }

        let bestehendeAusgabeZeile = try zeile(ausgabeID: ausgabe.metadaten.id)
        let bestehendeAusgabeMetadaten = try bestehendeAusgabeZeile.map(leseMetadaten)

        do {
            // Händler zuerst, damit die Vergabereihenfolge der Änderungskennungen der fachlichen
            // Reihenfolge entspricht (Händler entsteht, bevor die Ausgabe ihn referenziert) – nicht
            // fachlich erforderlich (beide erhalten ohnehin eigenständige Revisionen desselben
            // Installationszustands, wie bei `ErsteinrichtungAbschluss`), aber die naheliegendste
            // Lesart.
            if let neuerHaendler {
                let haendlerMetadaten = try metadatenFuerSchreiben(
                    id: neuerHaendler.metadaten.id,
                    bestehend: nil,
                    heute: heute
                )
                let haendlerZeile = neueLeereHaendlerZeile(id: neuerHaendler.metadaten.id)
                schreibeFachfelder(haendlerZeile, neuerHaendler)
                schreibeMetadaten(haendlerZeile, haendlerMetadaten)
            }

            let ausgabeMetadaten = try metadatenFuerSchreiben(
                id: ausgabe.metadaten.id,
                bestehend: bestehendeAusgabeMetadaten,
                heute: heute
            )
            let ausgabeZeile = bestehendeAusgabeZeile ?? neueLeereAusgabeZeile(id: ausgabe.metadaten.id)
            schreibeFachfelder(ausgabeZeile, ausgabe)
            schreibeMetadaten(ausgabeZeile, ausgabeMetadaten)

            try sichernMitRollback()
            return ausgabe.mitMetadaten(ausgabeMetadaten)
        } catch {
            context.rollback()
            throw error
        }
    }
}
