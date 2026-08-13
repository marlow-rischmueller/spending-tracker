import Foundation

/// Die in F-18 vorgesehenen Arten von Auswertungszeiträumen.
///
/// „Kalenderjahr“ (ohne Zusatz) bezeichnet stets das aktuelle Kalenderjahr, analog zu
/// „aktueller Monat“ – die Spezifikation sieht kein frei wählbares Jahr vor, nur einen frei
/// wählbaren Monat.
public enum Auswertungszeitraumart: Equatable, Hashable, Sendable {
    /// Der Kalendermonat, in dem „heute“ liegt.
    case aktuellerMonat
    /// Ein beliebiger Kalendermonat, unabhängig von „heute“.
    case gewaehlterMonat(jahr: Int, monat: Int)
    /// Das Kalenderjahr, in dem „heute“ liegt.
    case kalenderjahr
    /// Das Kalenderjahr vor dem, in dem „heute“ liegt.
    case letztesKalenderjahr
    /// Vom 1. Januar des laufenden Jahres bis einschließlich „heute“.
    case yearToDate
    /// Die letzten 365 Tage einschließlich „heute“ (insgesamt 365 Tage).
    case letzte365Tage
    /// Ein frei gewählter Zeitraum, höchstens ein Kalenderjahr lang.
    case benutzerdefiniert(start: Kalendertag, ende: Kalendertag)
}

/// Ein aufgelöster Auswertungszeitraum: die fachliche Art (`Auswertungszeitraumart`) zusammen mit
/// dem daraus berechneten konkreten `Kalenderzeitraum` und dem nach K11 eindeutig definierten
/// Vergleichszeitraum (Vorperiode).
///
/// Die Vorperiodenregel (K11) ist der fachlich heikelste Teil dieses Bausteins: Für Kalendermonate
/// mit 28 bis 31 Tagen ist „der vorherige gleich lange Zeitraum“ aus F-17 nicht eindeutig. Die
/// Entscheidung: kalenderbasierte Zeiträume vergleichen mit dem entsprechenden vorherigen
/// Kalenderzeitraum unabhängig von der Tagesanzahl, Year-to-date mit dem gleichen Ausschnitt des
/// Vorjahres, tagesbasierte Zeiträume mit dem unmittelbar davorliegenden Fenster gleicher
/// Tagesanzahl.
public struct Auswertungszeitraum: Equatable, Hashable, Sendable {
    /// Die angeforderte Art des Zeitraums.
    public let art: Auswertungszeitraumart
    /// Der daraus berechnete konkrete Zeitraum.
    public let zeitraum: Kalenderzeitraum

    /// Löst eine `Auswertungszeitraumart` relativ zum gegebenen „heute“ in einen konkreten
    /// `Kalenderzeitraum` auf.
    ///
    /// - Parameter heute: Das aktuelle Datum, geliefert von einer injizierten `Uhr` – niemals
    ///   direkt über `Date()`/`Calendar.current` bestimmt (ADR-006, K13).
    public init(art: Auswertungszeitraumart, heute: Kalendertag) throws(AuswertungszeitraumFehler) {
        self.art = art
        switch art {
        case .aktuellerMonat:
            let start = Kalendertag(geprueft: heute.jahr, heute.monat, 1)
            self.zeitraum = Kalenderzeitraum(geprueft: start, start.letzterTagDesMonats())

        case .gewaehlterMonat(let jahr, let monat):
            let start: Kalendertag
            do {
                start = try Kalendertag(jahr: jahr, monat: monat, tag: 1)
            } catch {
                throw AuswertungszeitraumFehler.ungueltigerMonat(jahr: jahr, monat: monat)
            }
            self.zeitraum = Kalenderzeitraum(geprueft: start, start.letzterTagDesMonats())

        case .kalenderjahr:
            self.zeitraum = Kalenderzeitraum(
                geprueft: Kalendertag(geprueft: heute.jahr, 1, 1),
                Kalendertag(geprueft: heute.jahr, 12, 31)
            )

        case .letztesKalenderjahr:
            let vorjahr = heute.jahr - 1
            self.zeitraum = Kalenderzeitraum(
                geprueft: Kalendertag(geprueft: vorjahr, 1, 1),
                Kalendertag(geprueft: vorjahr, 12, 31)
            )

        case .yearToDate:
            self.zeitraum = Kalenderzeitraum(geprueft: Kalendertag(geprueft: heute.jahr, 1, 1), heute)

        case .letzte365Tage:
            self.zeitraum = Kalenderzeitraum(geprueft: heute.plus(tage: -364), heute)

        case .benutzerdefiniert(let start, let ende):
            guard start <= ende else {
                throw AuswertungszeitraumFehler.endeVorStart
            }
            // „Höchstens ein Jahr“ wird kalendarisch geprüft (nicht als feste Tageszahl 365/366),
            // damit die Regel für jeden Startzeitpunkt – auch über einen Schalttag hinweg –
            // konsistent mit der übrigen Monatsende-/Jahresanker-Arithmetik bleibt: `ende` muss vor
            // dem Jahrestag des Starts liegen.
            let jahresgrenze = start.plus(jahre: 1, anker: start.tag)
            guard ende < jahresgrenze else {
                throw AuswertungszeitraumFehler.zeitraumLaengerAlsEinJahr
            }
            self.zeitraum = Kalenderzeitraum(geprueft: start, ende)
        }
    }

    /// Der Vergleichszeitraum nach K11.
    public func vorperiode() -> Kalenderzeitraum {
        switch art {
        case .aktuellerMonat, .gewaehlterMonat:
            let vorherigerMonatsstart = zeitraum.start.plus(monate: -1, anker: 1)
            return Kalenderzeitraum(geprueft: vorherigerMonatsstart, vorherigerMonatsstart.letzterTagDesMonats())

        case .kalenderjahr, .letztesKalenderjahr:
            let vorjahr = zeitraum.start.jahr - 1
            return Kalenderzeitraum(
                geprueft: Kalendertag(geprueft: vorjahr, 1, 1),
                Kalendertag(geprueft: vorjahr, 12, 31)
            )

        case .yearToDate:
            let vorjahresStart = Kalendertag(geprueft: zeitraum.start.jahr - 1, 1, 1)
            // Der „entsprechende Tag“ des Vorjahres: gleicher Monat/Tag, ein Jahr früher. Fällt der
            // Stichtag auf einen 29. Februar eines Schaltjahres, greift dieselbe Monatsende-Regel
            // wie überall sonst und liefert den 28. Februar des (nicht-Schalt-)Vorjahres.
            let vorjahresEnde = zeitraum.ende.plus(jahre: -1, anker: zeitraum.ende.tag)
            return Kalenderzeitraum(geprueft: vorjahresStart, vorjahresEnde)

        case .letzte365Tage, .benutzerdefiniert:
            let anzahlTage = zeitraum.tageAnzahl()
            let vorherigesEnde = zeitraum.start.plus(tage: -1)
            let vorherigerStart = vorherigesEnde.plus(tage: -(anzahlTage - 1))
            return Kalenderzeitraum(geprueft: vorherigerStart, vorherigesEnde)
        }
    }
}

/// Fehler rund um die Auflösung von `Auswertungszeitraumart` in einen konkreten Zeitraum.
public enum AuswertungszeitraumFehler: Error, Equatable, Sendable {
    case ungueltigerMonat(jahr: Int, monat: Int)
    case endeVorStart
    case zeitraumLaengerAlsEinJahr
}

extension AuswertungszeitraumFehler: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .ungueltigerMonat:
            return "Der gewählte Monat ist ungültig."
        case .endeVorStart:
            return "Das Enddatum darf nicht vor dem Startdatum liegen."
        case .zeitraumLaengerAlsEinJahr:
            return "Ein benutzerdefinierter Zeitraum darf höchstens ein Jahr umfassen."
        }
    }
}
