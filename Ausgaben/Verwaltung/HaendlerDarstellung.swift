import AusgabenDomain
import SwiftUI

/// Der zentrale Darstellungsbaustein eines Händlers (E-7): die einzige Stelle, an der die
/// Fallbackkette Logo → Symbol → `storefront` in der Oberfläche umgesetzt wird.
///
/// Die **Regel** selbst liegt in `HaendlerAnzeige` (Domäne) und ist dort ohne Simulator geprüft;
/// diese Ansicht besorgt nur den Dateibefund und zeichnet das Ergebnis. Eine zweite, abweichende
/// Reihenfolge kann dadurch nicht entstehen.
///
/// **Verändert nie den Datensatz** (I-7): Eine fehlende oder prüfsummenfalsche Datei führt zum
/// Rückfall auf Symbol bzw. Ersatzsymbol, nicht zum Löschen des Deskriptors – dieser ist der Anker,
/// an dem ein erneuter Import die Datei wiederherstellt (E-9).
struct HaendlerDarstellung: View {
    let haendler: Haendler
    let logoSpeicher: any HaendlerLogoSpeicher
    var kantenlaenge: CGFloat = 24
    /// Ist ein Präfix gesetzt, trägt das Bild eine Kennung der Form `<präfix>.<symbolname>` bzw.
    /// `<präfix>.logo` und bleibt für Bedienhilfen sichtbar – gedacht für Stellen, an denen das Bild
    /// selbst der Inhalt einer Zeile ist (Detailansicht).
    ///
    /// Ohne Präfix ist das Bild `accessibilityHidden` (Matrix §9): In Listen ist es nie alleiniger
    /// Bedeutungsträger, dort trägt die umgebende Zeile Name und Kategorie als Text.
    var kennungPraefix: String?

    @State private var logoBild: UIImage?
    @State private var befund: LogoBefund?

    private var anzeige: HaendlerAnzeige {
        HaendlerAnzeige.ermitteln(haendler: haendler, logoBefund: befund)
    }

    private var kennung: String? {
        guard let kennungPraefix else { return nil }
        switch anzeige {
        case .logo: return "\(kennungPraefix).logo"
        case .symbol(let name): return "\(kennungPraefix).\(name)"
        case .ersatzsymbol: return "\(kennungPraefix).\(HaendlerAnzeige.ersatzsymbolName)"
        }
    }

    var body: some View {
        Group {
            if anzeige == .logo, let logoBild {
                Image(uiImage: logoBild)
                    .resizable()
                    .scaledToFill()
                    .frame(width: kantenlaenge, height: kantenlaenge)
                    .clipShape(RoundedRectangle(cornerRadius: kantenlaenge / 5))
            } else {
                Image(systemName: anzeige.symbolname ?? HaendlerAnzeige.ersatzsymbolName)
                    .foregroundStyle(Color.accentColor)
                    .frame(width: kantenlaenge, height: kantenlaenge)
            }
        }
        .accessibilityHidden(kennungPraefix == nil)
        .accessibilityIdentifier(kennung ?? "")
        // Die Prüfsumme als Aufgabenkennung: Wechselt das Logo (oder fällt es weg), wird die Datei
        // erneut geprüft und geladen; bei einer bloßen Namensänderung passiert nichts.
        .task(id: haendler.logo?.pruefsumme) { await logoLaden() }
    }

    private func logoLaden() async {
        guard let deskriptor = haendler.logo else {
            befund = nil
            logoBild = nil
            return
        }
        let ermittelterBefund = await logoSpeicher.befund(haendlerID: haendler.metadaten.id, deskriptor: deskriptor)
        befund = ermittelterBefund
        guard ermittelterBefund.istGueltig,
            let daten = try? await logoSpeicher.lesen(haendlerID: haendler.metadaten.id, deskriptor: deskriptor)
        else {
            logoBild = nil
            return
        }
        logoBild = HaendlerLogoAufbereiter.bild(ausLogodaten: daten)
    }
}

/// Listenzeile eines Händlers in der Verwaltung: Darstellung nach E-7, Name und – wie bei den
/// übrigen Stammdaten – ein sichtbarer Hinweis auf die Archivierung.
///
/// Eigene Zeile statt `StammdatenZeile`, weil diese ein reines Systemsymbol zeichnet und keinen
/// Dateibefund kennt; `StammdatenZeile` bleibt dadurch für Kategorien, Unterkategorien und
/// Zahlungsquellen unverändert.
struct HaendlerZeile: View {
    let haendler: Haendler
    let logoSpeicher: any HaendlerLogoSpeicher

    var body: some View {
        HStack {
            HaendlerDarstellung(haendler: haendler, logoSpeicher: logoSpeicher)
            Text(haendler.anzeigename)
            if haendler.archiviert {
                Spacer()
                Text("stammdaten.archiviert")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .foregroundStyle(haendler.archiviert ? .secondary : .primary)
    }
}
