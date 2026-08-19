import Foundation

/// Der vollständig aufgelöste Schreibplan für den Modus „zusammenführen" (P6) – konkrete, nicht
/// generische Struktur, gebaut von `ImportOrchestrierung` nach Abschluss aller Konfliktentscheidungen
/// und erfolgreicher `ReferentielleValidierung`.
///
/// Enthält ausschließlich das, was tatsächlich geschrieben werden muss – unveränderte Fassungen
/// (lokal gewinnt oder identisch) und `.lokaleBehalten`-Entscheidungen tauchen hier nicht auf, weil
/// für sie kein Schreibvorgang nötig ist.
public struct ZusammenfuehrungsSchreibplan: Equatable, Sendable {
    /// Upserts (neu ∪ aktualisiert ∪ konfliktaufgelöst, inklusive „beide behalten"-Duplikate).
    public let kategorien: [Kategorie]
    public let unterkategorien: [Unterkategorie]
    public let haendler: [Haendler]
    public let zahlungsquellen: [Zahlungsquelle]
    /// Upserts – gewinnende `.ausgabe(...)`-Fassungen sowie „beide behalten"-Duplikate.
    public let ausgaben: [Ausgabe]
    /// Lokale Ausgabe-Zeilen, die durch eine eingehende, gewinnende Grabstein-Fassung ersetzt werden
    /// (ADR-009 §4.8: die Ausgabe wurde auf einem anderen Gerät endgültig gelöscht).
    public let ausgabenLoeschen: [UUID]
    /// Upserts – gewinnende `.grabstein(...)`-Fassungen.
    public let grabsteine: [Grabstein]
    /// Lokale Grabstein-Zeilen, die durch eine eingehende, gewinnende Wiederherstellung (Ausgabe)
    /// ersetzt werden (ADR-009 §4.8, umgekehrte Richtung: „Ein vorhandener Grabstein mit niedrigerer
    /// Revision wird überstimmt und entfernt").
    public let grabsteineLoeschen: [UUID]
    /// Maximum über **alle** eingehenden Revisionen der Datei, auch verlierende (ADR-009 §4.4).
    public let hoechsteGesehenRevision: Int64

    public init(
        kategorien: [Kategorie],
        unterkategorien: [Unterkategorie],
        haendler: [Haendler],
        zahlungsquellen: [Zahlungsquelle],
        ausgaben: [Ausgabe],
        ausgabenLoeschen: [UUID],
        grabsteine: [Grabstein],
        grabsteineLoeschen: [UUID],
        hoechsteGesehenRevision: Int64
    ) {
        self.kategorien = kategorien
        self.unterkategorien = unterkategorien
        self.haendler = haendler
        self.zahlungsquellen = zahlungsquellen
        self.ausgaben = ausgaben
        self.ausgabenLoeschen = ausgabenLoeschen
        self.grabsteine = grabsteine
        self.grabsteineLoeschen = grabsteineLoeschen
        self.hoechsteGesehenRevision = hoechsteGesehenRevision
    }
}

/// Speichert das Ergebnis eines Imports in genau einem atomaren Schreibvorgang (Invarianten 2/3, P6).
///
/// In `AusgabenDomain` deklariert, Begründung wie `ErsteinrichtungAbschluss`/`AusgabeErfassung`: eine
/// konkrete, eng zugeschnittene P6-Operation, kein generisches `inTransaktion { ... }`.
public protocol ImportSchreiber: Sendable {
    /// Ersetzt den gesamten lokalen Bestand 1:1 durch `datei` (ADR-007 §4.6). `geraeteID` bleibt
    /// unangetastet, `lokalerZaehler` wird auf `max(aktuell, datei.hoechsteRevision())` angehoben.
    func vollstaendigWiederherstellen(_ datei: SicherungsDatei, heute: Kalendertag) async throws

    /// Wendet den bereits vollständig aufgelösten `ZusammenfuehrungsSchreibplan` an. `lokalerZaehler`
    /// wird auf `max(aktuell, plan.hoechsteGesehenRevision)` angehoben.
    func zusammenfuehrenSchreiben(_ plan: ZusammenfuehrungsSchreibplan, heute: Kalendertag) async throws
}
