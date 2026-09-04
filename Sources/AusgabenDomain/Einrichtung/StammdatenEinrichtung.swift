import Foundation

/// Orchestriert den Abschluss der Ersteinrichtung (F-01): ermittelt die anzulegenden Standardkategorien,
/// baut die im Ablauf gewählten Zahlungsquellen aus einfachen Namens-/Symbolangaben und übergibt beides
/// gemeinsam an `ErsteinrichtungAbschluss`, damit sie atomar entstehen.
///
/// „Erster Start" wird bewusst nicht über ein eigenes, persistiertes Flag erkannt, sondern über einen
/// leeren Kategorienbestand: Ein zusätzliches Flag müsste bei jeder Bestandsleerung (z. B. vollständige
/// Wiederherstellung, ADR-007) separat mitgepflegt werden, während „keine einzige Kategorie vorhanden"
/// bereits das ist, was die App tatsächlich zum Erfassen einer Ausgabe fehlt – unabhängig davon, ob es
/// sich um eine echte Erstinstallation oder einen anschließend geleerten Bestand handelt. Der
/// überspringbare Ablauf aus F-01 ruft dieselbe Methode auf wie ein „Überspringen": Beide Pfade legen
/// dieselben Standardkategorien an, der Ablauf unterscheidet sich nur darin, ob die Person zusätzlich
/// Zahlungsquellen einträgt.
///
/// Bewusst **keine eigene** Idempotenzprüfung mehr über ein separates `KategorieRepository.alle(...)`
/// vor dem Aufruf von `ErsteinrichtungAbschluss`: Eine hier getrennt ausgeführte Prüfung wäre nicht
/// dieselbe aktor-isolierte Operation wie das anschließende Schreiben und könnte von einem zeitgleichen
/// zweiten Aufruf unterlaufen werden (beide sehen einen leeren Bestand, beide schreiben). Prüfung **und**
/// Schreiben liegen deshalb gemeinsam bei `ErsteinrichtungAbschluss.abschliessen(...)` – siehe dessen
/// Dokumentation.
public struct StammdatenEinrichtung: Sendable {
    private let abschluss: ErsteinrichtungAbschluss

    public init(abschluss: ErsteinrichtungAbschluss) {
        self.abschluss = abschluss
    }

    /// Eine im Einrichtungsablauf einzutragende Zahlungsquelle, noch ohne Entitätsmetadaten.
    ///
    /// `istStandard` ist bewusst `false` vorbelegt: Nur die automatische Anlage von „Bar“ (P9.1
    /// Schritt 5) verlangt eine markierte Quelle; jede andere, hier eingetragene Zahlungsquelle bleibt
    /// ohne ausdrückliche Angabe unmarkiert – unverändertes Verhalten für alle bestehenden Aufrufer.
    public struct ZahlungsquelleEingabe: Sendable {
        public let name: String
        public let symbol: String?
        public let istStandard: Bool

        public init(name: String, symbol: String? = nil, istStandard: Bool = false) {
            self.name = name
            self.symbol = symbol
            self.istStandard = istStandard
        }
    }

    /// Baut die neun Standardkategorien sowie `zahlungsquellen` und übergibt beides an
    /// `ErsteinrichtungAbschluss.abschliessen(...)`, die die Idempotenzprüfung und das atomare Schreiben
    /// in einer einzigen aktor-isolierten Operation durchführt.
    ///
    /// - Returns: `true`, wenn die Einrichtung in diesem Aufruf tatsächlich durchgeführt wurde; `false`
    ///   bei bereits vorhandenem Kategorienbestand (No-op).
    @discardableResult
    public func abschliessen(
        zahlungsquellen eingaben: [ZahlungsquelleEingabe],
        heute: Kalendertag
    ) async throws -> Bool {
        let kategorien = try StandardKategorien.alle.enumerated().map { index, eintrag in
            try Kategorie(
                metadaten: .neuAngelegt(heute: heute),
                name: eintrag.name,
                symbol: eintrag.symbol,
                sortierung: index,
                istSystemkategorie: eintrag.istSystemkategorie
            )
        }
        let zahlungsquellen = try eingaben.enumerated().map { index, eingabe in
            try Zahlungsquelle(
                metadaten: .neuAngelegt(heute: heute),
                name: eingabe.name,
                symbol: eingabe.symbol,
                sortierung: index,
                istStandard: eingabe.istStandard
            )
        }

        return try await abschluss.abschliessen(kategorien: kategorien, zahlungsquellen: zahlungsquellen, heute: heute)
    }
}
