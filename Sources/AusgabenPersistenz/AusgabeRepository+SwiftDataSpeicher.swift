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

        var treffer = try gefilterteZeilen(filter)
        sortiereMitTieBreak(&treffer, nach: sortierung)

        if let geprueftesLimit {
            treffer = Array(treffer.prefix(geprueftesLimit))
        }
        return try domaene(treffer)
    }

    /// Schritt-11-K14-Gegenmaßnahme (Variante A, `docs/reviews/p9-1-schritt-11-replan.md` Abschnitt
    /// 7.4): sortierungs- und limitfreier Lesepfad für reihenfolgeunabhängige Aggregatsverbraucher
    /// (`AuswertungenLadezustand`). Ruft dieselbe `gefilterteZeilen(_:)` wie `suchen(...)` auf – siehe
    /// dort für die Begründung der gemeinsamen Extraktion – lässt aber die gesamte Sortiermaschinerie
    /// (Schlüssel-Extraktion, Sortierung, Permutation) und die `limit`-Kürzung bewusst aus.
    public func ausgabenOhneReihenfolge(_ filter: AusgabenFilter) async throws -> [Ausgabe] {
        try domaene(try gefilterteZeilen(filter))
    }

    /// Gemeinsame Fetch- und Filterkette für `suchen(...)` und `ausgabenOhneReihenfolge(...)`
    /// (Schritt-11-K14-Gegenmaßnahme, Opus-Review-Befund B-3): Zwei getrennte Filterimplementierungen
    /// wären die wahrscheinlichste Fehlerquelle einer solchen Änderung – ein stilles Auseinanderlaufen
    /// bräche Invariante I-13/UC-09 (ein Posten könnte z. B. in „Größte Ausgaben" erscheinen, der in
    /// der Gesamtsumme der Auswertung fehlt). Enthält ausschließlich das SQL-Prädikat und alle
    /// nachgelagerten Swift-`.filter`-Anwendungen; weder Sortierung noch `limit` gehören hierher – die
    /// bleiben ausschließlich in `suchen(...)`.
    private func gefilterteZeilen(_ filter: AusgabenFilter) throws -> [SDAusgabe] {
        // Papierkorb- und Zeitraum-Filter werden gemeinsam als ein SQL-Prädikat formuliert (P9,
        // K14-Nachbesserung): Der Papierkorb-Filter ist immer aktiv, der Zeitraum ist bei einer
        // typischen Auswertungs-/Listenabfrage (ein Monat oder Jahr von mehreren Jahren Bestand) die
        // mit Abstand wirksamste Eingrenzung, *bevor* SwiftData überhaupt Objekte materialisiert.
        // Alle übrigen Filterfelder bleiben in Swift, statt sie ebenfalls ins `#Predicate`
        // aufzunehmen – ein Versuch, alle Felder in einem Ausdruck zu kombinieren, sprengt die
        // Typprüfzeit des Makros bei dieser Anzahl optionaler Bedingungen (vom Compiler gemeldeter
        // Zeitüberschreitungsfehler); zwei Bedingungen (Papierkorb + Zeitraum) bleiben dagegen
        // unproblematisch.
        //
        // Ohne diese Vorfilterung maß die K14-Leistungssuite (`AuswertungsPerformanceTests`) gegen den
        // 25.000-Ausgaben-Referenzbestand einen Median von rund 790 ms für eine auf einen Monat und
        // eine Kategorie eingeschränkte Abfrage sowie rund 1,3 s für ein Jahres-Auswertungsaggregat –
        // beide deutlich über den K14-Zielwerten (100 ms bzw. 250 ms). Grund: `context.fetch(...)`
        // materialisierte immer alle ~25.000 nicht gelöschten Zeilen als `SDAusgabe`-Objekte, bevor
        // Swift danach filterte. Mit dem Zeitraum bereits im SQL-Prädikat materialisiert SwiftData nur
        // die tatsächlich im Zeitraum liegenden Zeilen (bei einem Monat auf 5 Jahre Bestand ca. 1/60
        // der Menge).
        let nurPapierkorb = filter.nurPapierkorb
        var treffer: [SDAusgabe]
        if let zeitraum = filter.zeitraum {
            let start = zeitraum.start.alsUTCDatum()
            let ende = zeitraum.ende.alsUTCDatum()
            treffer = try context.fetch(
                FetchDescriptor<SDAusgabe>(
                    predicate: #Predicate<SDAusgabe> {
                        (nurPapierkorb ? $0.geloeschtAm != nil : $0.geloeschtAm == nil) && $0.datum >= start
                            && $0.datum <= ende
                    }
                )
            )
        } else {
            treffer = try context.fetch(
                FetchDescriptor<SDAusgabe>(
                    predicate: #Predicate<SDAusgabe> { nurPapierkorb ? $0.geloeschtAm != nil : $0.geloeschtAm == nil }
                )
            )
        }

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

        return treffer
    }

    // MARK: - Existenzprüfung (F-20, Opus-Review-Befund N-1/I-1, P9-Nachbesserung Runde 2)

    /// SQL-eingegrenzter Existenzpfad statt `suchen(AusgabenFilter(), limit: 1)`: `fetchLimit = 1` auf
    /// dem `FetchDescriptor` selbst (nicht ein nachträgliches Swift-`prefix(1)` nach vollständigem
    /// Fetch wie in `suchen(...)`) übersetzt SwiftData in ein echtes SQL `LIMIT 1` – es wird höchstens
    /// eine Zeile materialisiert, ohne `SortDescriptor` sortiert SwiftData überhaupt nicht, und ohne
    /// `domaene(_:)`-Aufruf wird nicht auf `Ausgabe` gemappt. Ersetzt den zuvor hier verwendeten Aufruf
    /// `suchen(AusgabenFilter(), sortierung: .datumAbsteigend, limit: 1)`, der auf dem
    /// 25.000-Ausgaben-Referenzbestand einen Median von ~790 ms maß (voller Tabellen-Fetch plus volle
    /// Sortierung vor der nachträglichen `limit`-Kürzung) statt < 100 ms für diesen Fall.
    public func gibtEsAktiveAusgabe() async throws -> Bool {
        var deskriptor = FetchDescriptor<SDAusgabe>(predicate: #Predicate<SDAusgabe> { $0.geloeschtAm == nil })
        deskriptor.fetchLimit = 1
        return try !context.fetch(deskriptor).isEmpty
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
/// Sortierschlüssel als reiner Werttyp – siehe `sortiereMitTieBreak(_:nach:)` für die Begründung.
private struct Sortierschluessel {
    let index: Int
    let datum: Date
    let betragCent: Int64
    let idString: String
}

/// Sortiert `zeilen` nach `sortierung` inklusive stabilem UUID-Tie-Break (`AusgabenSortierung`-Vertrag,
/// unverändert).
///
/// **P9, K14-Nachtrag (Akzeptanzmatrix Entscheidung 16):** Die Sortierschlüssel werden einmalig je
/// Zeile in `Sortierschluessel`-Werte extrahiert; sortiert wird ausschließlich dieses Werttyp-Array,
/// die ursprünglichen `SDAusgabe`-Zeilen werden anschließend per Permutation entsprechend neu
/// angeordnet. Grund: Eine frühere Fassung sortierte direkt über einen Komparator, der bei jedem
/// Vergleich auf `datum`/`betragCent`/`id.uuidString` der `@Model`-Objekte zugriff – eine gezielte
/// Messung gegen den 25.000-Ausgaben-K14-Referenzbestand (`docs/reviews/p9-k14-variante-b-befund.md`
/// Abschnitt 8.3) zeigte, dass genau dieser wiederholte `@Model`-Zugriff während der
/// `O(n log n)`-Vergleiche eines vollständigen Sortiervorgangs die mit Abstand dominante Kostenstelle
/// des Jahres-Auswertungsaggregats war (~230 von ~443 ms), nicht der vorgelagerte SwiftData-Fetch.
/// Ein isolierter Prototyp (`docs/reviews/p9-k14-variante-e-befund.md`) belegte vor dieser Integration
/// sowohl die fachliche Gleichheit zur bisherigen Sortierung (alle vier Fälle inklusive Tie-Break und
/// `limit` an einer Tie-Grenze) als auch eine Reduktion der vollständigen Pipeline um rund 48 %.
private func sortiereMitTieBreak(_ zeilen: inout [SDAusgabe], nach sortierung: AusgabenSortierung) {
    let urspruenglich = zeilen
    var schluessel = urspruenglich.enumerated().map { index, zeile in
        Sortierschluessel(index: index, datum: zeile.datum, betragCent: zeile.betragCent, idString: zeile.id.uuidString)
    }
    switch sortierung {
    case .datumAbsteigend:
        schluessel.sort { $0.datum != $1.datum ? $0.datum > $1.datum : $0.idString < $1.idString }
    case .datumAufsteigend:
        schluessel.sort { $0.datum != $1.datum ? $0.datum < $1.datum : $0.idString < $1.idString }
    case .betragAbsteigend:
        schluessel.sort { $0.betragCent != $1.betragCent ? $0.betragCent > $1.betragCent : $0.idString < $1.idString }
    case .betragAufsteigend:
        schluessel.sort { $0.betragCent != $1.betragCent ? $0.betragCent < $1.betragCent : $0.idString < $1.idString }
    }
    zeilen = schluessel.map { urspruenglich[$0.index] }
}
