import Foundation

/// Prüft die Logo-Einträge einer Sicherungsdatei, **bevor** eine einzige Datei geschrieben wird
/// (P9.1 Schritt 8, E-9 Phase 1).
///
/// Reine Funktion ohne Dateisystem- und Datenbankzugriff. Sie beantwortet ausschließlich die Frage,
/// welche Einträge überhaupt in Frage kommen; **welcher Händler am Ende gewinnt und damit welche
/// Datei tatsächlich übernommen wird, entscheidet erst der Abgleich nach dem Datenbank-Commit**
/// gegen die real geschriebenen Händlerzeilen (E-8). Diese Trennung ist Absicht: Die Merge-Regeln
/// nach ADR-009 werden hier **nicht** ein zweites Mal nachgebaut, sondern ihr Ergebnis wird gelesen.
public enum HaendlerLogoImportPruefung {

    /// Die geprüften Einträge und alle Befunde.
    public struct Ergebnis: Equatable, Sendable {
        /// Einträge, deren Bytes in sich stimmig sind und deren Händler die Datei kennt.
        public let bereitzustellen: [BereitgestelltesLogo]
        /// Alle Beanstandungen – vollständig, nicht nur die erste.
        public let fehler: [LogoDateiFehler]

        public init(bereitzustellen: [BereitgestelltesLogo], fehler: [LogoDateiFehler]) {
            self.bereitzustellen = bereitzustellen
            self.fehler = fehler
        }
    }

    /// Prüft in fester Reihenfolge: Duplikate → Händlerbezug → Base64 → Format → Kantenlänge →
    /// Dateigröße → Prüfsumme.
    ///
    /// - Parameter bekannteHaendlerIDs: Die Händler-IDs **der Sicherungsdatei selbst**. Ein Logo zu
    ///   einer dort unbekannten ID ist in jedem Importmodus fehlerhaft und wird nie geschrieben.
    /// - Returns: Die bereitzustellenden Einträge und **alle** Fehler. Ein fehlerhafter Eintrag
    ///   verhindert nie die Prüfung der übrigen.
    public static func pruefen(
        logos: [HaendlerLogoFassung],
        bekannteHaendlerIDs: Set<UUID>
    ) -> Ergebnis {
        var bereitzustellen: [BereitgestelltesLogo] = []
        var fehler: [LogoDateiFehler] = []

        // Ein Händler mit mehreren Einträgen: Welcher gälte, wäre reine Reihenfolgenfrage. Deshalb
        // wird **keiner** der beteiligten Einträge übernommen und der Händler einmal gemeldet.
        var anzahlJeHaendler: [UUID: Int] = [:]
        for logo in logos {
            anzahlJeHaendler[logo.haendlerID, default: 0] += 1
        }
        var bereitsGemeldeteDuplikate: Set<UUID> = []

        for logo in logos {
            let haendlerID = logo.haendlerID

            if anzahlJeHaendler[haendlerID, default: 0] > 1 {
                if bereitsGemeldeteDuplikate.insert(haendlerID).inserted {
                    fehler.append(LogoDateiFehler(haendlerID: haendlerID, art: .doppelterEintrag))
                }
                continue
            }
            guard bekannteHaendlerIDs.contains(haendlerID) else {
                fehler.append(LogoDateiFehler(haendlerID: haendlerID, art: .unbekannterHaendler))
                continue
            }
            guard let daten = logo.daten() else {
                fehler.append(LogoDateiFehler(haendlerID: haendlerID, art: .ungueltigeDaten))
                continue
            }
            guard logo.format == HaendlerLogo.formatJpeg else {
                fehler.append(LogoDateiFehler(haendlerID: haendlerID, art: .formatUngueltig(format: logo.format)))
                continue
            }
            guard logo.kantenlaenge == HaendlerLogo.standardKantenlaenge else {
                fehler.append(
                    LogoDateiFehler(
                        haendlerID: haendlerID,
                        art: .kantenlaengeUngueltig(kantenlaenge: logo.kantenlaenge)
                    )
                )
                continue
            }
            guard daten.count <= HaendlerLogo.maximaleByteGroesse else {
                fehler.append(LogoDateiFehler(haendlerID: haendlerID, art: .zuGross(byteGroesse: daten.count)))
                continue
            }
            let deskriptor = logo.deskriptor(byteGroesse: daten.count)
            guard deskriptor.passtZu(daten: daten) else {
                fehler.append(LogoDateiFehler(haendlerID: haendlerID, art: .pruefsummeAbweichend))
                continue
            }
            bereitzustellen.append(
                BereitgestelltesLogo(haendlerID: haendlerID, daten: daten, deskriptor: deskriptor)
            )
        }

        return Ergebnis(bereitzustellen: bereitzustellen, fehler: fehler)
    }
}
