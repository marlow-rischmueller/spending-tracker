import Foundation

/// Fehler bei `SicherungsVerwaltung`.
public enum SicherungsVerwaltungFehler: Error, Equatable, Sendable {
    case nichtGefunden
}

extension SicherungsVerwaltungFehler: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .nichtGefunden:
            return "Dieser Sicherungsstand wurde nicht gefunden."
        }
    }
}

/// Verwaltet lokale Sicherungsstände (F-22, ADR-007 §4.3/§4.4).
///
/// Protokoll für lokale JSON-Sicherungen, getrennt von den Repository-Protokollen: Sicherungen liegen
/// laut ADR-007 §4.3 „außerhalb des Datenbestands" – im Dateisystem, nicht in der SwiftData-Datenbank.
public protocol SicherungsVerwaltung: Sendable {
    /// Liefert alle Sicherungsstände, neueste zuerst.
    func alle() async throws -> [SicherungsEintrag]

    /// Schreibt `daten` als neuen Sicherungsstand und wendet danach die Aufbewahrungsregel an
    /// (Invariante 12). Ein Stand mit `grund: .vorImport` wird automatisch angeheftet.
    @discardableResult
    func anlegen(daten: Data, grund: SicherungsGrund, formatVersion: Int, heute: Kalendertag) async throws
        -> SicherungsEintrag

    /// Heftet den Stand an – schützt ihn dauerhaft vor der Aufbewahrungsregel.
    func anheften(id: UUID) async throws

    /// Löst das Anheften – der Stand unterliegt danach wieder der Aufbewahrungsregel.
    func loesen(id: UUID) async throws

    /// Liefert den rohen Dateiinhalt eines Sicherungsstands.
    func daten(fuer eintrag: SicherungsEintrag) async throws -> Data

    /// Löscht einen Sicherungsstand endgültig (Manifest-Eintrag + Datei).
    func loeschen(id: UUID) async throws
}

/// Dateibasierte Standardimplementierung von `SicherungsVerwaltung` – ausschließlich
/// `Foundation`/`FileManager`, keine SwiftData-Abhängigkeit (ADR-007 §6: „unabhängig von SwiftData
/// testbar"). Produktiv zeigt `verzeichnis` auf `Application Support/Sicherungen/`, in Tests auf ein
/// temporäres Verzeichnis.
///
/// Als `actor`, damit parallele Aufrufe (z. B. `anlegen(...)` und `anheften(...)` kurz nacheinander)
/// das Manifest nicht durch nebenläufige Lese-Ändere-Schreibe-Zyklen inkonsistent machen können – das
/// Manifest selbst trägt keine Datenbank-Transaktionsgarantie, die das sonst übernehmen würde.
public actor DateibasierteSicherungsVerwaltung: SicherungsVerwaltung {
    /// Aufbewahrungsgrenzen aus ADR-007 §4.4/Invariante 12.
    public static let maximaleAnzahlStaende = 10
    public static let maximaleAufbewahrungstage = 30

    private let verzeichnis: URL
    private let manifestURL: URL

    public init(verzeichnis: URL) throws {
        self.verzeichnis = verzeichnis
        self.manifestURL = verzeichnis.appendingPathComponent("manifest.json")
        try FileManager.default.createDirectory(at: verzeichnis, withIntermediateDirectories: true)
    }

    public func alle() throws -> [SicherungsEintrag] {
        try leseManifest()
            .sorted {
                $0.erstelltAm != $1.erstelltAm ? $0.erstelltAm > $1.erstelltAm : $0.sequenz > $1.sequenz
            }
    }

    @discardableResult
    public func anlegen(daten: Data, grund: SicherungsGrund, formatVersion: Int, heute: Kalendertag) throws
        -> SicherungsEintrag
    {
        var eintraege = try leseManifest()
        let naechsteSequenz = (eintraege.map(\.sequenz).max() ?? -1) + 1
        let id = UUID()
        let dateiname = "sicherung-\(id.uuidString).json"
        try daten.write(to: verzeichnis.appendingPathComponent(dateiname), options: .atomic)

        let eintrag = SicherungsEintrag(
            id: id,
            erstelltAm: heute,
            sequenz: naechsteSequenz,
            grund: grund,
            dateiname: dateiname,
            formatVersion: formatVersion,
            // Invariante 12: „die unmittelbare Vor-Import-Sicherung ist immer angeheftet".
            angeheftet: grund == .vorImport
        )
        eintraege.append(eintrag)
        try schreibeManifest(eintraege)
        try wendeAufbewahrungsregelAn(heute: heute)
        return eintrag
    }

    public func anheften(id: UUID) throws {
        try aendereAngeheftet(id: id, angeheftet: true)
    }

    public func loesen(id: UUID) throws {
        try aendereAngeheftet(id: id, angeheftet: false)
    }

    private func aendereAngeheftet(id: UUID, angeheftet: Bool) throws {
        var eintraege = try leseManifest()
        guard let index = eintraege.firstIndex(where: { $0.id == id }) else {
            throw SicherungsVerwaltungFehler.nichtGefunden
        }
        eintraege[index] = eintraege[index].mitAngeheftet(angeheftet)
        try schreibeManifest(eintraege)
    }

    public func daten(fuer eintrag: SicherungsEintrag) throws -> Data {
        try Data(contentsOf: verzeichnis.appendingPathComponent(eintrag.dateiname))
    }

    public func loeschen(id: UUID) throws {
        var eintraege = try leseManifest()
        guard let index = eintraege.firstIndex(where: { $0.id == id }) else {
            throw SicherungsVerwaltungFehler.nichtGefunden
        }
        let entfernt = eintraege.remove(at: index)
        loescheDateiFallsVorhanden(entfernt)
        try schreibeManifest(eintraege)
    }

    // MARK: - Aufbewahrungsregel (Invariante 12)

    /// Bereinigt nicht angeheftete Stände, die älter als `maximaleAufbewahrungstage` sind, und
    /// verdrängt danach – falls weiterhin mehr als `maximaleAnzahlStaende` Stände vorhanden sind – den
    /// jeweils ältesten verbleibenden nicht angehefteten Stand, bis die Grenze wieder eingehalten ist
    /// oder kein verdrängbarer (nicht angehefteter) Stand mehr existiert. Angeheftete Stände übersteht
    /// beide Grenzen (Invariante 12).
    ///
    /// „Älter als 30 Tage" (ADR-007 §4.4) wird bewusst als echtes „mehr als" (`> 30`) gelesen, nicht
    /// als „ab 30 Tagen" (`>= 30`, wie bei der Papierkorb-Bereinigung, F-10): Ein Stand, der exakt vor
    /// 30 Tagen erzeugt wurde, ist noch nicht „älter als 30 Tage".
    private func wendeAufbewahrungsregelAn(heute: Kalendertag) throws {
        var eintraege = try leseManifest()

        let zuAlt = eintraege.filter {
            !$0.angeheftet && $0.erstelltAm.differenzInTagen(zu: heute) > Self.maximaleAufbewahrungstage
        }
        eintraege.removeAll { kandidat in zuAlt.contains { $0.id == kandidat.id } }
        for eintrag in zuAlt { loescheDateiFallsVorhanden(eintrag) }

        while eintraege.count > Self.maximaleAnzahlStaende {
            let verdraengbar =
                eintraege
                .filter { !$0.angeheftet }
                .min {
                    $0.erstelltAm != $1.erstelltAm ? $0.erstelltAm < $1.erstelltAm : $0.sequenz < $1.sequenz
                }
            guard let verdraengbar else { break }
            eintraege.removeAll { $0.id == verdraengbar.id }
            loescheDateiFallsVorhanden(verdraengbar)
        }

        try schreibeManifest(eintraege)
    }

    private func loescheDateiFallsVorhanden(_ eintrag: SicherungsEintrag) {
        try? FileManager.default.removeItem(at: verzeichnis.appendingPathComponent(eintrag.dateiname))
    }

    // MARK: - Manifest

    private func leseManifest() throws -> [SicherungsEintrag] {
        guard FileManager.default.fileExists(atPath: manifestURL.path) else { return [] }
        let daten = try Data(contentsOf: manifestURL)
        return try JSONDecoder().decode([SicherungsEintrag].self, from: daten)
    }

    private func schreibeManifest(_ eintraege: [SicherungsEintrag]) throws {
        let daten = try JSONEncoder().encode(eintraege)
        try daten.write(to: manifestURL, options: .atomic)
    }
}
