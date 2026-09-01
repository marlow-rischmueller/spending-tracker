import AusgabenDomain
import Foundation

/// Ein deterministisch erzeugter Referenzbestand für die K14-Leistungsmessung
/// (P9-Akzeptanzmatrix Entscheidung 10): 40 Hauptkategorien (mit Unterkategorien), 300 Händler und
/// 25.000 Ausgaben über 5 Jahre.
public struct Referenzbestand: Sendable {
    public let kategorien: [Kategorie]
    public let unterkategorien: [Unterkategorie]
    public let haendler: [Haendler]
    public let ausgaben: [Ausgabe]
}

/// Erzeugt den K14-Referenzbestand rein deterministisch – kein `UUID()` (systemzufällig, nicht
/// seedbar) und kein `Date()`/`Calendar.current` (Architekturprüfung, ADR-006). Alle Zufallswerte,
/// einschließlich der IDs selbst, stammen aus einem seedbaren, reinen Pseudozufallsgenerator
/// (`SplitMix64`), damit zwei Aufrufe mit demselben Seed byteidentische Ergebnisse liefern.
///
/// Kein Persistenzbezug: Dieser Typ liefert reine Domänenwerte. Das Schreiben in einen SwiftData-
/// Fixture-Store (für die Performance-Testsuite, P9-Akzeptanzmatrix Entscheidung 11) ist Aufgabe eines
/// separaten Werkzeugs in `AusgabenPersistenzTests`, nicht dieses Typs.
public enum ReferenzbestandGenerator {
    public static let anzahlAusgaben = 25_000
    public static let anzahlKategorien = 40
    public static let anzahlHaendler = 300
    public static let jahreZeitraum = 5

    /// Fester Bezugstag: „heute” für die Zukunftsprüfung von `Ausgabe` und das Ende des
    /// 5-Jahres-Fensters. Ein Literal statt einer injizierten `Uhr`, weil der Referenzbestand
    /// unabhängig vom tatsächlichen Ausführungstag immer identisch sein muss.
    ///
    /// Über die öffentliche, validierende `Kalendertag`-Schnittstelle statt des modulinternen
    /// `init(geprueft:_:_:)` (Opus-Review-Befund I-11, P9): Dieser Typ liegt seit der Nachbesserung in
    /// einem eigenen SwiftPM-Target und hat auf den internen Initialisierer keinen Zugriff mehr. Kein
    /// `try!` (von `NeverUseForceTry` verboten) – `guard`/`preconditionFailure` statt Force-Try/-Unwrap
    /// für denselben, offensichtlich gültigen Literalwert.
    public static let heute: Kalendertag = {
        guard let heute = try? Kalendertag(jahr: 2031, monat: 12, tag: 31) else {
            preconditionFailure("2031-12-31 ist ein gültiges Kalenderdatum")
        }
        return heute
    }()

    /// Feste Installations-ID für alle erzeugten Entitäten – der Referenzbestand simuliert eine
    /// einzelne Installation, keine Synchronisation zwischen mehreren Geräten.
    private static let geraeteID = UUID(uuidString: "00000000-0000-0000-0000-00000000AAAA") ?? UUID()

    /// Erzeugt den vollständigen Referenzbestand. Zwei Aufrufe mit demselben `seed` liefern ein in
    /// jedem Feld identisches Ergebnis (`ReferenzbestandGeneratorTests.testDeterminismus`).
    public static func erzeugen(seed: UInt64 = 42) throws -> Referenzbestand {
        var zufall = SplitMix64(seed: seed)
        var naechsteRevision: Int64 = 1

        func naechsteMetadaten(erstelltAm: Kalendertag) throws -> EntitaetsMetadaten {
            defer { naechsteRevision += 1 }
            return try EntitaetsMetadaten(
                id: naechsteUUID(&zufall),
                erstelltAm: erstelltAm,
                geaendertAm: erstelltAm,
                aenderungskennung: Aenderungskennung(revision: naechsteRevision, geraeteID: geraeteID)
            )
        }

        // MARK: Kategorien + Unterkategorien

        var kategorien: [Kategorie] = []
        var unterkategorien: [Unterkategorie] = []
        kategorien.reserveCapacity(anzahlKategorien)

        for index in 0..<anzahlKategorien {
            let kategorie = try Kategorie(
                metadaten: try naechsteMetadaten(erstelltAm: heute),
                name: "Kategorie \(index + 1)",
                sortierung: index
            )
            kategorien.append(kategorie)

            // Verteilte Anzahl Unterkategorien (0/1/2 im Wechsel) – deckt sowohl Hauptkategorien mit
            // Unterkategorien als auch den F-19-Posten „ohne Unterkategorie“ realistisch ab.
            let anzahlUnterkategorien = index % 3
            for unterindex in 0..<anzahlUnterkategorien {
                let unterkategorie = try Unterkategorie(
                    metadaten: try naechsteMetadaten(erstelltAm: heute),
                    elternKategorieID: kategorie.metadaten.id,
                    name: "Kategorie \(index + 1) – Unterkategorie \(unterindex + 1)",
                    sortierung: unterindex
                )
                unterkategorien.append(unterkategorie)
            }
        }

        // MARK: Händler

        var haendler: [Haendler] = []
        haendler.reserveCapacity(anzahlHaendler)
        for index in 0..<anzahlHaendler {
            let eintrag = try Haendler(
                metadaten: try naechsteMetadaten(erstelltAm: heute),
                anzeigename: "Händler \(index + 1)"
            )
            haendler.append(eintrag)
        }

        // MARK: Ausgaben

        let zeitraumStart = heute.plus(jahre: -jahreZeitraum, anker: heute.tag).plus(tage: 1)
        let zeitraum = try Kalenderzeitraum(start: zeitraumStart, ende: heute)
        let anzahlTageImZeitraum = zeitraum.tageAnzahl()

        var unterkategorienNachKategorie: [UUID: [Unterkategorie]] = [:]
        for unterkategorie in unterkategorien {
            unterkategorienNachKategorie[unterkategorie.elternKategorieID, default: []].append(unterkategorie)
        }

        var ausgaben: [Ausgabe] = []
        ausgaben.reserveCapacity(anzahlAusgaben)

        for index in 0..<anzahlAusgaben {
            let kategorie = kategorien[Int(zufall.next() % UInt64(kategorien.count))]
            let passendeUnterkategorien = unterkategorienNachKategorie[kategorie.metadaten.id] ?? []
            let unterkategorieID: UUID?
            if !passendeUnterkategorien.isEmpty && zufall.next() % 2 == 0 {
                let ausgewaehlterIndex = Int(zufall.next() % UInt64(passendeUnterkategorien.count))
                unterkategorieID = passendeUnterkategorien[ausgewaehlterIndex].metadaten.id
            } else {
                unterkategorieID = nil
            }

            let haendlerID: UUID? =
                zufall.next() % 5 < 4
                ? haendler[Int(zufall.next() % UInt64(haendler.count))].metadaten.id
                : nil

            let betragCent = Int64(1_00 + zufall.next() % 50_000)
            let tageVersatz = Int(zufall.next() % UInt64(anzahlTageImZeitraum))
            let datum = zeitraumStart.plus(tage: tageVersatz)
            let herkunft: Herkunft = zufall.next() % 100 < 15 ? .wiederkehrend : .manuell
            let notiz: String? = zufall.next() % 10 == 0 ? "Notiz \(index)" : nil

            let ausgabe = try Ausgabe(
                metadaten: try naechsteMetadaten(erstelltAm: datum),
                betrag: try Geldbetrag(cent: betragCent),
                datum: datum,
                heute: heute,
                kategorieID: kategorie.metadaten.id,
                unterkategorieID: unterkategorieID,
                haendlerID: haendlerID,
                notiz: notiz,
                herkunft: herkunft
            )
            ausgaben.append(ausgabe)
        }

        return Referenzbestand(
            kategorien: kategorien,
            unterkategorien: unterkategorien,
            haendler: haendler,
            ausgaben: ausgaben
        )
    }
}

/// Deterministischer, seedbarer Pseudozufallsgenerator (SplitMix64) – `RandomNumberGenerator` aus der
/// Standardbibliothek ist absichtlich **nicht** verwendet, weil `SystemRandomNumberGenerator` nicht
/// seedbar ist und zwei Aufrufe deshalb nie dasselbe Ergebnis liefern könnten.
struct SplitMix64 {
    private var zustand: UInt64

    init(seed: UInt64) {
        self.zustand = seed
    }

    mutating func next() -> UInt64 {
        zustand &+= 0x9E37_79B9_7F4A_7C15
        var ergebnis = zustand
        ergebnis = (ergebnis ^ (ergebnis >> 30)) &* 0xBF58_476D_1CE4_E5B9
        ergebnis = (ergebnis ^ (ergebnis >> 27)) &* 0x94D0_49BB_1331_11EB
        return ergebnis ^ (ergebnis >> 31)
    }
}

/// Baut eine deterministische `UUID` aus zwei aufeinanderfolgenden `SplitMix64`-Werten.
func naechsteUUID(_ zufall: inout SplitMix64) -> UUID {
    let hoch = zufall.next()
    let niedrig = zufall.next()
    let hex = String(format: "%016llx%016llx", hoch, niedrig)
    func teil(_ bereich: Range<Int>) -> Substring {
        let start = hex.index(hex.startIndex, offsetBy: bereich.lowerBound)
        let ende = hex.index(hex.startIndex, offsetBy: bereich.upperBound)
        return hex[start..<ende]
    }
    let uuidString = "\(teil(0..<8))-\(teil(8..<12))-\(teil(12..<16))-\(teil(16..<20))-\(teil(20..<32))"
    return UUID(uuidString: uuidString) ?? UUID()
}
