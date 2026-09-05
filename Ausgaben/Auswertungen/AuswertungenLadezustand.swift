import AusgabenDomain
import Foundation
import Observation

/// Der Ladezustand der Auswertungsansicht, extrahiert aus der View (P9.1 Schritt 10) – analog
/// `RueckgaengigZustand`: UI-adjacente, aber SwiftUI-unabhängige Zustandsverwaltung, die dadurch ohne
/// Simulator und ohne SwiftUI-Rendering testbar ist (`AusgabenTests`, T-28).
///
/// `@Observable`, damit die View auf jede Änderung der geladenen Daten neu rendert – ein einfacher,
/// nicht beobachtbarer Referenztyp würde SwiftUI darüber nicht informieren.
///
/// Nimmt bewusst vier einzelne Repository-Protokolle statt des vollständigen `AppRepositories`-Werts
/// entgegen: `laden(...)` ruft nur diese vier tatsächlich auf, eine Signatur mit dem vollen Typ würde
/// jeden Test dieser Methode zwingen, für alle (aktuell fünfzehn) `AppRepositories`-Felder einen
/// Test-Doppelgänger bereitzustellen.
@Observable
@MainActor
final class AuswertungenLadezustand {
    private(set) var ausgaben: [Ausgabe] = []
    private(set) var vorperiodeAusgaben: [Ausgabe] = []
    private(set) var groessteAusgaben: [Ausgabe] = []
    private(set) var kategorienNachID: [UUID: Kategorie] = [:]
    private(set) var haendlerNachID: [UUID: Haendler] = [:]
    private(set) var unterkategorienNachID: [UUID: Unterkategorie] = [:]
    /// Der zum Ladezeitpunkt tatsächlich aufgelöste Zeitraum (aus `AusgabenFilter.zeitraum` des
    /// Haupt-Fetches) – separat gehalten, damit Monatsverlauf/Tagesansicht exakt den Zeitraum der
    /// gerade angezeigten Daten verwenden, nicht einen zwischenzeitlich neu berechneten.
    private(set) var geladenerZeitraum: Kalenderzeitraum?
    private(set) var fehlermeldung: String?

    /// Serialisiert `laden(...)` gegen sich selbst – identisches Muster wie `AusgabenListeAnsicht`/
    /// `UebersichtAnsicht` (P8-Akzeptanzmatrix Abschnitt 3.4 Punkt 3).
    private let ladekoordinator = Ladekoordinator()
    /// Schützt `gueltigeUnterkategorienIDs(fuerKategorie:unterkategorien:)` gegen veraltete Ergebnisse
    /// (Opus-Review-Befund I-13, Runde 2, P9): Ein für eine ältere Kategorie gestarteter, aber erst
    /// danach abgeschlossener Aufruf darf einen inzwischen durch einen neueren Kategorie-Tap, einen
    /// Zeitraumwechsel oder den Rücksprung „alle Kategorien" gesetzten Zustand nicht überschreiben.
    private let drillDownLadekoordinator = Ladekoordinator()

    /// Lädt Haupt-, Vorperioden- und größte Ausgaben, Kategorien und Händler parallel (`async let`)
    /// sowie – nur bei aktivem Kategorie-Drill-down – die Unterkategorien der gewählten Hauptkategorie.
    /// Ein währenddessen gestarteter neuerer Aufruf gewinnt; dieser Aufruf verwirft dann sein eigenes,
    /// veraltetes Ergebnis (Ladekoordinator-Muster). Ein Fehler beim Auflösen des Zeitraums oder beim
    /// Laden setzt ausschließlich `fehlermeldung` – bereits angezeigte Daten bleiben unverändert
    /// sichtbar, es wird nichts geleert.
    func laden(
        ausgaben ausgabenRepo: any AusgabeRepository,
        kategorien kategorienRepo: any KategorieRepository,
        haendler haendlerRepo: any HaendlerRepository,
        unterkategorien unterkategorienRepo: any UnterkategorieRepository,
        filterkontext: AuswertungsFilterkontext,
        heute: Kalendertag,
        anzahlGroessteAusgaben: Int
    ) async {
        let (_, istAktuell) = ladekoordinator.neuerDurchlauf()

        let aktuellerFilter: AusgabenFilter
        let vorperiodeFilter: AusgabenFilter
        do {
            aktuellerFilter = try filterkontext.aktuellerFilter(heute: heute)
            vorperiodeFilter = try filterkontext.vorperiodeFilter(heute: heute)
        } catch {
            guard istAktuell() else { return }
            fehlermeldung = error.localizedDescription
            return
        }

        do {
            // Schritt-11-K14-Gegenmaßnahme (Akzeptanzmatrix-Replan Abschnitt 7.4): Haupt- und
            // Vorperiodenausgaben werden hier ausschließlich summiert, gezählt oder in Dictionaries
            // akkumuliert (`Auswertung.swift`) – die Ergebnisreihenfolge ist fachlich irrelevant.
            // `ausgabenOhneReihenfolge(...)` spart deshalb die vollständige Sortiermaschinerie von
            // `suchen(...)`. `groessteErgebnis` bleibt unverändert auf `suchen(...)`, weil „größte
            // Ausgaben" `.betragAbsteigend` und `limit` tatsächlich braucht.
            async let hauptErgebnis = ausgabenRepo.ausgabenOhneReihenfolge(aktuellerFilter)
            async let vorperiodeErgebnis = ausgabenRepo.ausgabenOhneReihenfolge(vorperiodeFilter)
            async let groessteErgebnis = ausgabenRepo.suchen(
                aktuellerFilter, sortierung: .betragAbsteigend, limit: anzahlGroessteAusgaben)
            async let kategorienErgebnis = kategorienRepo.alle(einschliesslichArchivierter: true)
            async let haendlerErgebnis = haendlerRepo.alle(einschliesslichArchivierter: true)

            let hauptListe = try await hauptErgebnis
            let vorperiodeListe = try await vorperiodeErgebnis
            let groessteListe = try await groessteErgebnis
            let kategorienListe = try await kategorienErgebnis
            let haendlerListe = try await haendlerErgebnis

            // Unterkategorien werden nur bei aktivem Drill-down gebraucht (Namen der
            // Unterkategorie-Verteilung) – ein zusätzlicher Roundtrip nur in diesem Fall.
            var unterkategorienListe: [Unterkategorie] = []
            if let kategorieID = filterkontext.kategorieID {
                unterkategorienListe = try await unterkategorienRepo.fuerKategorie(
                    kategorieID, einschliesslichArchivierter: true)
            }

            // Ein währenddessen gestarteter, neuerer Durchlauf hat bereits gewonnen – dieser hier
            // verwirft sein eigenes, jetzt veraltetes Ergebnis.
            guard istAktuell() else { return }

            ausgaben = hauptListe
            vorperiodeAusgaben = vorperiodeListe
            groessteAusgaben = groessteListe
            geladenerZeitraum = aktuellerFilter.zeitraum
            kategorienNachID = Dictionary(
                kategorienListe.map { ($0.metadaten.id, $0) }, uniquingKeysWith: { erste, _ in erste })
            haendlerNachID = Dictionary(
                haendlerListe.map { ($0.metadaten.id, $0) }, uniquingKeysWith: { erste, _ in erste })
            unterkategorienNachID = Dictionary(
                unterkategorienListe.map { ($0.metadaten.id, $0) }, uniquingKeysWith: { erste, _ in erste })
        } catch {
            guard istAktuell() else { return }
            fehlermeldung = error.localizedDescription
        }
    }

    /// Ersetzt den ladenden Teil des früheren `drillDown(in:)`: löst die gültigen Unterkategorie-IDs
    /// der gewählten Hauptkategorie auf. Liefert `nil`, wenn ein währenddessen gestarteter neuerer
    /// Aufruf dieser Methode bereits gewonnen hat – die aufrufende View unternimmt dann nichts, exakt
    /// wie zuvor.
    func gueltigeUnterkategorienIDs(
        fuerKategorie kategorieID: UUID, unterkategorien unterkategorienRepo: any UnterkategorieRepository
    ) async -> Set<UUID>? {
        let (_, istAktuell) = drillDownLadekoordinator.neuerDurchlauf()
        let ids: Set<UUID>
        if let unterkategorien = try? await unterkategorienRepo.fuerKategorie(
            kategorieID, einschliesslichArchivierter: true)
        {
            ids = Set(unterkategorien.map(\.metadaten.id))
        } else {
            ids = []
        }
        guard istAktuell() else { return nil }
        return ids
    }

    /// Ersetzt den ersten Teil des früheren `kategorieZuruecksetzen()`: invalidiert einen eventuell
    /// noch laufenden `gueltigeUnterkategorienIDs(...)`-Aufruf.
    func drillDownInvalidieren() {
        _ = drillDownLadekoordinator.neuerDurchlauf()
    }

    /// Blendet eine angezeigte Fehlermeldung aus (Alert-Dismiss). `fehlermeldung` ist bewusst
    /// `private(set)`, damit sie nur über `laden(...)` selbst gesetzt wird.
    func fehlermeldungAusblenden() {
        fehlermeldung = nil
    }
}
