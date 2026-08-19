import AusgabenDomain
import Foundation
import SwiftData

/// SwiftData-Umsetzung von `ImportSchreiber` (P6).
///
/// Beide Methoden nutzen ausschließlich bereits vorhandene, wiederverwendete Bausteine
/// (`schreibeFachfelder`, `schreibeMetadaten`, `sichernMitRollback`, `metadatenFuerSchreiben` nur für
/// den Zähler-Anteil) – keine neue generische Transaktionsabstraktion (siehe P6-Akzeptanzmatrix,
/// Nicht-Scope).
extension SwiftDataSpeicher: ImportSchreiber {
    /// Ersetzt den gesamten lokalen Bestand 1:1 durch `datei`: löscht alle Zeilen der sechs Entitäts-/
    /// Grabstein-Tabellen im Kontext, fügt den kompletten Dateiinhalt ein – Fachfelder über die
    /// bestehenden `schreibeFachfelder(_:_:)`-Funktionen, Metadaten über das bestehende, bereits
    /// generische `schreibeMetadaten(_:_:)` **mit der aus der Datei gelesenen `EntitaetsMetadaten`
    /// unverändert** (kein Aufruf von `Aenderungskennungsvergabe` – Invariante 5: der Modus vergleicht
    /// keine Fassungen, jede Fassung der Datei wird unverändert übernommen). Hebt danach
    /// `SDInstallationszustand.lokalerZaehler` auf `max(aktuell, höchste Revision in der Datei)` an,
    /// `geraeteID` bleibt unangetastet. Genau ein `sichernMitRollback()`.
    public func vollstaendigWiederherstellen(_ datei: SicherungsDatei, heute: Kalendertag) async throws {
        do {
            try loescheAlleZeilen(SDKategorie.self)
            try loescheAlleZeilen(SDUnterkategorie.self)
            try loescheAlleZeilen(SDHaendler.self)
            try loescheAlleZeilen(SDZahlungsquelle.self)
            try loescheAlleZeilen(SDAusgabe.self)
            try loescheAlleZeilen(SDGrabstein.self)

            for kategorie in datei.kategorien {
                let zeile = neueLeereZeile(id: kategorie.metadaten.id)
                schreibeFachfelder(zeile, kategorie)
                schreibeMetadaten(zeile, kategorie.metadaten)
            }
            for unterkategorie in datei.unterkategorien {
                let zeile = neueLeereUnterkategorieZeile(id: unterkategorie.metadaten.id)
                schreibeFachfelder(zeile, unterkategorie)
                schreibeMetadaten(zeile, unterkategorie.metadaten)
            }
            for haendler in datei.haendler {
                let zeile = neueLeereHaendlerZeile(id: haendler.metadaten.id)
                schreibeFachfelder(zeile, haendler)
                schreibeMetadaten(zeile, haendler.metadaten)
            }
            for zahlungsquelle in datei.zahlungsquellen {
                let zeile = neueLeereZahlungsquelleZeile(id: zahlungsquelle.metadaten.id)
                schreibeFachfelder(zeile, zahlungsquelle)
                schreibeMetadaten(zeile, zahlungsquelle.metadaten)
            }
            for ausgabe in datei.ausgaben {
                let zeile = neueLeereAusgabeZeile(id: ausgabe.metadaten.id)
                schreibeFachfelder(zeile, ausgabe)
                schreibeMetadaten(zeile, ausgabe.metadaten)
            }
            for grabstein in datei.ausgabenGrabsteine {
                let zeile = neueLeereGrabsteinZeile(id: grabstein.id)
                schreibeFachfelder(zeile, grabstein)
            }

            let installationszustandZeile = try installationszustandZeile()
            installationszustandZeile.lokalerZaehler = max(
                installationszustandZeile.lokalerZaehler, datei.hoechsteRevision())

            try sichernMitRollback()
        } catch {
            context.rollback()
            throw error
        }
    }

    /// Wendet den bereits vollständig aufgelösten `ZusammenfuehrungsSchreibplan` an – Upserts
    /// (find-or-create je Zeile, Fachfelder + Metadaten unverändert aus der Fassung), `ausgabenLoeschen`/
    /// `grabsteineLoeschen` als `context.delete(...)`, Grabstein-Upserts. Hebt `lokalerZaehler` auf
    /// `max(aktuell, plan.hoechsteGesehenRevision)` an. Genau ein `sichernMitRollback()`.
    public func zusammenfuehrenSchreiben(_ plan: ZusammenfuehrungsSchreibplan, heute: Kalendertag) async throws {
        do {
            for kategorie in plan.kategorien {
                let zeile = try zeile(kategorieID: kategorie.metadaten.id) ?? neueLeereZeile(id: kategorie.metadaten.id)
                schreibeFachfelder(zeile, kategorie)
                schreibeMetadaten(zeile, kategorie.metadaten)
            }
            for unterkategorie in plan.unterkategorien {
                let zeile =
                    try zeile(unterkategorieID: unterkategorie.metadaten.id)
                    ?? neueLeereUnterkategorieZeile(id: unterkategorie.metadaten.id)
                schreibeFachfelder(zeile, unterkategorie)
                schreibeMetadaten(zeile, unterkategorie.metadaten)
            }
            for haendler in plan.haendler {
                let zeile =
                    try zeile(haendlerID: haendler.metadaten.id) ?? neueLeereHaendlerZeile(id: haendler.metadaten.id)
                schreibeFachfelder(zeile, haendler)
                schreibeMetadaten(zeile, haendler.metadaten)
            }
            for zahlungsquelle in plan.zahlungsquellen {
                let zeile =
                    try zeile(zahlungsquelleID: zahlungsquelle.metadaten.id)
                    ?? neueLeereZahlungsquelleZeile(id: zahlungsquelle.metadaten.id)
                schreibeFachfelder(zeile, zahlungsquelle)
                schreibeMetadaten(zeile, zahlungsquelle.metadaten)
            }
            for ausgabe in plan.ausgaben {
                let zeile =
                    try zeile(ausgabeID: ausgabe.metadaten.id) ?? neueLeereAusgabeZeile(id: ausgabe.metadaten.id)
                schreibeFachfelder(zeile, ausgabe)
                schreibeMetadaten(zeile, ausgabe.metadaten)
            }
            for grabstein in plan.grabsteine {
                let zeile = try zeile(grabsteinID: grabstein.id) ?? neueLeereGrabsteinZeile(id: grabstein.id)
                schreibeFachfelder(zeile, grabstein)
            }
            for ausgabeID in plan.ausgabenLoeschen {
                if let zeile = try zeile(ausgabeID: ausgabeID) {
                    context.delete(zeile)
                }
            }
            for grabsteinID in plan.grabsteineLoeschen {
                if let zeile = try zeile(grabsteinID: grabsteinID) {
                    context.delete(zeile)
                }
            }

            let installationszustandZeile = try installationszustandZeile()
            installationszustandZeile.lokalerZaehler = max(
                installationszustandZeile.lokalerZaehler,
                plan.hoechsteGesehenRevision
            )

            try sichernMitRollback()
        } catch {
            context.rollback()
            throw error
        }
    }

    /// Löscht alle Zeilen des gegebenen Modelltyps im Kontext (Modus „vollständig wiederherstellen").
    private func loescheAlleZeilen<T: PersistentModel>(_ typ: T.Type) throws {
        for zeile in try context.fetch(FetchDescriptor<T>()) {
            context.delete(zeile)
        }
    }
}
