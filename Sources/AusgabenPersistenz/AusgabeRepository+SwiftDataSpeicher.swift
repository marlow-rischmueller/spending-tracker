import AusgabenDomain
import Foundation
import SwiftData

extension SwiftDataSpeicher: AusgabeRepository {
    /// Nicht `private`: Wird auch von `AusgabeErfassung+SwiftDataSpeicher.swift` wiederverwendet, das
    /// eine Ausgabe und optional einen neuen Händler gemeinsam in einer Transaktion schreibt.
    func zeile(ausgabeID id: UUID) throws -> SDAusgabe? {
        var deskriptor = FetchDescriptor<SDAusgabe>(predicate: #Predicate { $0.id == id })
        deskriptor.fetchLimit = 1
        return try context.fetch(deskriptor).first
    }

    public func finden(id: UUID) async throws -> Ausgabe? {
        try zeile(ausgabeID: id).map(domaene)
    }

    @discardableResult
    public func speichern(_ ausgabe: Ausgabe, heute: Kalendertag) async throws -> Ausgabe {
        let bestehendeZeile = try zeile(ausgabeID: ausgabe.metadaten.id)
        let bestehendeMetadaten = try bestehendeZeile.map(leseMetadaten)
        do {
            let neueMetadaten = try metadatenFuerSchreiben(
                id: ausgabe.metadaten.id,
                bestehend: bestehendeMetadaten,
                heute: heute
            )
            let zielZeile = bestehendeZeile ?? neueLeereAusgabeZeile(id: ausgabe.metadaten.id)
            schreibeFachfelder(zielZeile, ausgabe)
            schreibeMetadaten(zielZeile, neueMetadaten)
            try sichernMitRollback()
            return ausgabe.mitMetadaten(neueMetadaten)
        } catch {
            context.rollback()
            throw error
        }
    }

    /// Nicht `private`: Wird auch von `AusgabeErfassung+SwiftDataSpeicher.swift` wiederverwendet.
    func neueLeereAusgabeZeile(id: UUID) -> SDAusgabe {
        let neue = SDAusgabe(
            id: id,
            erstelltAm: .distantPast,
            geaendertAm: .distantPast,
            revision: 0,
            geraeteID: UUID(),
            betragCent: 0,
            waehrungscode: Geldbetrag.waehrung,
            datum: .distantPast,
            kategorieID: UUID(),
            unterkategorieID: nil,
            haendlerID: nil,
            zahlungsquelleID: nil,
            notiz: nil,
            herkunft: "manuell",
            geloeschtAm: nil
        )
        context.insert(neue)
        return neue
    }

    /// Löscht die `SDAusgabe`-Zeile endgültig und legt im selben Speichervorgang eine `SDGrabstein`-
    /// Zeile an (P6, ADR-009 §4.3 „endgültiges Löschen" ist eine lokale fachliche Änderung). Prüft
    /// `geloeschtAm != nil` **vor** jeder Kontextmutation (Muster identisch zu
    /// `ErsteinrichtungAbschluss`/`AusgabeErfassung`), berechnet die neue Änderungskennung über
    /// `metadatenFuerSchreiben(...)` (gemeinsamer Installationszustand-Zähler), löscht die
    /// `SDAusgabe`-Zeile, legt die `SDGrabstein`-Zeile an, genau ein `sichernMitRollback()`.
    @discardableResult
    public func endgueltigLoeschen(ausgabeID: UUID, heute: Kalendertag) async throws -> Grabstein {
        guard let ausgabeZeile = try zeile(ausgabeID: ausgabeID) else {
            throw PapierkorbFehler.nichtGefunden
        }
        guard ausgabeZeile.geloeschtAm != nil else {
            throw PapierkorbFehler.nichtImPapierkorb
        }
        let bestehendeMetadaten = try leseMetadaten(ausgabeZeile)
        do {
            let neueMetadaten = try metadatenFuerSchreiben(
                id: ausgabeID,
                bestehend: bestehendeMetadaten,
                heute: heute
            )
            context.delete(ausgabeZeile)
            let grabsteinZeile = neueLeereGrabsteinZeile(id: ausgabeID)
            let grabstein = Grabstein(
                id: ausgabeID,
                entitaetsTyp: .ausgabe,
                aenderungskennung: neueMetadaten.aenderungskennung
            )
            schreibeFachfelder(grabsteinZeile, grabstein)
            try sichernMitRollback()
            return grabstein
        } catch {
            context.rollback()
            throw error
        }
    }

    // MARK: - Suche (F-17, F-20, UC-09)

    public func suchen(
        _ filter: AusgabenFilter,
        sortierung: AusgabenSortierung,
        limit: Int?
    ) async throws -> [Ausgabe] {
        let geprueftesLimit = try AusgabenSuche.validiertesLimit(limit)
        guard geprueftesLimit != 0 else { return [] }

        // Nur der Papierkorb-Filter wird als SQL-Prädikat formuliert: Er ist immer aktiv und
        // halbiert die geladene Menge im Regelfall (aktive Ausgaben vs. Papierkorb). Alle übrigen
        // Filterfelder werden danach in Swift angewendet, statt sie in ein einziges großes
        // `#Predicate`-Prädikat zu verschachteln – ein Versuch, alle Felder in einem Ausdruck zu
        // kombinieren, sprengt die Typprüfzeit des Makros bei dieser Anzahl optionaler Bedingungen
        // (vom Compiler gemeldeter Zeitüberschreitungsfehler). Bei 25.000 Ausgaben bleibt das
        // Nachfiltern eines bereits um den Papierkorb reduzierten Arrays in Swift klar innerhalb des
        // K14-Zielwerts (gefilterte Listenabfrage unter 100 ms) – eine SQL-Vorfilterung je Feld ist
        // eine mögliche spätere Optimierung (P9/P11), keine Voraussetzung für Korrektheit.
        let nurPapierkorb = filter.nurPapierkorb
        var treffer = try context.fetch(
            FetchDescriptor<SDAusgabe>(
                predicate: #Predicate<SDAusgabe> { nurPapierkorb ? $0.geloeschtAm != nil : $0.geloeschtAm == nil }
            )
        )

        if let kategorieID = filter.kategorieID {
            treffer = treffer.filter { $0.kategorieID == kategorieID }
        }
        if let unterkategorieID = filter.unterkategorieID {
            treffer = treffer.filter { $0.unterkategorieID == unterkategorieID }
        }
        if let haendlerID = filter.haendlerID {
            treffer = treffer.filter { $0.haendlerID == haendlerID }
        }
        if let zahlungsquelleID = filter.zahlungsquelleID {
            treffer = treffer.filter { $0.zahlungsquelleID == zahlungsquelleID }
        }
        if let zeitraum = filter.zeitraum {
            let start = zeitraum.start.alsUTCDatum()
            let ende = zeitraum.ende.alsUTCDatum()
            treffer = treffer.filter { $0.datum >= start && $0.datum <= ende }
        }
        if let herkunft = filter.herkunft {
            let rohwert = rohwertHerkunft(herkunft)
            treffer = treffer.filter { $0.herkunft == rohwert }
        }
        if let volltext = AusgabenSuche.normalisierterVolltext(filter.volltext) {
            let suchtext = volltext.lowercased()
            let haendlerNamenNachID = try haendlerNamenNachID()
            treffer = treffer.filter { zeile in
                let notizTrifft = zeile.notiz?.lowercased().contains(suchtext) ?? false
                let haendlerTrifft =
                    zeile.haendlerID
                    .flatMap { haendlerNamenNachID[$0] }?
                    .lowercased()
                    .contains(suchtext) ?? false
                return notizTrifft || haendlerTrifft
            }
        }

        sortiereMitTieBreak(&treffer, nach: sortierung)

        if let geprueftesLimit {
            treffer = Array(treffer.prefix(geprueftesLimit))
        }
        return try treffer.map(domaene)
    }

    /// Baut den Nachschlage-Index für die Volltextsuche. `uniquingKeysWith:` statt
    /// `uniqueKeysWithValues:`, weil das Schema absichtlich keine `@Attribute(.unique)`-Zusicherung
    /// auf `id` trägt (ADR-004 §4, CloudKit-Tauglichkeit) – eine doppelte ID darf hier höchstens zu
    /// einem beliebig gewählten Namen führen, niemals zu einem Absturz.
    private func haendlerNamenNachID() throws -> [UUID: String] {
        let alleHaendler = try context.fetch(FetchDescriptor<SDHaendler>())
        return Dictionary(alleHaendler.map { ($0.id, $0.anzeigename) }, uniquingKeysWith: { erster, _ in erster })
    }
}

/// Bildet `Herkunft` auf den in `SDAusgabe.herkunft` persistierten Rohwert ab. Bewusst nicht über
/// `Herkunft`s `Codable`-Konformität, sondern eine feste, manuell gepflegte Zuordnung – siehe
/// `AusgabeMapping.swift`.
private func rohwertHerkunft(_ herkunft: Herkunft) -> String {
    switch herkunft {
    case .manuell: return "manuell"
    case .wiederkehrend: return "wiederkehrend"
    }
}

/// Sortiert `zeilen` nach `sortierung` inklusive der dokumentierten stabilen Sekundärsortierung nach
/// `id.uuidString` aufsteigend (`AusgabenSortierung`-Vertrag). Nach dem Laden in Swift statt über ein
/// SwiftData-`SortDescriptor`, weil `UUID` keine `SortDescriptor`-taugliche `Comparable`-Konformität
/// besitzt – der Tie-Break vergleicht stattdessen wie im Vertrag dokumentiert `id.uuidString`.
private func sortiereMitTieBreak(_ zeilen: inout [SDAusgabe], nach sortierung: AusgabenSortierung) {
    switch sortierung {
    case .datumAbsteigend:
        zeilen.sort { $0.datum != $1.datum ? $0.datum > $1.datum : $0.id.uuidString < $1.id.uuidString }
    case .datumAufsteigend:
        zeilen.sort { $0.datum != $1.datum ? $0.datum < $1.datum : $0.id.uuidString < $1.id.uuidString }
    case .betragAbsteigend:
        zeilen.sort {
            $0.betragCent != $1.betragCent ? $0.betragCent > $1.betragCent : $0.id.uuidString < $1.id.uuidString
        }
    case .betragAufsteigend:
        zeilen.sort {
            $0.betragCent != $1.betragCent ? $0.betragCent < $1.betragCent : $0.id.uuidString < $1.id.uuidString
        }
    }
}
