import Foundation

/// Der Installationszustand einer App-Installation: `geraeteID` und der installationsweite logische
/// Zähler (Lamport-Uhr) aus ADR-009 §4.2.
///
/// Bewusst **nicht** `Codable`: Beide Werte gehören laut ADR-009 §4.2 und ADR-007 §4.7 zum
/// Installationszustand, nicht zum Nutzerinhalt. Sie liegen außerhalb des exportierten Bestands und
/// werden von keinem Import überschrieben – eine `Codable`-Konformität an dieser Stelle würde nahelegen,
/// dass dieser Typ Teil des JSON-Sicherungsformats (ADR-007) werden könnte, was er ausdrücklich nicht
/// ist. Wie und wo er lokal gespeichert wird, entscheidet die Persistenzschicht (`AusgabenPersistenz`,
/// ab P3) über `InstallationszustandSpeicher`.
public struct Installationszustand: Equatable, Sendable {
    /// Stabile, beim ersten Start erzeugte Kennung dieser Installation.
    public var geraeteID: UUID
    /// Persistenter logischer Zähler dieser Installation (Lamport-Uhr, ADR-009 §4.2).
    public var lokalerZaehler: Int64

    public init(geraeteID: UUID, lokalerZaehler: Int64 = 0) {
        self.geraeteID = geraeteID
        self.lokalerZaehler = lokalerZaehler
    }
}
