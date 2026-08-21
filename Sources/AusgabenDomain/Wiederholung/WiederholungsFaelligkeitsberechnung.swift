import Foundation

/// Berechnet die fachlich fälligen Termine einer Serie – das Herzstück von P7 (ADR-005 §4.5).
///
/// Reine, persistenzfreie Kernlogik: kennt weder `WiederholungsErzeugung` noch irgendeine
/// Repository-Abhängigkeit. `versionen` wird in **Zeitplan-Epochen** partitioniert statt pro Version
/// neu ab `wirksamAb` zu starten – nur so bleibt eine reine Inhaltsänderung (Betrag) tatsächlich ohne
/// Wirkung auf die Fälligkeitsdaten (K3, Invariante 4 der P7-Akzeptanzmatrix). Eine naive
/// Pro-Version-Neuberechnung würde denselben stillen Anker-Fehler reproduzieren, den K3 gerade
/// ausschließen soll.
public enum WiederholungsFaelligkeitsberechnung {
    public struct FaelligerTermin: Equatable, Sendable {
        public let datum: Kalendertag
        /// Die Version, deren Vorlage für diesen Termin inhaltlich zuständig ist.
        public let inhaltsVersion: WiederholungsRegelVersion
    }

    /// Liefert alle fachlich fälligen Termine im Bereich `[serie.erzeugungAb, bis]`, die weder bereits
    /// einen Vorkommnis-Eintrag (`bereitsVorhanden`, gleich welchen Status) besitzen noch von einer
    /// Pause abgedeckt sind.
    ///
    /// - Parameter versionen: Muss lückenlos, überlappungsfrei und nach `wirksamAb` aufsteigend
    ///   sortiert sein (Zusicherung des Aufrufers/der Repository-Schicht).
    public static func faelligeTermine(
        serie: WiederholungsSerie,
        versionen: [WiederholungsRegelVersion],
        pausen: [Wiederholungspause],
        bereitsVorhanden: Set<Kalendertag>,
        bis: Kalendertag
    ) -> [FaelligerTermin] {
        var ergebnis: [FaelligerTermin] = []
        for epoche in zeitplanEpochen(versionen) {
            guard let erste = epoche.first, let letzte = epoche.last else { continue }
            let start = max(erste.wirksamAb, serie.erzeugungAb)
            var endeKandidaten = [letzte.wirksamBis ?? bis, bis]
            if let beendetAm = serie.beendetAm {
                endeKandidaten.append(beendetAm.plus(tage: -1))
            }
            guard let ende = endeKandidaten.min(), start <= ende else { continue }

            var kandidat = erste.intervall.ersterTermin(aufOderNach: start, anker: erste.anker)
            while kandidat <= ende {
                if !istInnerhalbEinerPause(kandidat, pausen: pausen), !bereitsVorhanden.contains(kandidat) {
                    if let zustaendigeVersion = version(fuer: kandidat, in: epoche) {
                        ergebnis.append(FaelligerTermin(datum: kandidat, inhaltsVersion: zustaendigeVersion))
                    }
                }
                kandidat = erste.intervall.naechsterTermin(nach: kandidat, anker: erste.anker)
            }
        }
        return ergebnis
    }

    /// Partitioniert `versionen` in fortlaufende Gruppen mit identischem `(intervall, anker)`. Ein
    /// Wechsel eines der beiden Werte beginnt eine neue Epoche.
    private static func zeitplanEpochen(_ versionen: [WiederholungsRegelVersion]) -> [[WiederholungsRegelVersion]] {
        var epochen: [[WiederholungsRegelVersion]] = []
        for version in versionen {
            if let letzteEpoche = epochen.last, let vorherigeVersion = letzteEpoche.last,
                vorherigeVersion.intervall == version.intervall, vorherigeVersion.anker == version.anker
            {
                epochen[epochen.count - 1].append(version)
            } else {
                epochen.append([version])
            }
        }
        return epochen
    }

    private static func istInnerhalbEinerPause(_ datum: Kalendertag, pausen: [Wiederholungspause]) -> Bool {
        pausen.contains { pause in
            guard let bis = pause.bis else { return pause.von <= datum }
            return pause.von <= datum && datum <= bis
        }
    }

    /// Die Version aus `epoche`, deren `[wirksamAb, wirksamBis]` `datum` enthält.
    private static func version(
        fuer datum: Kalendertag,
        in epoche: [WiederholungsRegelVersion]
    ) -> WiederholungsRegelVersion? {
        epoche.first { version in
            guard let wirksamBis = version.wirksamBis else { return version.wirksamAb <= datum }
            return version.wirksamAb <= datum && datum <= wirksamBis
        }
    }
}
