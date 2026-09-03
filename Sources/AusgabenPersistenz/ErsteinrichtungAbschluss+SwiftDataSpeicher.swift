import AusgabenDomain
import Foundation
import SwiftData

/// SwiftData-Umsetzung von `ErsteinrichtungAbschluss`.
///
/// Prüft die Idempotenzbedingung (kein bereits vorhandener Kategorienbestand) als fachliche
/// Vorbedingung **vor** jeder Kontextmutation – wie bei jeder anderen `loeschen(...)`-/`speichern(...)`-
/// Vorbedingungsprüfung in dieser Datei (`repository-vertraege.md`) – und damit in derselben
/// aktor-isolierten Operation wie das anschließende Schreiben. Ein separater, vorgelagerter
/// `KategorieRepository.alle(...)`-Aufruf durch den Aufrufer könnte hier keine Atomarität garantieren:
/// Zwischen einer solchen getrennten Prüfung und einem späteren, ebenfalls für sich isolierten
/// Schreibvorgang könnte ein zweiter, zeitgleicher Aufruf denselben leeren Bestand sehen und ebenfalls
/// schreiben – doppelte Standardkategorien. Da diese Methode beides in einem einzigen `await`-Aufruf
/// auf denselben Actor kapselt, kann kein anderer Aufruf desselben Actors dazwischentreten.
///
/// Bereitet danach alle Kategorien- und Zahlungsquellen-Zeilen sowie die fortgeschriebene
/// `SDInstallationszustand`-Zeile im selben `ModelContext` vor, bevor **genau ein** `sichernMitRollback()`
/// sie gemeinsam speichert – dieselbe Zusicherung wie bei jeder einzelnen `speichern(_:heute:)`-Methode
/// (Typdokumentation `SwiftDataSpeicher`), hier nur über mehrere Entitäten hinweg statt über eine
/// einzige. Schlägt der eine `save()` fehl, rollt `context.rollback()` sämtliche noch nicht gespeicherten
/// Einfügungen gemeinsam zurück: Es kann nie eine Teilmenge der Standardkategorien oder Zahlungsquellen
/// übrig bleiben.
extension SwiftDataSpeicher: ErsteinrichtungAbschluss {
    @discardableResult
    public func abschliessen(
        kategorien: [Kategorie],
        zahlungsquellen: [Zahlungsquelle],
        heute: Kalendertag
    ) async throws -> Bool {
        guard try !zeileExistiert(FetchDescriptor<SDKategorie>()) else { return false }
        do {
            for kategorie in kategorien {
                let neueMetadaten = try metadatenFuerSchreiben(
                    id: kategorie.metadaten.id,
                    bestehend: nil,
                    heute: heute
                )
                let zeile = neueLeereZeile(id: kategorie.metadaten.id)
                schreibeFachfelder(zeile, kategorie)
                schreibeMetadaten(zeile, neueMetadaten)
            }
            for zahlungsquelle in zahlungsquellen {
                let neueMetadaten = try metadatenFuerSchreiben(
                    id: zahlungsquelle.metadaten.id,
                    bestehend: nil,
                    heute: heute
                )
                let zeile = neueLeereZahlungsquelleZeile(id: zahlungsquelle.metadaten.id)
                schreibeFachfelder(zeile, zahlungsquelle)
                schreibeMetadaten(zeile, neueMetadaten)
            }
            // E-10/I-5: Der Ersteinrichtungsabschluss ist der dritte Schreibpfad für
            // Zahlungsquellen-Zeilen (neben `speichern(_:heute:)` und dem Import). Er läuft zwar nur
            // bei leerem Kategorienbestand, der Zahlungsquellen-Bestand kann dabei aber bereits
            // Zeilen enthalten – etwa nach einer vollständigen Wiederherstellung aus einer Datei ohne
            // Kategorien. Dieselbe Normalisierung in derselben Transaktion schließt aus, dass hier
            // eine zweite aktive Markierung entsteht.
            try standardMarkierungenNormalisieren(heute: heute)

            try sichernMitRollback()
            return true
        } catch {
            context.rollback()
            throw error
        }
    }
}
