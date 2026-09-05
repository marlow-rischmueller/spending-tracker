import AusgabenDomain
import SwiftUI

/// Hält das Ergebnis des P4-Abgleichs beim App-Start, damit die Oberfläche es benennen kann
/// (Matrix Abschnitt 6, Opus-Review-Befunde B-13 und B-8).
///
/// **Warum ein eigener, beobachtbarer Halter.** Der Abgleich läuft beim Start im Hintergrund – er
/// darf den Start nicht blockieren und nichts halb Veröffentlichtes hinterlassen. Sein Ergebnis
/// entsteht damit später als die Wurzelansicht und braucht eine Stelle, an der die Oberfläche es
/// nachträglich abholen kann.
///
/// Die Anzeige selbst liegt in `SicherungenAnsicht`: Dort steht der Import, der die Lücke tatsächlich
/// repariert (E-9, I-10). Ein blockierender Hinweis beim Start wäre der falsche Ort – er unterbräche
/// die Schnellerfassung (Kapitel 4) für einen Zustand, der sichtbar, aber nicht dringend ist. Die
/// betroffenen Händler tragen unabhängig davon weiterhin ihren eigenen Hinweis „Logo nicht lesbar"
/// in der Verwaltung (E-7).
@Observable
final class LogoStartbefund {
    /// `nil`, solange der Startlauf nicht abgeschlossen ist.
    private(set) var ergebnis: HaendlerLogoStartpruefung.Ergebnis?

    /// Ob die Person auf etwas hingewiesen werden muss.
    var erfordertHinweis: Bool { ergebnis?.erfordertHinweis ?? false }

    @MainActor
    func setzen(_ neuesErgebnis: HaendlerLogoStartpruefung.Ergebnis) {
        ergebnis = neuesErgebnis
    }

    /// Blendet den Hinweis aus, nachdem die Person ihn gesehen hat. Der Zustand selbst bleibt
    /// bestehen – er verschwindet erst, wenn ein erneuter Import die Dateien wiederherstellt und der
    /// nächste Startlauf keine Lücke mehr findet.
    @MainActor
    func hinweisSchliessen() {
        ergebnis = nil
    }
}

private struct LogoStartbefundKey: EnvironmentKey {
    static let defaultValue: LogoStartbefund? = nil
}

extension EnvironmentValues {
    /// `nil` in Vorschauen und solange die Persistenz nicht initialisiert ist.
    var logoStartbefund: LogoStartbefund? {
        get { self[LogoStartbefundKey.self] }
        set { self[LogoStartbefundKey.self] = newValue }
    }
}
