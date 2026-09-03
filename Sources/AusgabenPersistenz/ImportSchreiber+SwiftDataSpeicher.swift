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
    ///
    /// **Eine Ausnahme von „jede Fassung unverändert":** Trägt die Datei mehrere oder archivierte
    /// Standardmarkierungen, löscht die abschließende Normalisierung die überzähligen (E-10, I-5,
    /// I-6). Das ist keine Fassungsauswahl im Sinne von Invariante 5, sondern die Wiederherstellung
    /// einer Invariante, die die Datei verletzt – und sie geschieht sichtbar: Die Wirkungsübersicht
    /// weist die verworfene Markierung vor der Bestätigung aus.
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

            // Zähler **vor** der Normalisierung anheben: Eine dort neu vergebene lokale
            // Änderungskennung muss über allen Revisionen der Datei liegen, sonst könnte sie mit einer
            // eingespielten fremden Revision kollidieren (siehe `standardMarkierungenNormalisieren`).
            let installationszustandZeile = try installationszustandZeile()
            installationszustandZeile.lokalerZaehler = max(
                installationszustandZeile.lokalerZaehler, datei.hoechsteRevision())

            // E-10: Eine Sicherungsdatei kann mehrere oder archivierte Standardmarkierungen tragen –
            // etwa aus einer fremden oder manipulierten Installation. Die Normalisierung läuft in
            // **derselben** Transaktion wie der Import; ein Fehlschlag rollt beides gemeinsam zurück
            // (I-5, I-6, T-20b).
            try standardMarkierungenNormalisieren(heute: heute)

            try sichernMitRollback()
        } catch {
            context.rollback()
            throw error
        }
    }

    /// Wendet den bereits vollständig aufgelösten `ZusammenfuehrungsSchreibplan` an – Upserts
    /// (find-or-create je Zeile, Fachfelder + Metadaten unverändert aus der Fassung), „beide
    /// behalten"-Duplikate mit einer hier neu, lokal vergebenen Änderungskennung (Opus-Review-Befund
    /// B-4 – siehe `ZusammenfuehrungsSchreibplan`-Dokumentation), `ausgabenLoeschen`/`grabsteineLoeschen`
    /// als `context.delete(...)`, Grabstein-Upserts. Hebt `lokalerZaehler` auf `max(aktuell,
    /// plan.hoechsteGesehenRevision)` an – die Duplikate heben ihn bereits selbst über
    /// `metadatenFuerSchreiben(...)` an, dieser abschließende `max(...)` bleibt zusätzlich für die
    /// Revisionen aus der Datei nötig. Genau ein `sichernMitRollback()`.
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

            // „Beide behalten"-Duplikate (Opus-Review-Befund B-4, gezielte Nachprüfung des
            // P6-Reviews): anders als die Upserts oben sind das **neu entstehende lokale Entitäten**,
            // keine fremden Fassungen (siehe `ZusammenfuehrungsSchreibplan`-Dokumentation) – sie
            // erhalten deshalb hier, wie jede andere lokale Neuanlage, eine echte, lokal vergebene
            // Änderungskennung über `metadatenFuerSchreiben(...)` (`bestehend: nil`, da ihre UUID laut
            // Konstruktion nie zuvor lokal vorhanden war), statt die vom Domain-Layer nur als
            // Platzhalter gesetzte Kennung unverändert zu übernehmen.
            for kategorie in plan.kategorienDuplikate {
                let neueMetadaten = try metadatenFuerSchreiben(id: kategorie.metadaten.id, bestehend: nil, heute: heute)
                let zeile = neueLeereZeile(id: kategorie.metadaten.id)
                schreibeFachfelder(zeile, kategorie)
                schreibeMetadaten(zeile, neueMetadaten)
            }
            for unterkategorie in plan.unterkategorienDuplikate {
                let neueMetadaten = try metadatenFuerSchreiben(
                    id: unterkategorie.metadaten.id, bestehend: nil, heute: heute
                )
                let zeile = neueLeereUnterkategorieZeile(id: unterkategorie.metadaten.id)
                schreibeFachfelder(zeile, unterkategorie)
                schreibeMetadaten(zeile, neueMetadaten)
            }
            for haendler in plan.haendlerDuplikate {
                let neueMetadaten = try metadatenFuerSchreiben(id: haendler.metadaten.id, bestehend: nil, heute: heute)
                let zeile = neueLeereHaendlerZeile(id: haendler.metadaten.id)
                schreibeFachfelder(zeile, haendler)
                schreibeMetadaten(zeile, neueMetadaten)
            }
            for zahlungsquelle in plan.zahlungsquellenDuplikate {
                let neueMetadaten = try metadatenFuerSchreiben(
                    id: zahlungsquelle.metadaten.id, bestehend: nil, heute: heute
                )
                let zeile = neueLeereZahlungsquelleZeile(id: zahlungsquelle.metadaten.id)
                schreibeFachfelder(zeile, zahlungsquelle)
                schreibeMetadaten(zeile, neueMetadaten)
            }
            for ausgabe in plan.ausgabenDuplikate {
                let neueMetadaten = try metadatenFuerSchreiben(id: ausgabe.metadaten.id, bestehend: nil, heute: heute)
                let zeile = neueLeereAusgabeZeile(id: ausgabe.metadaten.id)
                schreibeFachfelder(zeile, ausgabe)
                schreibeMetadaten(zeile, neueMetadaten)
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

            // Zähler **vor** der Normalisierung anheben, Begründung wie in
            // `vollstaendigWiederherstellen(_:heute:)`.
            let installationszustandZeile = try installationszustandZeile()
            installationszustandZeile.lokalerZaehler = max(
                installationszustandZeile.lokalerZaehler,
                plan.hoechsteGesehenRevision
            )

            // E-10: Nach dem Anwenden des Schreibplans können mehrere aktive Quellen die Markierung
            // tragen (eingehende und lokale Fassung unterschiedlicher Quellen) oder eine archivierte
            // Quelle sie führen. Dieselbe Transaktion, dieselbe reine Regel wie die Wirkungsübersicht
            // (I-5, I-6, T-20b).
            try standardMarkierungenNormalisieren(heute: heute)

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
