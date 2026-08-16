import AusgabenDomain
import Foundation

/// Zeitspanne, bevor ein erkannter Betragsfehler tatsächlich angezeigt wird. Ohne diese Verzögerung
/// wertet `betragFehlerVerzoegertAnzeigen(...)` bei jedem Tastendruck neu aus – eine Eingabesequenz wie
/// "12," vor "12,50" würde dann kurzzeitig als ungültiges Format aufblitzen, obwohl die Person nur noch
/// nicht fertig getippt hat (Opus-Review-Befund B-19, P5-Nachbesserung Runde 4). Lang genug, um die
/// Tastendruck-zu-Tastendruck-Verzögerung von `XCUIElement.typeText(_:)` sicher zu überbrücken, kurz
/// genug, um bei echtem Innehalten weiterhin als "unmittelbar" wahrgenommen zu werden.
let betragFehlerVerzoegerung: Duration = .milliseconds(500)

/// Wertet `text` aus und ruft `anzeigen` auf: sofort mit `nil` bei leerer oder gültiger Eingabe (kein
/// Grund zur Verzögerung – das Verschwinden einer bereits sichtbaren Meldung soll nicht hinter der
/// Verzögerung zurückbleiben), sonst verzögert mit dem Fehler, sofern in der Zwischenzeit keine neuere
/// Eingabe erfolgt ist. `bisherigeAufgabe` hält die zuletzt gestartete Verzögerung fest, damit jeder
/// neue Aufruf die vorherige, noch wartende Anzeige abbricht – geteilte Logik für Schnellerfassung
/// (`ErfassungAnsicht`) und Detailformular (`ErfassungDetailAnsicht`), die sich sonst hätte
/// verdoppeln müssen.
@MainActor
func betragFehlerVerzoegertAnzeigen(
    fuer text: String,
    bisherigeAufgabe: inout Task<Void, Never>?,
    anzeigen: @escaping (GeldbetragFehler?) -> Void
) {
    bisherigeAufgabe?.cancel()
    let getrimmt = text.trimmingCharacters(in: .whitespaces)
    guard !getrimmt.isEmpty else {
        anzeigen(nil)
        return
    }
    do {
        _ = try Geldbetrag.auswerten(text)
        anzeigen(nil)
    } catch {
        bisherigeAufgabe = Task {
            try? await Task.sleep(for: betragFehlerVerzoegerung)
            guard !Task.isCancelled else { return }
            anzeigen(error)
        }
    }
}

/// Konkrete, deutsche Meldung für einen Betragsfehler (F-03). Bildet `ueberlaufBeiAddition` bewusst auf
/// denselben Text wie `betragAusserhalbDesBereichs` ab: Aus Sicht der Eingabevalidierung ist eine
/// absurd lange Ziffernfolge "außerhalb des gültigen Wertebereichs", keine "Berechnung", die die
/// Person ausgelöst hätte (Opus-Review-Befund N-6) – der `cent`-Wert im Platzhalterfehler wird dabei
/// nicht verwendet, `GeldbetragFehler.errorDescription` interpoliert ihn nicht. Nutzt
/// `localizedDescription` statt des optionalen `errorDescription` (Opus-Review-Befund N-7), damit kein
/// Aufrufer einen `?? ""`-Leerfall behandeln muss.
func betragFehlermeldungsText(_ fehler: GeldbetragFehler) -> String {
    switch fehler {
    case .betragAusserhalbDesBereichs, .ueberlaufBeiAddition:
        return GeldbetragFehler.betragAusserhalbDesBereichs(cent: 0).localizedDescription
    case .ungueltigesFormat:
        return fehler.localizedDescription
    }
}
