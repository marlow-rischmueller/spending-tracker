import Foundation

/// Legt beim ersten Start die Standardkategorien an (F-01).
///
/// „Erster Start" wird bewusst nicht über ein eigenes, persistiertes Flag erkannt, sondern über einen
/// leeren Kategorienbestand: Ein zusätzliches Flag müsste bei jeder Bestandsleerung (z. B. vollständige
/// Wiederherstellung, ADR-007) separat mitgepflegt werden, während „keine einzige Kategorie vorhanden"
/// bereits das ist, was die App tatsächlich zum Erfassen einer Ausgabe fehlt – unabhängig davon, ob es
/// sich um eine echte Erstinstallation oder einen anschließend geleerten Bestand handelt. Der überspringbare
/// Ablauf aus F-01 ruft dieselbe Methode auf wie ein „Überspringen": Beide Pfade legen dieselben
/// Standardkategorien an, der Ablauf unterscheidet sich nur darin, ob die Person zusätzlich Zahlungsquellen
/// einträgt (Aufgabe der App-Schicht, nicht dieses Dienstes).
public struct StammdatenEinrichtung: Sendable {
    private let kategorieRepository: KategorieRepository

    public init(kategorieRepository: KategorieRepository) {
        self.kategorieRepository = kategorieRepository
    }

    /// Legt die Standardkategorien an, sofern noch keine einzige Kategorie existiert. Bei bereits
    /// vorhandenem Bestand ein reines No-op – idempotent, damit ein wiederholter Aufruf (z. B. erneuter
    /// App-Start vor Abschluss der Einrichtung) keine Duplikate erzeugt.
    ///
    /// - Returns: Die neun neu angelegten Kategorien in Anlegereihenfolge, oder der unveränderte
    ///   bestehende Bestand, falls bereits Kategorien vorhanden waren.
    @discardableResult
    public func standardkategorienSicherstellen(heute: Kalendertag) async throws -> [Kategorie] {
        let bestehende = try await kategorieRepository.alle(einschliesslichArchivierter: true)
        guard bestehende.isEmpty else { return bestehende }

        var angelegt: [Kategorie] = []
        for (index, eintrag) in StandardKategorien.alle.enumerated() {
            let kategorie = try Kategorie(
                metadaten: .neuAngelegt(heute: heute),
                name: eintrag.name,
                symbol: eintrag.symbol,
                sortierung: index,
                istSystemkategorie: eintrag.istSystemkategorie
            )
            angelegt.append(try await kategorieRepository.speichern(kategorie, heute: heute))
        }
        return angelegt
    }
}
