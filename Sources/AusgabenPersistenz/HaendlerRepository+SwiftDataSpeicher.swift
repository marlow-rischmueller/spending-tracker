import AusgabenDomain
import Foundation
import SwiftData

extension SwiftDataSpeicher: HaendlerRepository {
    /// Nicht `private`: Wird auch von `AusgabeErfassung+SwiftDataSpeicher.swift` genutzt, um vor der
    /// Neuanlage eines Händlers zu prüfen, dass dessen ID nicht bereits vergeben ist (`id` trägt aus
    /// CloudKit-Gründen bewusst kein `.unique`-Attribut, siehe `SchemaV3.swift`).
    func zeile(haendlerID id: UUID) throws -> SDHaendler? {
        var deskriptor = FetchDescriptor<SDHaendler>(predicate: #Predicate { $0.id == id })
        deskriptor.fetchLimit = 1
        return try context.fetch(deskriptor).first
    }

    public func finden(id: UUID) async throws -> Haendler? {
        try zeile(haendlerID: id).map(domaene)
    }

    @discardableResult
    public func speichern(_ haendler: Haendler, heute: Kalendertag) async throws -> Haendler {
        // Referentielle Integrität der Standardkategorie liegt in der Repository-Schicht, nicht in der
        // Datenbank (E-1, ADR-004 §4: kein harter Fremdschlüssel im Schema). Vor jeder Kontextmutation
        // geprüft, damit ein Verstoß den Installationszustand nicht berührt – dieselbe Reihenfolge wie
        // die Namensprüfung in `UnterkategorieRepository.speichern(_:heute:)`.
        if let standardKategorieID = haendler.standardKategorieID {
            guard try zeile(kategorieID: standardKategorieID) != nil else {
                throw HaendlerSpeichernFehler.standardKategorieUnbekannt
            }
        }

        let bestehendeZeile = try zeile(haendlerID: haendler.metadaten.id)
        let bestehendeMetadaten = try bestehendeZeile.map(leseMetadaten)
        do {
            let neueMetadaten = try metadatenFuerSchreiben(
                id: haendler.metadaten.id,
                bestehend: bestehendeMetadaten,
                heute: heute
            )
            let zielZeile = bestehendeZeile ?? neueLeereHaendlerZeile(id: haendler.metadaten.id)
            schreibeFachfelder(zielZeile, haendler)
            schreibeMetadaten(zielZeile, neueMetadaten)
            try sichernMitRollback()
            return haendler.mitMetadaten(neueMetadaten)
        } catch {
            context.rollback()
            throw error
        }
    }

    /// Nicht `private`: Wird auch von `AusgabeErfassung+SwiftDataSpeicher.swift` wiederverwendet, das
    /// einen neu eingetragenen Händler und die zugehörige Ausgabe gemeinsam in einer Transaktion
    /// schreibt (`neuerHaendler` dort ist stets eine Neuanlage, nie eine Aktualisierung).
    func neueLeereHaendlerZeile(id: UUID) -> SDHaendler {
        let neue = SDHaendler(
            id: id,
            erstelltAm: .distantPast,
            geaendertAm: .distantPast,
            revision: 0,
            geraeteID: UUID(),
            anzeigename: "",
            standardKategorieID: nil,
            symbol: nil,
            logoFormat: nil,
            logoKantenlaenge: nil,
            logoByteGroesse: nil,
            logoPruefsumme: nil,
            archiviert: false
        )
        context.insert(neue)
        return neue
    }

    /// **P9.1 Schritt 10, Stopp-D-Nachbesserung:** Sortierschlüssel werden einmalig je Zeile in
    /// `HaendlerSortierschluessel`-Werte extrahiert (analog `sortiereMitTieBreak(_:nach:)` in
    /// `AusgabeRepository+SwiftDataSpeicher.swift`, K14-Entscheidung 16); sortiert wird ausschließlich
    /// dieses Werttyp-Array, die ursprünglichen `SDHaendler`-Zeilen werden anschließend per Permutation
    /// neu angeordnet. Grund: Die kontrollierte Stopp-D-Diagnose (D2-c,
    /// `docs/reviews/p9-1-schritt-10-replan.md`) maß für die zuvor hier verwendete direkte
    /// `.sorted { $0.anzeigename ... }`-Fassung (wiederholter `@Model`-Zugriff während der
    /// `O(n log n)`-Vergleiche) ~16,9 ms bei 300 Händlern – mehr als das Doppelte des reinen
    /// SwiftData-Fetches selbst (D2-a, ~6,4 ms). Vertrag unverändert: `anzeigename` aufsteigend, bei
    /// Gleichstand `id.uuidString` aufsteigend, identisch für archivierte und aktive Händler.
    public func alle(einschliesslichArchivierter: Bool) async throws -> [Haendler] {
        var zeilen =
            try context.fetch(FetchDescriptor<SDHaendler>())
            .filter { einschliesslichArchivierter || !$0.archiviert }
        sortiereHaendlerMitTieBreak(&zeilen)
        return try zeilen.map(domaene)
    }

    public func vorschlaege(fuerEingabe text: String) async throws -> [Haendler] {
        let normalisierteEingabe = Haendler.normalisiert(text)
        let alleZeilen = try context.fetch(FetchDescriptor<SDHaendler>())
        return
            try alleZeilen
            .filter { !$0.archiviert && Haendler.normalisiert($0.anzeigename).contains(normalisierteEingabe) }
            .sorted {
                $0.anzeigename != $1.anzeigename ? $0.anzeigename < $1.anzeigename : $0.id.uuidString < $1.id.uuidString
            }
            .map(domaene)
    }

    public func loeschen(haendlerID: UUID) async throws {
        guard let zielZeile = try zeile(haendlerID: haendlerID) else { return }
        let referenziert = try zeileExistiert(
            FetchDescriptor<SDAusgabe>(predicate: #Predicate { $0.haendlerID == haendlerID })
        )
        guard !referenziert else { throw StammdatenLoeschFehler.nochReferenziert }
        context.delete(zielZeile)
        try sichernMitRollback()
    }
}

/// Sortierschlüssel als reiner Werttyp – siehe `sortiereHaendlerMitTieBreak(_:)` für die Begründung.
/// Ausschließlich für `alle(einschliesslichArchivierter:)` verwendet (P9.1 Schritt 10,
/// Stopp-D-Nachbesserung); `vorschlaege(fuerEingabe:)` bleibt unverändert, da dort keine Messung
/// eine relevante Kostenstelle belegt hat.
private struct HaendlerSortierschluessel {
    let index: Int
    let anzeigename: String
    let idString: String
}

/// Sortiert `zeilen` nach `anzeigename` aufsteigend mit stabilem Tie-Break nach `id.uuidString`
/// aufsteigend – exakt derselbe Vertrag wie zuvor, nur ohne wiederholten `@Model`-Zugriff während der
/// `O(n log n)`-Vergleiche eines vollständigen Sortiervorgangs.
private func sortiereHaendlerMitTieBreak(_ zeilen: inout [SDHaendler]) {
    let urspruenglich = zeilen
    var schluessel = urspruenglich.enumerated().map { index, zeile in
        HaendlerSortierschluessel(index: index, anzeigename: zeile.anzeigename, idString: zeile.id.uuidString)
    }
    schluessel.sort {
        $0.anzeigename != $1.anzeigename ? $0.anzeigename < $1.anzeigename : $0.idString < $1.idString
    }
    zeilen = schluessel.map { urspruenglich[$0.index] }
}
