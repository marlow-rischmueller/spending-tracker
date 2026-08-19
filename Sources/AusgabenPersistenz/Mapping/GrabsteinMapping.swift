import AusgabenDomain
import Foundation

/// Fehler bei der Abbildung einer `SDGrabstein`-Zeile auf `Grabstein`. Analog `AusgabeMappingFehler`
/// – deutet auf eine beschädigte Datenbank oder eine fehlerhafte künftige Migration hin, da die
/// Repository-Schicht über die bekannten Schreibpfade nie einen unbekannten Rohwert erzeugen kann.
enum GrabsteinMappingFehler: Error, Equatable, Sendable {
    case unbekannterEntitaetsTyp(String)
}

/// Liest einen `Grabstein` aus seiner SwiftData-Abbildung.
func domaene(_ sd: SDGrabstein) throws -> Grabstein {
    guard let entitaetsTyp = EntitaetsTyp(rawValue: sd.entitaetsTyp) else {
        throw GrabsteinMappingFehler.unbekannterEntitaetsTyp(sd.entitaetsTyp)
    }
    return Grabstein(
        id: sd.id,
        entitaetsTyp: entitaetsTyp,
        aenderungskennung: Aenderungskennung(revision: sd.revision, geraeteID: sd.geraeteID)
    )
}

/// Schreibt die Fachfelder von `grabstein` in `sd`. `Grabstein` trägt keine eigenen
/// `EntitaetsMetadaten` (nur `id` + `aenderungskennung`, kein `erstelltAm`/`geaendertAm`) – anders als
/// die übrigen fünf Mapping-Dateien gibt es deshalb keine getrennte `schreibeMetadaten(_:_:)`-Stelle;
/// `id` und `aenderungskennung` werden hier gemeinsam mit den übrigen Feldern geschrieben.
func schreibeFachfelder(_ sd: SDGrabstein, _ grabstein: Grabstein) {
    sd.id = grabstein.id
    sd.entitaetsTyp = grabstein.entitaetsTyp.rawValue
    sd.revision = grabstein.aenderungskennung.revision
    sd.geraeteID = grabstein.aenderungskennung.geraeteID
}
