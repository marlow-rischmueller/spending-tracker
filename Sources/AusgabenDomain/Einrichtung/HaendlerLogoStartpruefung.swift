import Foundation

/// Der P4-Abgleich beim App-Start und die Lebenszyklusregel für den zurückgestellten Bildbestand
/// (Matrix Abschnitt 6 und 7, Opus-Review-Befunde B-13 und B-8).
///
/// **Warum es diesen Lauf gibt (B-13).** Ein Import kann nach dem Datenbank-Commit abbrechen –
/// Prozessende, Absturz, entzogener Speicher. Dann stehen die neuen Deskriptoren in der Datenbank,
/// aber nur ein Teil der Dateien liegt am Platz, und der Bericht des Imports hat die Person nie
/// erreicht. Die Matrix sichert für diesen Fall zu: „Nächster App-Start führt P4 erneut aus und
/// benennt die Lücke." Genau das leistet dieser Typ – mit **derselben** Prüflogik wie der Import
/// (`HaendlerLogoAbgleich`), nicht mit einer zweiten, eigenen.
///
/// **Warum er den Rückstellbestand aufräumt (B-8).** `Haendlerlogos.vorherig/` ist der Rückweg zu den
/// Bildern vor einer vollständigen Wiederherstellung. Solange er existiert, setzt die
/// Verwaisten-Bereinigung aus – sonst könnte sie in einen noch unfertigen Bestand hineinlöschen.
/// Bisher konnte dieser Zustand jedoch **dauerhaft und unbemerkt** bestehen bleiben: Nur ein
/// vollständig erfolgreicher Wiederherstellungsimport räumte das Verzeichnis, ein Zusammenführen nie.
///
/// Die Regel lautet deshalb ab jetzt eindeutig:
///
/// > Ein zurückgestellter Bestand wird genau so lange aufbewahrt, wie mindestens eine Händlerzeile
/// > mit Logo-Deskriptor keine gültige Datei hat. Sobald der Abgleich sauber ist, wird er nicht mehr
/// > gebraucht und beim nächsten Start entfernt.
///
/// Das ist keine Abschwächung von E-9 („`.vorherig/` nur bei vollständigem Erfolg entfernen"),
/// sondern dieselbe Bedingung – nur später und wiederholt ausgewertet statt einmalig am Ende des
/// Imports. Damit endet der stille Dauerzustand: Entweder der Bestand wird nicht mehr gebraucht und
/// verschwindet, oder er wird gebraucht **und ist samt seiner Lücken sichtbar benannt**.
public struct HaendlerLogoStartpruefung: Sendable {

    /// Das Ergebnis des Startlaufs.
    public struct Ergebnis: Equatable, Sendable {
        /// Händlerzeilen mit Deskriptor, deren Datei fehlt, unlesbar ist oder nicht zur Prüfsumme passt.
        public let luecken: [LogoDateiFehler]
        /// Der geprüfte Händlerbestand – zum Auflösen der Namen in der Anzeige.
        public let haendler: [Haendler]
        /// Ob nach diesem Lauf noch ein zurückgestellter Bestand existiert.
        public let rueckstellbestandErhalten: Bool
        /// Ob dieser Lauf einen nicht mehr benötigten zurückgestellten Bestand entfernt hat.
        public let rueckstellbestandEntfernt: Bool

        public init(
            luecken: [LogoDateiFehler],
            haendler: [Haendler],
            rueckstellbestandErhalten: Bool,
            rueckstellbestandEntfernt: Bool
        ) {
            self.luecken = luecken
            self.haendler = haendler
            self.rueckstellbestandErhalten = rueckstellbestandErhalten
            self.rueckstellbestandEntfernt = rueckstellbestandEntfernt
        }

        /// Ob jede Händlerzeile mit Deskriptor eine gültige Datei hat.
        public var istVollstaendig: Bool { luecken.isEmpty }

        /// Ob die Person auf etwas hingewiesen werden muss.
        ///
        /// Ein erhaltener Rückstellbestand ohne Lücken kann nicht auftreten – dieser Lauf entfernt ihn
        /// dann –, wird hier aber trotzdem als Hinweisgrund geführt: Scheitert das Entfernen, bliebe
        /// die Bereinigung sonst erneut still ausgesetzt.
        public var erfordertHinweis: Bool { !luecken.isEmpty || rueckstellbestandErhalten }
    }

    public init() {}

    /// Führt den Abgleich aus und wendet die Lebenszyklusregel an.
    ///
    /// Reihenfolge ist wesentlich: **erst** abgleichen, **dann** über den Rückstellbestand
    /// entscheiden. Umgekehrt könnte der Bestand entfernt werden, bevor feststeht, ob er noch
    /// gebraucht wird.
    ///
    /// - Returns: Die Lücken, der geprüfte Bestand und der Zustand des Rückstellverzeichnisses.
    /// - Throws: Nur einen Fehler beim Lesen des Händlerbestands. Ein fehlgeschlagenes Entfernen des
    ///   Rückstellbestands wirft **nicht**: Es ist ein Aufräumschritt, kein Bestandsproblem, und
    ///   erscheint stattdessen als `rueckstellbestandErhalten` im Ergebnis.
    public func pruefen(
        haendlerRepository: any HaendlerRepository,
        logoSpeicher: any HaendlerLogoSpeicher
    ) async throws -> Ergebnis {
        let haendler = try await haendlerRepository.alle(einschliesslichArchivierter: true)
        let luecken = await HaendlerLogoAbgleich.luecken(haendler: haendler, logoSpeicher: logoSpeicher)

        var entfernt = false
        if luecken.isEmpty, await logoSpeicher.zurueckgestelltesVorhanden() {
            // Jede Händlerzeile mit Deskriptor hat eine gültige Datei – der Rückweg wird nicht mehr
            // gebraucht. Ihn jetzt zu entfernen ist der einzige Weg, die Verwaisten-Bereinigung
            // wieder freizugeben, ohne sie in einen unfertigen Bestand hineinlöschen zu lassen.
            do {
                try await logoSpeicher.zurueckgestelltesEntfernen()
                entfernt = true
            } catch {
                // Bewusst geschluckt: Der Bestand ist in Ordnung, nur das Aufräumen misslang. Das
                // Ergebnis weist den verbliebenen Rückstellbestand aus, damit er nicht still liegen
                // bleibt und die Bereinigung unbemerkt weiter aussetzt.
                entfernt = false
            }
        }

        return Ergebnis(
            luecken: luecken,
            haendler: haendler,
            rueckstellbestandErhalten: await logoSpeicher.zurueckgestelltesVorhanden(),
            rueckstellbestandEntfernt: entfernt
        )
    }
}
