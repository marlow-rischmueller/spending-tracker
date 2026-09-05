import Foundation

/// Der verbindliche Vier-Phasen-Ablauf für Händlerlogos beim Import (P9.1 Schritt 8, E-9, I-10).
///
/// **Warum die Datenbank zuerst und die Dateien danach kommen.** Logodateien liegen außerhalb der
/// Datenbank und können nicht Teil derselben SwiftData-Transaktion sein; ADR-007 §4.6 fordert „genau
/// einen Speichervorgang" ausdrücklich für den **Datenbestand**. Die Umkehrung – ein
/// fehlgeschlagener Bildschreibvorgang rollt die Wiederherstellung des gesamten Finanzbestands
/// zurück – wäre der deutlich schlechtere Ausfall: Ein Bild ist ersetzbar und durch einen erneuten
/// Import reproduzierbar, der Datenbestand nicht.
///
/// | Phase | Tätigkeit | Zusicherung |
/// |---|---|---|
/// | P1 Bereitstellen | Alle eingehenden Bytes prüfen und nach `.eingehend/` schreiben | Datenbank und Live-Dateien unberührt |
/// | P2 Datenbank | Genau ein `sichernMitRollback()` – als Closure hereingereicht | Atomarität unverändert; kein Logo-Code in der Transaktion |
/// | P3 Übernehmen | Nur nach erfolgreichem P2; nur die Dateien der tatsächlich gewinnenden Fassungen | Ein Dateifehler rollt den Finanzbestand nie zurück |
/// | P4 Abgleich | Jede Händlerzeile mit Deskriptor gegen Datei und Prüfsumme | Jede Lücke wird namentlich gemeldet |
///
/// **Der Gewinner wird gelesen, nicht nachgerechnet.** Welche Händlerfassung sich nach ADR-009
/// durchgesetzt hat, entscheidet der Schreibvorgang. Phase 3 liest deshalb den **tatsächlichen**
/// Endbestand aus der Datenbank und übernimmt genau die Dateien, deren Prüfsumme dem dort
/// gespeicherten Deskriptor entspricht. Die Merge-Regeln werden hier bewusst nicht ein zweites Mal
/// nachgebaut – eine zweite Kopie könnte von der ersten abweichen, und dann wäre die Datei einer
/// verlierenden Fassung live (E-8).
public struct HaendlerLogoImportAblauf: Sendable {
    public enum Modus: Equatable, Sendable {
        case zusammenfuehren
        case vollstaendigWiederherstellen
    }

    /// Das vollständige, prüfbare Ergebnis eines Logo-Imports (E-9 Phase 4).
    ///
    /// Als Wert mit getrennten Listen statt einer Meldungszeichenkette: Ein Test kann so belegen,
    /// dass **alle** betroffenen Händler mit dem jeweils richtigen Grund gemeldet werden, nicht nur
    /// der erste.
    public struct Bericht: Equatable, Sendable {
        /// Einträge, die schon die Prüfung oder das Bereitstellen nicht überstanden haben.
        public let bereitstellungsFehler: [LogoDateiFehler]
        /// Dateien, die nach erfolgreichem Datenbank-Commit nicht live werden konnten.
        public let uebernahmeFehler: [LogoDateiFehler]
        /// Händlerzeilen, die nach allen Phasen einen Deskriptor ohne passende Datei tragen.
        public let luecken: [LogoDateiFehler]
        /// Anzahl tatsächlich live gewordener Dateien.
        public let uebernommen: Int
        /// Ob ein zurückgestellter Bestand (`Haendlerlogos.vorherig/`) danach vorhanden ist.
        ///
        /// Wird **abgefragt, nicht aus einem Merker abgeleitet** (Opus-Review-Befund B-6): Das
        /// Zurückstellen kehrt bei leerem Live-Verzeichnis erfolgreich zurück, ohne etwas anzulegen,
        /// und kann umgekehrt mitten im Verschieben scheitern, nachdem bereits Dateien gesichert
        /// wurden. Nur die tatsächliche Abfrage beschreibt beide Fälle richtig.
        public let rueckstellbestandErhalten: Bool
        /// Das Zurückstellen des Live-Bestands schlug fehl (nur „vollständig wiederherstellen").
        ///
        /// Eigener Zustand statt eines Fehlers je Händler (Opus-Review-Befund B-5): Die anschließende
        /// Übernahme kann trotzdem gelingen, und dann wäre „nicht wiederhergestellt" je Händler
        /// schlicht falsch.
        public let zurueckstellenFehlgeschlagen: Bool
        /// Der Händlerbestand ließ sich nach dem Datenbank-Commit nicht lesen; der Abgleich konnte
        /// deshalb nicht stattfinden (Opus-Review-Befund B-2).
        ///
        /// **Der Datenbestand ist in diesem Fall trotzdem vollständig importiert.** Der Zustand ist
        /// kein gescheiterter Import, sondern ein unvollständiger Bericht – die Unterscheidung trägt
        /// den gesamten Vier-Phasen-Ablauf und darf der Person nicht verborgen bleiben.
        public let abgleichNichtMoeglich: Bool
        /// Der Händlerbestand nach dem Import – ausschließlich zum Auflösen der Namen im Bericht.
        public let beteiligteHaendler: [Haendler]

        public init(
            bereitstellungsFehler: [LogoDateiFehler],
            uebernahmeFehler: [LogoDateiFehler],
            luecken: [LogoDateiFehler],
            uebernommen: Int,
            rueckstellbestandErhalten: Bool,
            zurueckstellenFehlgeschlagen: Bool = false,
            abgleichNichtMoeglich: Bool = false,
            beteiligteHaendler: [Haendler] = []
        ) {
            self.bereitstellungsFehler = bereitstellungsFehler
            self.uebernahmeFehler = uebernahmeFehler
            self.luecken = luecken
            self.uebernommen = uebernommen
            self.rueckstellbestandErhalten = rueckstellbestandErhalten
            self.zurueckstellenFehlgeschlagen = zurueckstellenFehlgeschlagen
            self.abgleichNichtMoeglich = abgleichNichtMoeglich
            self.beteiligteHaendler = beteiligteHaendler
        }

        /// Ob jeder Händler mit Logo-Deskriptor am Ende eine passende Datei hat und kein Eintrag der
        /// Datei beanstandet wurde.
        public var istVollstaendig: Bool {
            bereitstellungsFehler.isEmpty && uebernahmeFehler.isEmpty && luecken.isEmpty
                && !zurueckstellenFehlgeschlagen && !abgleichNichtMoeglich
        }

        /// Alle Beanstandungen in einer Liste – für die Anzeige, ohne die Ursachen zu vermischen.
        public var alleFehler: [LogoDateiFehler] {
            bereitstellungsFehler + uebernahmeFehler + luecken
        }
    }

    public init() {}

    /// Führt P1 bis P4 aus.
    ///
    /// - Parameters:
    ///   - datenbankSchreiben: **P2.** Genau ein atomarer Schreibvorgang. Wirft dieser, werden die
    ///     bereitgestellten Dateien verworfen und der Fehler unverändert weitergereicht – Datenbank,
    ///     Live-Dateien und Deskriptoren bleiben dann exakt unverändert (T-24b).
    ///   - endbestandHaendler: Liest **nach** dem Commit den tatsächlichen Händlerbestand
    ///     (einschließlich archivierter). Grundlage für Phase 3 und Phase 4. Schlägt der Lesevorgang
    ///     fehl, wird das **nicht** geworfen, sondern als `Bericht.abgleichNichtMoeglich` gemeldet.
    /// - Throws: Ausschließlich den Fehler aus `datenbankSchreiben`, also ausschließlich **vor** dem
    ///   Commit. Ab dem erfolgreichen Commit verlässt kein Fehler mehr diese Methode
    ///   (Opus-Review-Befund B-2): Ein abgeschlossener, nicht mehr rücknehmbarer Import darf der
    ///   Person nie als gescheiterter Import erscheinen, weil sie sonst die Vorab-Sicherung
    ///   zurückspielte und genau die soeben importierten Daten vernichtete. Auch kein Dateifehler
    ///   wird geworfen – alle erscheinen im Bericht.
    public func ausfuehren(
        modus: Modus,
        logos: [HaendlerLogoFassung],
        bekannteHaendlerIDs: Set<UUID>,
        logoSpeicher: any HaendlerLogoSpeicher,
        datenbankSchreiben: () async throws -> Void,
        endbestandHaendler: () async throws -> [Haendler]
    ) async throws -> Bericht {

        // MARK: P1 – Bereitstellen
        let pruefung = HaendlerLogoImportPruefung.pruefen(logos: logos, bekannteHaendlerIDs: bekannteHaendlerIDs)
        let bereitstellungsFehler =
            pruefung.fehler + (await logoSpeicher.bereitstellen(pruefung.bereitzustellen))

        // MARK: P2 – Datenbank
        do {
            try await datenbankSchreiben()
        } catch {
            // Abbruch vor dem Commit: Der Bestand bleibt exakt wie vorher, `.eingehend/` wird
            // verworfen. Live-Dateien wurden bis hierher nicht angefasst – auch im Modus
            // „vollständig wiederherstellen" nicht, weil das Zurückstellen erst in P3 geschieht.
            await logoSpeicher.bereitgestellteVerwerfen()
            throw error
        }

        // MARK: P3 – Übernehmen
        //
        // Ab hier ist der Datenbestand geschrieben und **nicht mehr rücknehmbar**. Deshalb wirft
        // dieser Abschnitt nichts mehr: Jeder verbleibende Fehler ist ein Berichtszustand, damit ein
        // abgeschlossener Import der Person nie als gescheiterter Import erscheint (B-2).
        let endbestand: [Haendler]
        do {
            endbestand = try await endbestandHaendler()
        } catch {
            // Ohne den Endbestand lässt sich weder entscheiden, welche Datei zu welcher Zeile gehört,
            // noch abgleichen. Die bereitgestellten Dateien werden verworfen; ein erneuter Import
            // derselben Sicherung holt beides nach.
            await logoSpeicher.bereitgestellteVerwerfen()
            return Bericht(
                bereitstellungsFehler: bereitstellungsFehler,
                uebernahmeFehler: [],
                luecken: [],
                uebernommen: 0,
                rueckstellbestandErhalten: await logoSpeicher.zurueckgestelltesVorhanden(),
                abgleichNichtMoeglich: true
            )
        }

        // Einträge, deren Bereitstellung scheiterte, liegen nicht in `.eingehend/` – sie hier
        // auszuschließen verhindert eine zweite Meldung derselben Ursache (B-3).
        let gescheiterteBereitstellungen = Set(bereitstellungsFehler.map(\.haendlerID))
        let verfuegbar = pruefung.bereitzustellen.filter { !gescheiterteBereitstellungen.contains($0.haendlerID) }

        let deskriptoren = Dictionary(
            endbestand.compactMap { haendler in haendler.logo.map { (haendler.metadaten.id, $0) } },
            uniquingKeysWith: { erster, _ in erster }
        )
        // Genau die Dateien der Fassungen, die tatsächlich in der Datenbank stehen. Eine
        // Verliererfassung hat einen anderen Prüfsummenwert (oder gar keinen Deskriptor) und wird
        // dadurch nicht übernommen; ihre bereitgestellte Datei verwirft `uebernehmen(...)`.
        let zuUebernehmen =
            verfuegbar
            .filter { deskriptoren[$0.haendlerID]?.pruefsumme == $0.deskriptor.pruefsumme }
            .map(\.haendlerID)

        var zurueckgestellt = false
        var zurueckstellenFehlgeschlagen = false
        if modus == .vollstaendigWiederherstellen {
            do {
                // Verschieben, nicht löschen: Bricht die Übernahme danach ab, ist der vorherige
                // Bestand noch da und im Bericht benannt.
                try await logoSpeicher.liveVerzeichnisZurueckstellen()
                zurueckgestellt = true
            } catch {
                // Ohne Rückstellung wird trotzdem übernommen – der Datenbestand steht bereits, und
                // ein nicht verschiebbares Live-Verzeichnis darf den Import nicht zurückdrehen. Der
                // Fehlschlag ist ein eigener Berichtszustand und **kein** Fehler je Händler (B-5):
                // Die Übernahme kann gleich darauf gelingen.
                zurueckstellenFehlgeschlagen = true
            }
        }

        var uebernahmeFehler = await logoSpeicher.uebernehmen(haendlerIDs: zuUebernehmen)
        let gescheiterteUebernahmen = Set(uebernahmeFehler.map(\.haendlerID))
        var uebernommen = zuUebernehmen.filter { !gescheiterteUebernahmen.contains($0) }.count

        // **Nachzuordnung über die Prüfsumme** (Opus-Review-Befund B-1). Eine Händlerzeile kann einen
        // Logo-Deskriptor tragen, ohne dass ein Logo-Eintrag ihre ID nennt: Ein Merge-Duplikat aus
        // „beide behalten" erhält nach ADR-009 §4.3 eine **neue** UUID und übernimmt dabei den
        // Deskriptor der eingehenden Fassung. Ohne diesen Schritt bliebe es dauerhaft ohne Bild – und
        // wäre auch durch einen erneuten Import nicht heilbar, weil dabei nur ein weiteres Duplikat
        // mit wiederum neuer UUID entstünde. Das verletzte die verbindliche Reparaturzusicherung
        // (E-9, I-10). Die Prüfsumme ist der vorgesehene Anker (siehe `ImportKonfliktAnwendung`).
        //
        // Die Bytes liegen bereits geprüft im Arbeitsspeicher (höchstens 256 KB je Logo, E-5); der
        // Speicher schreibt sie atomar und bestätigt sie erneut gegen die Prüfsumme.
        let verfuegbarNachPruefsumme = Dictionary(
            verfuegbar.map { ($0.deskriptor.pruefsumme, $0) },
            uniquingKeysWith: { erster, _ in erster }
        )
        let bereitsZugeordnet = Set(zuUebernehmen)
        for haendler in endbestand {
            guard let deskriptor = haendler.logo,
                !bereitsZugeordnet.contains(haendler.metadaten.id),
                let quelle = verfuegbarNachPruefsumme[deskriptor.pruefsumme]
            else { continue }
            // Eine bereits gültige Datei wird nicht erneut geschrieben.
            guard await logoSpeicher.befund(haendlerID: haendler.metadaten.id, deskriptor: deskriptor) != .gueltig
            else { continue }
            do {
                try await logoSpeicher.schreiben(
                    haendlerID: haendler.metadaten.id,
                    daten: quelle.daten,
                    kantenlaenge: deskriptor.kantenlaenge
                )
                uebernommen += 1
            } catch let fehler as LogoDateiFehler {
                uebernahmeFehler.append(fehler)
            } catch {
                uebernahmeFehler.append(LogoDateiFehler(haendlerID: haendler.metadaten.id, art: .nichtSchreibbar))
            }
        }

        // MARK: P4 – Abgleich und Bericht
        var luecken: [LogoDateiFehler] = []
        for haendler in endbestand {
            guard let deskriptor = haendler.logo else { continue }
            let befund = await logoSpeicher.befund(haendlerID: haendler.metadaten.id, deskriptor: deskriptor)
            switch befund {
            case .gueltig:
                continue
            case .fehlt:
                luecken.append(LogoDateiFehler(haendlerID: haendler.metadaten.id, art: .dateiFehlt))
            case .pruefsummeAbweichend:
                luecken.append(LogoDateiFehler(haendlerID: haendler.metadaten.id, art: .pruefsummeAbweichend))
            case .nichtLesbar:
                luecken.append(LogoDateiFehler(haendlerID: haendler.metadaten.id, art: .nichtLesbar))
            }
        }

        let vollstaendig =
            bereitstellungsFehler.isEmpty && uebernahmeFehler.isEmpty && luecken.isEmpty
            && !zurueckstellenFehlgeschlagen
        // Nur wenn **dieser Lauf** zurückgestellt hat und vollständig erfolgreich war. Ein Lauf, der
        // gar nicht erst zurückstellen konnte, räumt deshalb nichts weg.
        //
        // Ein bereits vorhandenes `.vorherig/` aus einem früheren, gescheiterten Import wird dabei
        // **mit** entfernt: `liveVerzeichnisZurueckstellen()` verschmilzt den aktuellen Live-Bestand
        // in dasselbe Verzeichnis hinein, beide Stände sind danach nicht mehr trennbar. Das ist
        // vertretbar, weil nach einem vollständig erfolgreichen Import jede Händlerzeile mit
        // Deskriptor eine prüfsummenrichtige Datei hat – dann wird kein Rückweg mehr gebraucht
        // (Opus-Nachprüfung N-2: der frühere Kommentar behauptete hier fälschlich, der ältere
        // Rückweg bliebe unangetastet).
        if zurueckgestellt, vollstaendig {
            try? await logoSpeicher.zurueckgestelltesEntfernen()
        }

        return Bericht(
            bereitstellungsFehler: bereitstellungsFehler,
            uebernahmeFehler: uebernahmeFehler,
            luecken: luecken,
            uebernommen: uebernommen,
            rueckstellbestandErhalten: await logoSpeicher.zurueckgestelltesVorhanden(),
            zurueckstellenFehlgeschlagen: zurueckstellenFehlgeschlagen,
            beteiligteHaendler: endbestand
        )
    }
}
