import AusgabenDomain
import Foundation
import SwiftData

extension SwiftDataSpeicher: ZahlungsquelleRepository {
    /// Nicht `private`: Wird auch von `ImportSchreiber+SwiftDataSpeicher.swift` wiederverwendet
    /// (find-or-create beim Zusammenführen-Import, P6).
    func zeile(zahlungsquelleID id: UUID) throws -> SDZahlungsquelle? {
        var deskriptor = FetchDescriptor<SDZahlungsquelle>(predicate: #Predicate { $0.id == id })
        deskriptor.fetchLimit = 1
        return try context.fetch(deskriptor).first
    }

    public func finden(id: UUID) async throws -> Zahlungsquelle? {
        try zeile(zahlungsquelleID: id).map(domaene)
    }

    @discardableResult
    public func speichern(_ zahlungsquelle: Zahlungsquelle, heute: Kalendertag) async throws -> Zahlungsquelle {
        let bestehendeZeile = try zeile(zahlungsquelleID: zahlungsquelle.metadaten.id)
        let bestehendeMetadaten = try bestehendeZeile.map(leseMetadaten)
        // E-10: `istStandard` gehört nicht zu den über `speichern(_:heute:)` änderbaren Feldern (siehe
        // Protokolldokumentation). Der **gespeicherte** Wert gewinnt gegenüber dem übergebenen – sonst
        // könnte das Speichern einer veralteten Fassung (etwa aus einem länger offenen Formular oder
        // der Sortierschleife der Verwaltung) eine inzwischen gesetzte Markierung still löschen oder
        // eine bereits andernorts gesetzte ein zweites Mal vergeben (I-5). Eine archivierte Fassung
        // verliert die Markierung, weil eine archivierte Standardquelle nach I-6 nicht existieren darf.
        let wirksameMarkierung = (bestehendeZeile?.istStandard ?? false) && !zahlungsquelle.archiviert
        do {
            let neueMetadaten = try metadatenFuerSchreiben(
                id: zahlungsquelle.metadaten.id,
                bestehend: bestehendeMetadaten,
                heute: heute
            )
            let zielZeile = bestehendeZeile ?? neueLeereZahlungsquelleZeile(id: zahlungsquelle.metadaten.id)
            schreibeFachfelder(zielZeile, zahlungsquelle)
            zielZeile.istStandard = wirksameMarkierung
            schreibeMetadaten(zielZeile, neueMetadaten)
            try sichernMitRollback()
            // Bewusst die geschriebene Zeile zurücklesen statt `zahlungsquelle.mitMetadaten(...)`: Nur
            // so trägt das Ergebnis die tatsächlich persistierte Markierung, nicht die übergebene.
            return try domaene(zielZeile)
        } catch {
            context.rollback()
            throw error
        }
    }

    /// Nicht `private`: Wird auch von `ErsteinrichtungAbschluss+SwiftDataSpeicher.swift`
    /// wiederverwendet, siehe Dokumentation von `neueLeereZeile(id:)` in `SwiftDataSpeicher.swift`.
    func neueLeereZahlungsquelleZeile(id: UUID) -> SDZahlungsquelle {
        let neue = SDZahlungsquelle(
            id: id,
            erstelltAm: .distantPast,
            geaendertAm: .distantPast,
            revision: 0,
            geraeteID: UUID(),
            name: "",
            symbol: nil,
            sortierung: 0,
            istStandard: false,
            archiviert: false
        )
        context.insert(neue)
        return neue
    }

    public func alle(einschliesslichArchivierter: Bool) async throws -> [Zahlungsquelle] {
        let alleZeilen = try context.fetch(FetchDescriptor<SDZahlungsquelle>())
        return
            try alleZeilen
            .filter { einschliesslichArchivierter || !$0.archiviert }
            .sorted {
                $0.sortierung != $1.sortierung ? $0.sortierung < $1.sortierung : $0.id.uuidString < $1.id.uuidString
            }
            .map(domaene)
    }

    public func loeschen(zahlungsquelleID: UUID) async throws {
        guard let zielZeile = try zeile(zahlungsquelleID: zahlungsquelleID) else { return }
        let referenziert = try zeileExistiert(
            FetchDescriptor<SDAusgabe>(predicate: #Predicate { $0.zahlungsquelleID == zahlungsquelleID })
        )
        guard !referenziert else { throw StammdatenLoeschFehler.nochReferenziert }
        context.delete(zielZeile)
        try sichernMitRollback()
    }

    public func standardZahlungsquelleSetzen(id: UUID?, heute: Kalendertag) async throws {
        let alleZeilen = try context.fetch(FetchDescriptor<SDZahlungsquelle>())
        // Beide Vorbedingungen **vor** jeder Kontextmutation, wie bei jeder anderen
        // Vorbedingungsprüfung dieser Schicht (`repository-vertraege.md`): Eine abgelehnte Ziel-ID
        // hinterlässt damit weder eine geänderte Markierung noch einen erhöhten `lokalerZaehler`.
        if let id {
            guard let zielZeile = alleZeilen.first(where: { $0.id == id }) else {
                throw ZahlungsquelleStandardFehler.zahlungsquelleUnbekannt
            }
            guard !zielZeile.archiviert else { throw ZahlungsquelleStandardFehler.zahlungsquelleArchiviert }
        }
        do {
            try markierungSchreiben(alleZeilen, ziel: id, heute: heute)
            try sichernMitRollback()
        } catch {
            context.rollback()
            throw error
        }
    }

    public func archivierenMitStandardwechsel(id: UUID, neuerStandard: UUID?, heute: Kalendertag) async throws {
        let alleZeilen = try context.fetch(FetchDescriptor<SDZahlungsquelle>())
        guard alleZeilen.contains(where: { $0.id == id }) else {
            throw ZahlungsquelleStandardFehler.zahlungsquelleUnbekannt
        }
        if let neuerStandard {
            // Die zu archivierende Quelle kann nicht ihre eigene Nachfolgerin sein – sie wäre nach
            // diesem Vorgang archiviert und damit nach I-6 als Standardquelle ausgeschlossen.
            guard neuerStandard != id else { throw ZahlungsquelleStandardFehler.zahlungsquelleArchiviert }
            guard let zielZeile = alleZeilen.first(where: { $0.id == neuerStandard }) else {
                throw ZahlungsquelleStandardFehler.zahlungsquelleUnbekannt
            }
            guard !zielZeile.archiviert else { throw ZahlungsquelleStandardFehler.zahlungsquelleArchiviert }
        }
        do {
            // Archivierung und Umsetzung der Markierung in **einer** Schleife und **einem**
            // `sichernMitRollback()`: Eine Zeile, die beides zugleich ändert (die bisherige
            // Standardquelle), erhält genau eine neue Änderungskennung, und es kann nie ein
            // Zwischenstand „archivierte Standardquelle" entstehen (I-6, T-21).
            for zeile in alleZeilen {
                let sollArchiviert = zeile.archiviert || zeile.id == id
                let sollMarkiert = zeile.id == neuerStandard
                guard zeile.archiviert != sollArchiviert || zeile.istStandard != sollMarkiert else { continue }
                let neueMetadaten = try metadatenFuerSchreiben(
                    id: zeile.id,
                    bestehend: try leseMetadaten(zeile),
                    heute: heute
                )
                zeile.archiviert = sollArchiviert
                zeile.istStandard = sollMarkiert
                schreibeMetadaten(zeile, neueMetadaten)
            }
            try sichernMitRollback()
        } catch {
            context.rollback()
            throw error
        }
    }
}

extension SwiftDataSpeicher {
    /// Setzt die Markierung auf genau `ziel` (oder auf keine Zeile bei `ziel == nil`) und vergibt für
    /// jede **tatsächlich geänderte** Zeile eine neue lokale Änderungskennung (ADR-009 §4.3).
    ///
    /// Unveränderte Zeilen bleiben bewusst unberührt: Ein erneutes Festlegen derselben Standardquelle
    /// ist damit ein echtes No-op und erzeugt keine Revisionsflut, die spätere Merges unnötig
    /// verkomplizieren würde.
    ///
    /// Ruft selbst **kein** `sichernMitRollback()` – der Aufrufer bestimmt die Transaktionsgrenze.
    private func markierungSchreiben(_ alleZeilen: [SDZahlungsquelle], ziel: UUID?, heute: Kalendertag) throws {
        for zeile in alleZeilen {
            let sollMarkiert = zeile.id == ziel
            guard zeile.istStandard != sollMarkiert else { continue }
            let neueMetadaten = try metadatenFuerSchreiben(
                id: zeile.id,
                bestehend: try leseMetadaten(zeile),
                heute: heute
            )
            zeile.istStandard = sollMarkiert
            schreibeMetadaten(zeile, neueMetadaten)
        }
    }

    /// Stellt I-5 und I-6 über **alle** Zahlungsquellen-Zeilen des Kontexts wieder her (E-10) und
    /// liefert die dabei verworfenen Markierungen.
    ///
    /// Aufgerufen am Ende jedes Schreibvorgangs, der fremde Fassungen einspielt – beide Importmodi und
    /// der Ersteinrichtungsabschluss –, jeweils **innerhalb** derselben Transaktion und **vor** deren
    /// `sichernMitRollback()`. Ein Fehlschlag rollt Import und Normalisierung gemeinsam zurück (T-20b).
    ///
    /// Wendet dieselbe Normalisierungsregel an wie die Wirkungsübersicht
    /// (`StandardZahlungsquelle.normalisieren(_:)`) – siehe `StandardquellenWirkung` in
    /// `ImportWirkungsUebersicht.swift` für die dort dokumentierte Einschränkung bei einem „beide
    /// behalten"-Duplikat (andere Identität als die später geschriebene Zeile).
    ///
    /// **Metadaten.** Eine gelöschte Markierung ist eine lokale fachliche Änderung an einer Zeile, die
    /// sonst die (fremde) Kennung ihrer Dateifassung trüge. Ohne neue Kennung hätte die Zeile hier
    /// einen anderen Inhalt als dieselbe Revision auf dem Ursprungsgerät – ein späterer Merge würde
    /// die Abweichung als „unverändert" einstufen und stillschweigend divergieren. Deshalb erhält jede
    /// geänderte Zeile nach ADR-009 §4.3 eine neu vergebene lokale Änderungskennung. Die Aufrufer
    /// heben `lokalerZaehler` deshalb **vor** dem Aufruf auf die höchste gesehene Revision an, damit
    /// die neue Kennung über allen Revisionen der Datei liegt.
    @discardableResult
    func standardMarkierungenNormalisieren(heute: Kalendertag) throws -> [UUID] {
        let alleZeilen = try context.fetch(FetchDescriptor<SDZahlungsquelle>())
        let normalisierung = try StandardZahlungsquelle.normalisieren(alleZeilen.map(domaene))
        guard !normalisierung.istUnveraendert else { return [] }
        let zuLoeschen = Set(normalisierung.markierungenLoeschen.map(\.metadaten.id))
        for zeile in alleZeilen where zuLoeschen.contains(zeile.id) {
            let neueMetadaten = try metadatenFuerSchreiben(
                id: zeile.id,
                bestehend: try leseMetadaten(zeile),
                heute: heute
            )
            zeile.istStandard = false
            schreibeMetadaten(zeile, neueMetadaten)
        }
        return normalisierung.markierungenLoeschen.map(\.metadaten.id)
    }
}
