import AusgabenDomain
import Foundation

/// Formularzustand für die Vorlagenfelder einer wiederkehrenden Regel (F-13: Betrag, Kategorie,
/// optionale Unterkategorie, Händler, Zahlungsquelle, Notiz) – gemeinsam von `RegelAnlageAnsicht` und
/// `RegelInhaltAendernAnsicht` verwendet (`VorlagenFelderAbschnitte`).
///
/// **Bewusst kein Freitext-Händler wie in `ErfassungDetailAnsicht`:** `WiederholungsRegelAnlage.anlegen(...)`/
/// `WiederholungsRegelAenderung.aendern(...)` kennen – anders als `AusgabeErfassung.speichern(...)` –
/// keinen `neuerHaendler`-Parameter für eine atomare gemeinsame Anlage. Ein zweistufiges „erst Händler,
/// dann Regel" wäre exakt das Muster, das für einmalige Ausgaben bereits als Opus-Review-Befund
/// (P5-Nachbesserung, „erst Händler, dann Ausgabe") verworfen wurde. Der Händler ist deshalb eine reine
/// Auswahl aus bestehenden Händlern; ein neuer Händler wird zuerst regulär in der Verwaltung angelegt.
@Observable
final class VorlagenFelderZustand {
    var betragEingabe: String
    var kategorieID: UUID?
    var unterkategorieID: UUID?
    var haendlerID: UUID?
    var zahlungsquelleID: UUID?
    var notiz: String

    var unterkategorien: [Unterkategorie] = []
    var haendler: [Haendler] = []
    var zahlungsquellen: [Zahlungsquelle] = []
    /// Zusätzliche, ggf. archivierte Kategorie/Unterkategorie/Händler/Zahlungsquelle einer bereits
    /// bestehenden Vorlage, die nicht mehr unter den aktiven Elementen erscheint – analog
    /// `ErfassungDetailAnsicht.zusaetzlicheKategorie` (Kapitel 5: Historie bleibt auswertbar).
    var zusaetzlicheKategorie: Kategorie?

    var betragFehler: GeldbetragFehler?
    var betragFehlerAufgabe: Task<Void, Never>?

    init(vorbelegteVorlage: WiederholungsVorlage? = nil) {
        betragEingabe = vorbelegteVorlage?.betrag.formatiert() ?? ""
        kategorieID = vorbelegteVorlage?.kategorieID
        unterkategorieID = vorbelegteVorlage?.unterkategorieID
        haendlerID = vorbelegteVorlage?.haendlerID
        zahlungsquelleID = vorbelegteVorlage?.zahlungsquelleID
        notiz = vorbelegteVorlage?.notiz ?? ""
    }

    var betragIstGueltig: Bool { (try? Geldbetrag.auswerten(betragEingabe)) != nil }
    var kategorieIstGesetzt: Bool { kategorieID != nil }

    /// Baut aus dem aktuellen Formularzustand eine `WiederholungsVorlage`. Wirft, wenn keine Kategorie
    /// gewählt oder der Betrag ungültig ist – Aufrufer prüfen `kategorieIstGesetzt`/`betragIstGueltig`
    /// bereits vorher für den „Speichern"-Button, dies ist die zweite Verteidigungslinie.
    func vorlageErzeugen() throws -> WiederholungsVorlage {
        guard let kategorieID else { throw VorlagenFelderFehler.kategorieFehlt }
        let betrag = try Geldbetrag.auswerten(betragEingabe)
        let getrimmteNotiz = notiz.trimmingCharacters(in: .whitespacesAndNewlines)
        return WiederholungsVorlage(
            betrag: betrag,
            kategorieID: kategorieID,
            unterkategorieID: unterkategorieID,
            haendlerID: haendlerID,
            zahlungsquelleID: zahlungsquelleID,
            notiz: getrimmteNotiz.isEmpty ? nil : getrimmteNotiz
        )
    }
}

enum VorlagenFelderFehler: Error, Equatable {
    case kategorieFehlt
}

extension VorlagenFelderFehler: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .kategorieFehlt:
            return String(localized: "regeln.fehler.kategorie_fehlt")
        }
    }
}
