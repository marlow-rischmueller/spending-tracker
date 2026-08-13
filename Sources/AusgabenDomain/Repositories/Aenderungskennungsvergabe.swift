import Foundation

/// Reine Implementierung der Vergaberegel für Änderungskennungen aus ADR-009 §4.3.
///
/// Bewusst als eigenständige, von jeder Persistenz unabhängige Funktion: Die Formel selbst
/// (`neueRevision = max(lokalerZaehler, revision der Entität) + 1`) enthält keine Datenbank- oder
/// SwiftData-Abhängigkeit und ist damit reine Fachlogik im Sinne von ADR-003 – sie gehört ins
/// Fachdomänen-Paket, auch wenn ihre Aufrufer (die konkreten Repository-Implementierungen) erst mit
/// `AusgabenPersistenz` ab P3 entstehen. Das erfüllt die Vorgabe aus ADR-009 §6: „Jede schreibende
/// Operation der Repository-Schicht vergibt die Änderungskennung nach 4.3. Das ist eine Zusicherung
/// dieser Schicht, nicht der Aufrufer."
public enum Aenderungskennungsvergabe {

    /// Vergibt eine neue Änderungskennung für eine lokale fachliche Änderung (Anlegen, Bearbeiten,
    /// Wiederherstellen, endgültiges Löschen – ADR-009 §4.3) und hebt dabei `lokalerZaehler` im
    /// gegebenen `installationszustand` an.
    ///
    /// - Parameter vorherigeRevision: Die Revision der bereits gespeicherten Fassung dieser Entität,
    ///   oder `0`, wenn die Entität neu angelegt wird. Bewusst als Parameter statt aus der Entität
    ///   selbst gelesen: Nur die Repository-Schicht kennt die tatsächlich gespeicherte Vorgängerfassung
    ///   – die vom Aufrufer übergebene Entität könnte eine veraltete oder frei erfundene Revision
    ///   tragen, die hier keine Rolle spielen darf.
    public static func vergeben(
        installationszustand: inout Installationszustand,
        vorherigeRevision: Int64
    ) -> Aenderungskennung {
        let neueRevision = max(installationszustand.lokalerZaehler, vorherigeRevision) + 1
        installationszustand.lokalerZaehler = neueRevision
        return Aenderungskennung(revision: neueRevision, geraeteID: installationszustand.geraeteID)
    }

    /// Berechnet vollständige `EntitaetsMetadaten` für einen Schreibvorgang: Bei Neuanlage
    /// (`bestehend == nil`) wird `erstelltAm` auf `heute` gesetzt und mit Revision 0 als Vorgänger
    /// gerechnet; bei einer Aktualisierung bleibt `erstelltAm` der bestehenden Fassung erhalten.
    /// `geaendertAm` ist in beiden Fällen `heute`, die Änderungskennung wird über `vergeben(...)` neu
    /// vergeben.
    ///
    /// Dies ist der Baustein, den eine Repository-Implementierung in `speichern(_:heute:)` aufruft, um
    /// die vom Aufrufer übergebenen (und für diesen Zweck irrelevanten) Metadaten der Entität durch die
    /// tatsächlich gültigen zu ersetzen (`EntitaetMitMetadaten.mitMetadaten(_:)`).
    public static func metadatenFuerSchreiben(
        id: UUID,
        bestehend: EntitaetsMetadaten?,
        heute: Kalendertag,
        installationszustand: inout Installationszustand
    ) throws(EntitaetsMetadatenFehler) -> EntitaetsMetadaten {
        let erstelltAm = bestehend?.erstelltAm ?? heute
        let vorherigeRevision = bestehend?.aenderungskennung.revision ?? 0
        let neueKennung = vergeben(installationszustand: &installationszustand, vorherigeRevision: vorherigeRevision)
        return try EntitaetsMetadaten(
            id: id,
            erstelltAm: erstelltAm,
            geaendertAm: heute,
            aenderungskennung: neueKennung
        )
    }
}
