import AusgabenDomain
import Foundation

/// Reiner Test-Doppelgänger für die P7-Vertragstests dieses Pakets – **keine Produktivimplementierung**
/// (analog `SpeicherFake` unter `Repositories/Testhilfen/`). Belegt, dass die vier neuen
/// Repository-Protokolle sowie die vier atomaren Mehr-Entitäten-Operationen aus
/// `Sources/AusgabenDomain/Wiederholung/` implementierbar sind, ohne die reale SwiftData-Umsetzung zu
/// benötigen.
///
/// Die Planungslogik (`WiederholungsRegelAnlagePlanung`/`WiederholungsRegelAenderungPlanung`) wird
/// hier – wie auch von `SwiftDataSpeicher` – aufgerufen statt dupliziert, damit beide Implementierungen
/// garantiert dasselbe Verhalten zeigen.
actor WiederholungsSpeicherFake {
    private var installationszustand: Installationszustand
    private var serien: [UUID: WiederholungsSerie] = [:]
    private var versionen: [UUID: WiederholungsRegelVersion] = [:]
    private var vorkommnisse: [UUID: WiederholungsVorkommnis] = [:]
    private var pausen: [UUID: Wiederholungspause] = [:]
    private var ausgaben: [UUID: Ausgabe] = [:]

    init(geraeteID: UUID = UUID()) {
        installationszustand = Installationszustand(geraeteID: geraeteID)
    }

    func aktuellerInstallationszustand() -> Installationszustand { installationszustand }
    func alleAusgaben() -> [Ausgabe] { Array(ausgaben.values) }
    func alleVorkommnisse() -> [WiederholungsVorkommnis] { Array(vorkommnisse.values) }

    private func vorbereitetZumSchreiben<Entitaet: EntitaetMitMetadaten>(
        _ entitaet: Entitaet,
        heute: Kalendertag,
        bestehend: Entitaet?
    ) throws -> Entitaet {
        let neueMetadaten = try Aenderungskennungsvergabe.metadatenFuerSchreiben(
            id: entitaet.metadaten.id,
            bestehend: bestehend?.metadaten,
            heute: heute,
            installationszustand: &installationszustand
        )
        return entitaet.mitMetadaten(neueMetadaten)
    }
}

// MARK: - Repository-Protokolle

extension WiederholungsSpeicherFake: WiederholungsSerieRepository {
    func finden(id: UUID) async throws -> WiederholungsSerie? { serien[id] }

    @discardableResult
    func speichern(_ serie: WiederholungsSerie, heute: Kalendertag) async throws -> WiederholungsSerie {
        let gespeichert = try vorbereitetZumSchreiben(serie, heute: heute, bestehend: serien[serie.metadaten.id])
        serien[gespeichert.metadaten.id] = gespeichert
        return gespeichert
    }

    func alle() async throws -> [WiederholungsSerie] { Array(serien.values) }
}

extension WiederholungsSpeicherFake: WiederholungsRegelVersionRepository {
    func finden(id: UUID) async throws -> WiederholungsRegelVersion? { versionen[id] }

    @discardableResult
    func speichern(
        _ version: WiederholungsRegelVersion,
        heute: Kalendertag
    ) async throws -> WiederholungsRegelVersion {
        let gespeichert = try vorbereitetZumSchreiben(version, heute: heute, bestehend: versionen[version.metadaten.id])
        versionen[gespeichert.metadaten.id] = gespeichert
        return gespeichert
    }

    func versionen(serieID: UUID) async throws -> [WiederholungsRegelVersion] {
        versionen.values.filter { $0.serieID == serieID }.sorted { $0.wirksamAb < $1.wirksamAb }
    }
}

extension WiederholungsSpeicherFake: WiederholungsVorkommnisRepository {
    func finden(id: UUID) async throws -> WiederholungsVorkommnis? { vorkommnisse[id] }

    @discardableResult
    func speichern(
        _ vorkommnis: WiederholungsVorkommnis,
        heute: Kalendertag
    ) async throws -> WiederholungsVorkommnis {
        if vorkommnisse[vorkommnis.metadaten.id] == nil {
            let konflikt = vorkommnisse.values.contains {
                $0.serieID == vorkommnis.serieID && $0.faelligkeitsdatum == vorkommnis.faelligkeitsdatum
            }
            guard !konflikt else { throw WiederholungsVorkommnisFehler.terminBereitsVorhanden }
        }
        let gespeichert = try vorbereitetZumSchreiben(
            vorkommnis,
            heute: heute,
            bestehend: vorkommnisse[vorkommnis.metadaten.id]
        )
        vorkommnisse[gespeichert.metadaten.id] = gespeichert
        return gespeichert
    }

    func vorkommnisse(serieID: UUID) async throws -> [WiederholungsVorkommnis] {
        vorkommnisse.values.filter { $0.serieID == serieID }.sorted { $0.faelligkeitsdatum < $1.faelligkeitsdatum }
    }

    func vorkommnis(ausgabeID: UUID) async throws -> WiederholungsVorkommnis? {
        vorkommnisse.values.first { $0.ausgabeID == ausgabeID }
    }
}

extension WiederholungsSpeicherFake: WiederholungspauseRepository {
    func finden(id: UUID) async throws -> Wiederholungspause? { pausen[id] }

    @discardableResult
    func speichern(_ pause: Wiederholungspause, heute: Kalendertag) async throws -> Wiederholungspause {
        let gespeichert = try vorbereitetZumSchreiben(pause, heute: heute, bestehend: pausen[pause.metadaten.id])
        pausen[gespeichert.metadaten.id] = gespeichert
        return gespeichert
    }

    func pausen(serieID: UUID) async throws -> [Wiederholungspause] {
        pausen.values.filter { $0.serieID == serieID }.sorted { $0.von < $1.von }
    }
}

// MARK: - Atomare Mehr-Entitäten-Operationen

extension WiederholungsSpeicherFake: WiederholungsRegelAnlage {
    @discardableResult
    func anlegen(
        name: String?,
        startdatum: Kalendertag,
        intervall: Wiederholungsintervall,
        anker: Terminanker?,
        vorlage: WiederholungsVorlage,
        nacherzeugungsWahl: NacherzeugungsWahl?,
        heute: Kalendertag
    ) async throws -> (serie: WiederholungsSerie, version: WiederholungsRegelVersion) {
        let geplant = try WiederholungsRegelAnlagePlanung.geplant(
            startdatum: startdatum,
            intervall: intervall,
            anker: anker,
            nacherzeugungsWahl: nacherzeugungsWahl,
            heute: heute
        )
        let neueSerie = WiederholungsSerie(
            metadaten: .neuAngelegt(heute: heute),
            name: name,
            erzeugungAb: geplant.erzeugungAb
        )
        let neueVersion = try WiederholungsRegelVersion(
            metadaten: .neuAngelegt(heute: heute),
            serieID: neueSerie.metadaten.id,
            wirksamAb: startdatum,
            wirksamBis: nil,
            intervall: intervall,
            anker: geplant.anker,
            vorlage: vorlage
        )
        let gespeicherteSerie = try await speichern(neueSerie, heute: heute)
        let gespeicherteVersion = try await speichern(neueVersion, heute: heute)
        return (gespeicherteSerie, gespeicherteVersion)
    }
}

extension WiederholungsSpeicherFake: WiederholungsRegelAenderung {
    @discardableResult
    func aendern(
        serieID: UUID,
        stichtag: Kalendertag,
        neueVorlage: WiederholungsVorlage,
        neuerZeitplan: (intervall: Wiederholungsintervall, anker: Terminanker?)?,
        heute: Kalendertag
    ) async throws -> (geschlossen: WiederholungsRegelVersion, neu: WiederholungsRegelVersion) {
        guard let offeneVersion = versionen.values.first(where: { $0.serieID == serieID && $0.wirksamBis == nil })
        else {
            throw WiederholungsRegelAenderungFehler.serieOderOffeneVersionNichtGefunden
        }
        let geplant = try WiederholungsRegelAenderungPlanung.geplant(
            offeneVersion: offeneVersion,
            stichtag: stichtag,
            neuerZeitplan: neuerZeitplan
        )
        let geschlossen = try WiederholungsRegelVersion(
            metadaten: offeneVersion.metadaten,
            serieID: offeneVersion.serieID,
            wirksamAb: offeneVersion.wirksamAb,
            wirksamBis: geplant.geschlosseneWirksamBis,
            intervall: offeneVersion.intervall,
            anker: offeneVersion.anker,
            vorlage: offeneVersion.vorlage
        )
        let neu = try WiederholungsRegelVersion(
            metadaten: .neuAngelegt(heute: heute),
            serieID: serieID,
            wirksamAb: stichtag,
            wirksamBis: nil,
            intervall: geplant.neueIntervall,
            anker: geplant.neuerAnker,
            vorlage: neueVorlage
        )
        let gespeichertGeschlossen = try await speichern(geschlossen, heute: heute)
        let gespeichertNeu = try await speichern(neu, heute: heute)
        return (gespeichertGeschlossen, gespeichertNeu)
    }
}

extension WiederholungsSpeicherFake: WiederholungsErzeugung {
    func vollstaendigenLaufDurchfuehren(heute: Kalendertag) async throws -> WiederholungsErzeugungsErgebnis {
        var ergebnis: [UUID: [Ausgabe]] = [:]
        for serie in serien.values {
            let serieID = serie.metadaten.id
            let serienVersionen = versionen.values.filter { $0.serieID == serieID }.sorted {
                $0.wirksamAb < $1.wirksamAb
            }
            guard !serienVersionen.isEmpty else { continue }
            let serienPausen = pausen.values.filter { $0.serieID == serieID }
            let bereitsVorhanden = Set(vorkommnisse.values.filter { $0.serieID == serieID }.map(\.faelligkeitsdatum))
            let faellig = WiederholungsFaelligkeitsberechnung.faelligeTermine(
                serie: serie,
                versionen: serienVersionen,
                pausen: serienPausen,
                bereitsVorhanden: bereitsVorhanden,
                bis: heute
            )
            guard !faellig.isEmpty else { continue }

            var neueAusgaben: [Ausgabe] = []
            for termin in faellig {
                let ausgabe = try Ausgabe(
                    metadaten: .neuAngelegt(heute: heute),
                    betrag: termin.inhaltsVersion.vorlage.betrag,
                    datum: termin.datum,
                    heute: heute,
                    kategorieID: termin.inhaltsVersion.vorlage.kategorieID,
                    unterkategorieID: termin.inhaltsVersion.vorlage.unterkategorieID,
                    haendlerID: termin.inhaltsVersion.vorlage.haendlerID,
                    zahlungsquelleID: termin.inhaltsVersion.vorlage.zahlungsquelleID,
                    notiz: termin.inhaltsVersion.vorlage.notiz,
                    herkunft: .wiederkehrend
                )
                let gespeicherteAusgabe = try vorbereitetZumSchreiben(ausgabe, heute: heute, bestehend: nil)
                ausgaben[gespeicherteAusgabe.metadaten.id] = gespeicherteAusgabe

                let vorkommnis = try WiederholungsVorkommnis(
                    metadaten: .neuAngelegt(heute: heute),
                    serieID: serieID,
                    faelligkeitsdatum: termin.datum,
                    status: .erzeugt,
                    erzeugendeVersionID: termin.inhaltsVersion.metadaten.id,
                    ausgabeID: gespeicherteAusgabe.metadaten.id,
                    istAusnahme: false
                )
                let gespeichertesVorkommnis = try vorbereitetZumSchreiben(vorkommnis, heute: heute, bestehend: nil)
                vorkommnisse[gespeichertesVorkommnis.metadaten.id] = gespeichertesVorkommnis

                neueAusgaben.append(gespeicherteAusgabe)
            }
            ergebnis[serieID] = neueAusgaben
        }
        return WiederholungsErzeugungsErgebnis(neueAusgabenJeSerie: ergebnis)
    }
}

extension WiederholungsSpeicherFake: WiederholungsAusnahmeBearbeitung {
    @discardableResult
    func bearbeiten(
        ausgabe: Ausgabe,
        vorkommnisID: UUID,
        heute: Kalendertag
    ) async throws -> (ausgabe: Ausgabe, vorkommnis: WiederholungsVorkommnis) {
        guard let bestehendesVorkommnis = vorkommnisse[vorkommnisID] else {
            throw WiederholungsAusnahmeBearbeitungFehler.vorkommnisNichtGefunden
        }
        guard bestehendesVorkommnis.ausgabeID == ausgabe.metadaten.id else {
            throw WiederholungsAusnahmeBearbeitungFehler.ausgabeVorkommnisInkonsistent
        }
        let gespeicherteAusgabe = try vorbereitetZumSchreiben(
            ausgabe,
            heute: heute,
            bestehend: ausgaben[ausgabe.metadaten.id]
        )
        ausgaben[gespeicherteAusgabe.metadaten.id] = gespeicherteAusgabe

        let markiert = bestehendesVorkommnis.alsAusnahmeMarkiert()
        let gespeichertesVorkommnis = try vorbereitetZumSchreiben(
            markiert, heute: heute, bestehend: bestehendesVorkommnis)
        vorkommnisse[gespeichertesVorkommnis.metadaten.id] = gespeichertesVorkommnis

        return (gespeicherteAusgabe, gespeichertesVorkommnis)
    }
}
