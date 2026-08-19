import Foundation

/// Der vollständig aufgelöste Schreibplan für den Modus „zusammenführen" (P6) – konkrete, nicht
/// generische Struktur, gebaut von `ImportOrchestrierung` nach Abschluss aller Konfliktentscheidungen
/// und erfolgreicher `ReferentielleValidierung`.
///
/// Enthält ausschließlich das, was tatsächlich geschrieben werden muss – unveränderte Fassungen
/// (lokal gewinnt oder identisch) und `.lokaleBehalten`-Entscheidungen tauchen hier nicht auf, weil
/// für sie kein Schreibvorgang nötig ist.
public struct ZusammenfuehrungsSchreibplan: Equatable, Sendable {
    /// Upserts mit **unveränderter** Änderungskennung (neu ∪ aktualisiert ∪ „eingehende übernehmen") –
    /// echte fremde Fassungen im Sinne von ADR-009 §4.4, die ihre Kennung beim Übernehmen nicht neu
    /// erhalten.
    public let kategorien: [Kategorie]
    public let unterkategorien: [Unterkategorie]
    public let haendler: [Haendler]
    public let zahlungsquellen: [Zahlungsquelle]
    /// Upserts mit unveränderter Änderungskennung – gewinnende `.ausgabe(...)`-Fassungen.
    public let ausgaben: [Ausgabe]

    /// „Beide behalten"-Duplikate (Opus-Review-Befund B-4, gezielte Nachprüfung des P6-Reviews):
    /// **neu entstehende lokale Entitäten**, keine fremden Fassungen. Anders als `kategorien` etc.
    /// oben tragen sie noch keine gültige Änderungskennung (`ImportKonfliktAnwendung` vergibt nur einen
    /// Platzhalter, siehe dort) – `ImportSchreiber` muss für jeden Eintrag dieser Listen eine echte,
    /// lokal vergebene Änderungskennung erzeugen (`metadatenFuerSchreiben(...)` mit `bestehend: nil`,
    /// wie bei jeder anderen lokalen Neuanlage), bevor er geschrieben wird – **nicht** die aus der
    /// Datei stammende, fremde Kennung des Konflikt-Gegenstücks übernehmen (ADR-009 §4.3: eine neue
    /// lokale Entität ist eine lokale fachliche Änderung, keine Übernahme).
    public let kategorienDuplikate: [Kategorie]
    public let unterkategorienDuplikate: [Unterkategorie]
    public let haendlerDuplikate: [Haendler]
    public let zahlungsquellenDuplikate: [Zahlungsquelle]
    public let ausgabenDuplikate: [Ausgabe]

    /// Lokale Ausgabe-Zeilen, die durch eine eingehende, gewinnende Grabstein-Fassung ersetzt werden
    /// (ADR-009 §4.8: die Ausgabe wurde auf einem anderen Gerät endgültig gelöscht).
    public let ausgabenLoeschen: [UUID]
    /// Upserts – gewinnende `.grabstein(...)`-Fassungen. Kein „beide behalten" für Grabsteine (siehe
    /// `ImportOrchestrierung`-Dokumentation) – deshalb keine separate Duplikat-Liste nötig.
    public let grabsteine: [Grabstein]
    /// Lokale Grabstein-Zeilen, die durch eine eingehende, gewinnende Wiederherstellung (Ausgabe)
    /// ersetzt werden (ADR-009 §4.8, umgekehrte Richtung: „Ein vorhandener Grabstein mit niedrigerer
    /// Revision wird überstimmt und entfernt").
    public let grabsteineLoeschen: [UUID]
    /// Maximum über **alle** eingehenden Revisionen der Datei, auch verlierende (ADR-009 §4.4). Betrifft
    /// ausschließlich die Fassungen aus der Datei – „beide behalten"-Duplikate hoben den lokalen Zähler
    /// bereits selbst durch ihre eigene, lokale Vergabe an (siehe oben).
    public let hoechsteGesehenRevision: Int64

    public init(
        kategorien: [Kategorie],
        unterkategorien: [Unterkategorie],
        haendler: [Haendler],
        zahlungsquellen: [Zahlungsquelle],
        ausgaben: [Ausgabe],
        kategorienDuplikate: [Kategorie] = [],
        unterkategorienDuplikate: [Unterkategorie] = [],
        haendlerDuplikate: [Haendler] = [],
        zahlungsquellenDuplikate: [Zahlungsquelle] = [],
        ausgabenDuplikate: [Ausgabe] = [],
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
        self.kategorienDuplikate = kategorienDuplikate
        self.unterkategorienDuplikate = unterkategorienDuplikate
        self.haendlerDuplikate = haendlerDuplikate
        self.zahlungsquellenDuplikate = zahlungsquellenDuplikate
        self.ausgabenDuplikate = ausgabenDuplikate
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
