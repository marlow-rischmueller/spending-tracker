import AusgabenDomain
import SwiftUI

/// Oberflächen-Einheit für die Intervall-Auswahl (F-11): „Vierteljährlich" ist bewusst keine eigene
/// `Wiederholungseinheit`, sondern die Oberflächenabkürzung für `.monate` mit Vielfachem 3 – exakt wie
/// in der Fachlogik dokumentiert (`Wiederholungsintervall.swift`).
enum IntervallAnzeigeEinheit: String, CaseIterable, Identifiable {
    case tage, wochen, monate, vierteljaehrlich, jahre

    var id: String { rawValue }

    var einheit: Wiederholungseinheit {
        switch self {
        case .tage: return .tage
        case .wochen: return .wochen
        case .monate: return .monate
        case .vierteljaehrlich: return .monate
        case .jahre: return .jahre
        }
    }

    /// Vorgabewert für das Vielfache beim Wechsel auf diese Einheit; „Vierteljährlich" erzwingt 3.
    var vorgabeVielfaches: Int { self == .vierteljaehrlich ? 3 : 1 }

    static func anzeige(fuer einheit: Wiederholungseinheit, vielfaches: Int) -> IntervallAnzeigeEinheit {
        if einheit == .monate, vielfaches == 3 { return .vierteljaehrlich }
        switch einheit {
        case .tage: return .tage
        case .wochen: return .wochen
        case .monate: return .monate
        case .jahre: return .jahre
        }
    }

    /// Roher Lokalisierungsschlüssel – für `String(localized:)`-Aufrufe außerhalb von SwiftUI-`Text`
    /// (z. B. zum Zusammensetzen eines beschreibenden Fließtexts in `RegelDetailAnsicht`).
    var schluessel: String {
        switch self {
        case .tage: return "regeln.intervall.einheit.tage"
        case .wochen: return "regeln.intervall.einheit.wochen"
        case .monate: return "regeln.intervall.einheit.monate"
        case .vierteljaehrlich: return "regeln.intervall.einheit.vierteljaehrlich"
        case .jahre: return "regeln.intervall.einheit.jahre"
        }
    }

    var titel: LocalizedStringKey { LocalizedStringKey(schluessel) }
}

/// Formularabschnitt „Intervall": Einheit-Picker (inkl. „Vierteljährlich") plus Vielfaches-Stepper,
/// deaktiviert für „Vierteljährlich" (Vielfaches dort fest 3). Kein Anker-Feld – wird laut ADR-005
/// §4.3 aus dem Startdatum abgeleitet (`RegelAnlageAnsicht`) bzw. in `RegelRhythmusAendernAnsicht`
/// gesondert mit Vorschau behandelt.
struct IntervallAuswahl: View {
    @Binding var anzeigeEinheit: IntervallAnzeigeEinheit
    @Binding var vielfaches: Int

    var body: some View {
        Picker("regeln.intervall.einheit.titel", selection: $anzeigeEinheit) {
            ForEach(IntervallAnzeigeEinheit.allCases) { einheit in
                Text(einheit.titel).tag(einheit)
            }
        }
        .accessibilityIdentifier("regeln.intervall.einheit")
        .onChange(of: anzeigeEinheit) { _, neueEinheit in
            vielfaches = neueEinheit.vorgabeVielfaches
        }

        if anzeigeEinheit != .vierteljaehrlich {
            Stepper(value: $vielfaches, in: 1...365) {
                Text(String(format: String(localized: "regeln.intervall.vielfaches"), vielfaches))
            }
            .accessibilityIdentifier("regeln.intervall.vielfaches")
        }
    }
}
