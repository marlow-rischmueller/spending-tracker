import AusgabenDomain
import SwiftUI

/// Detailansicht einer wiederkehrenden Regel: aktuelle Vorlage/Zeitplan, Vorschau kommender Termine
/// (90 Tage, P8-Akzeptanzmatrix Entscheidung 6), dauerhaft sichtbare übersprungene Termine
/// (Entscheidung 13) und nicht nacherzeugte Termine (Entscheidung 14), sowie Einstieg in
/// Inhalts-/Rhythmusänderung, Pause/Fortsetzen und Kündigen.
struct RegelDetailAnsicht: View {
    let repositories: AppRepositories
    let serieID: UUID
    let onAenderung: () async -> Void

    private let uhr: any Uhr = SystemUhr()
    private static let vorschauHorizontTage = 90

    @State private var serie: WiederholungsSerie?
    @State private var versionen: [WiederholungsRegelVersion] = []
    @State private var pausen: [Wiederholungspause] = []
    @State private var vorkommnisse: [WiederholungsVorkommnis] = []
    @State private var kategorienNachID: [UUID: Kategorie] = [:]

    @State private var zeigtInhaltAendern = false
    @State private var zeigtRhythmusAendern = false
    @State private var zeigtPauseFormular = false
    // Opus-Review-Befund B-3: `Date()` statt eines UTC-Kalendertags führte je nach Zeitzone zu einem
    // stillen Tagesversatz gegenüber den UTC-Zeitzonenumgebungen der DatePicker unten. Alle fünf
    // Datumsfelder dieser Ansicht sind deshalb mit `SystemUhr().heute().alsUTCDatum()` vorbelegt.
    @State private var pauseVon = SystemUhr().heute().alsUTCDatum()
    @State private var pauseHatEnde = false
    @State private var pauseBis = SystemUhr().heute().alsUTCDatum()
    @State private var zeigtFortsetzenFormular = false
    @State private var fortsetzenAb = SystemUhr().heute().alsUTCDatum()
    @State private var zeigtKuendigenFormular = false
    @State private var kuendigungsDatum = SystemUhr().heute().alsUTCDatum()
    @State private var zuUeberspringenderTermin: Kalendertag?

    @State private var wirdBearbeitet = false
    @State private var fehlermeldung: String?
    /// Serialisiert die mehreren Auslöser von `laden()` (`.task` plus vier Sheets/Aktionen über
    /// `ladenUndMelden()`) – dieselbe Fehlerklasse, die für `AusgabenListeAnsicht` als vormaliger
    /// Opus-Review-Befund R-2 geschlossen wurde, hier aber mit mehr Auslösern sogar wahrscheinlicher.
    @State private var ladekoordinator = Ladekoordinator()

    private var heute: Kalendertag { uhr.heute() }

    /// Die aktuell offene (noch nicht beendete) Pause, sofern vorhanden – gemeinsam für die
    /// DatePicker-Untergrenze und die Validierung in `fortsetzen()` verwendet (Opus-Review-Befund B-1).
    private var offenePause: Wiederholungspause? {
        pausen.first { $0.bis == nil }
    }

    private var status: WiederholungsSerieStatus? {
        guard let serie else { return nil }
        return WiederholungsSerieStatus.ermitteln(serie: serie, pausen: pausen, heute: heute)
    }

    private var offeneVersion: WiederholungsRegelVersion? {
        versionen.first { $0.wirksamBis == nil }
    }

    private var vorschauTermine: [WiederholungsFaelligkeitsberechnung.FaelligerTermin] {
        guard let serie else { return [] }
        let horizont = heute.plus(tage: Self.vorschauHorizontTage)
        let bereitsVorhanden = Set(vorkommnisse.map(\.faelligkeitsdatum))
        return WiederholungsVorschau.kommendeTermine(
            serie: serie, versionen: versionen, pausen: pausen, bereitsVorhanden: bereitsVorhanden,
            heute: heute, horizont: horizont
        )
    }

    private var uebersprungeneTermine: [WiederholungsVorkommnis] {
        vorkommnisse.filter { $0.status == .uebersprungen }.sorted { $0.faelligkeitsdatum < $1.faelligkeitsdatum }
    }

    private var nichtNacherzeugteTermine: [Kalendertag] {
        guard let serie else { return [] }
        return WiederholungsNichtNacherzeugt.ermitteln(serie: serie, versionen: versionen, pausen: pausen)
    }

    var body: some View {
        Form {
            if let serie, let offeneVersion {
                Section("regeln.detail.status.titel") {
                    LabeledContent("regeln.detail.status.titel") {
                        Text(statusText)
                    }
                    .accessibilityIdentifier("regeln.detail.status")
                    LabeledContent("regeln.detail.betrag.titel", value: offeneVersion.vorlage.betrag.formatiert())
                    if let kategorie = kategorienNachID[offeneVersion.vorlage.kategorieID] {
                        LabeledContent("regeln.detail.kategorie.titel", value: kategorie.name)
                    }
                    LabeledContent("regeln.detail.zeitplan.titel", value: zeitplanText(offeneVersion))
                    LabeledContent(
                        "regeln.detail.startdatum.titel", value: offeneVersion.wirksamAb.formatiertFuerAnzeige())
                }

                Section {
                    Button("regeln.detail.inhalt_aendern") { zeigtInhaltAendern = true }
                        .accessibilityIdentifier("regeln.detail.inhalt_aendern.schaltflaeche")
                    Button("regeln.detail.rhythmus_aendern") { zeigtRhythmusAendern = true }
                        .accessibilityIdentifier("regeln.detail.rhythmus_aendern.schaltflaeche")
                }

                // Bewusst keine `.accessibilityIdentifier(...)` auf den `Section`-Containern selbst:
                // Innerhalb eines `Form`/`List` überschreibt/verdrängt ein auf `Section` gesetzter
                // Identifier die eigenen Identifier der enthaltenen interaktiven Kindelemente (hier
                // empirisch gefunden – beide Überspringen-Buttons trugen danach denselben Section-
                // Identifier statt ihres eigenen). Sichtbarkeit eines Abschnitts wird stattdessen über
                // den (lokalisierten) Section-Titeltext oder ein enthaltenes Kindelement geprüft.
                if !vorschauTermine.isEmpty {
                    Section("regeln.detail.vorschau.titel") {
                        ForEach(vorschauTermine, id: \.datum) { termin in
                            HStack {
                                Text(termin.datum.formatiertFuerAnzeige())
                                    .accessibilityIdentifier("regeln.detail.vorschau.zeile")
                                Spacer()
                                Button("regeln.detail.ueberspringen") {
                                    zuUeberspringenderTermin = termin.datum
                                }
                                .font(.caption)
                                .accessibilityIdentifier("regeln.detail.vorschau.ueberspringen")
                            }
                        }
                    }
                }

                if !uebersprungeneTermine.isEmpty {
                    Section("regeln.detail.uebersprungen.titel") {
                        ForEach(uebersprungeneTermine, id: \.metadaten.id) { vorkommnis in
                            Text(vorkommnis.faelligkeitsdatum.formatiertFuerAnzeige())
                                .accessibilityIdentifier("regeln.detail.uebersprungen.zeile")
                        }
                    }
                }

                if !nichtNacherzeugteTermine.isEmpty {
                    Section("regeln.detail.nicht_nacherzeugt.titel") {
                        ForEach(nichtNacherzeugteTermine, id: \.self) { datum in
                            Text(datum.formatiertFuerAnzeige())
                                .accessibilityIdentifier("regeln.detail.nicht_nacherzeugt.zeile")
                        }
                        Text("regeln.detail.nicht_nacherzeugt.hinweis")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                if status != .gekuendigt {
                    pauseAbschnitt
                    kuendigenAbschnitt
                }

                if !pausen.isEmpty {
                    Section("regeln.detail.pausenhistorie.titel") {
                        ForEach(pausen.sorted { $0.von < $1.von }, id: \.metadaten.id) { pause in
                            Text(pausenzeile(pause))
                        }
                    }
                }
            }
        }
        .navigationTitle(
            serie.flatMap { $0.name?.isEmpty == false ? $0.name : nil } ?? String(localized: "regeln.titel")
        )
        .navigationBarTitleDisplayMode(.inline)
        .disabled(wirdBearbeitet)
        .task { await laden() }
        .sheet(isPresented: $zeigtInhaltAendern) {
            if let offeneVersion {
                RegelInhaltAendernAnsicht(repositories: repositories, serieID: serieID, offeneVersion: offeneVersion) {
                    await ladenUndMelden()
                }
            }
        }
        .sheet(isPresented: $zeigtRhythmusAendern) {
            if let offeneVersion {
                RegelRhythmusAendernAnsicht(
                    repositories: repositories, serieID: serieID, offeneVersion: offeneVersion
                ) {
                    await ladenUndMelden()
                }
            }
        }
        .sheet(
            item: Binding(
                get: { zuUeberspringenderTermin.map { UeberspringenAuswahl(datum: $0) } },
                set: { neu in zuUeberspringenderTermin = neu?.datum }
            )
        ) { auswahl in
            RegelTerminUeberspringenAnsicht(repositories: repositories, serieID: serieID, datum: auswahl.datum) {
                await ladenUndMelden()
            }
        }
        .alert(
            "fehler.stammdaten.titel",
            isPresented: Binding(
                get: { fehlermeldung != nil },
                set: { istPraesentiert in
                    if !istPraesentiert { fehlermeldung = nil }
                }
            )
        ) {
            Button("allgemein.ok", role: .cancel) {}
        } message: {
            Text(fehlermeldung ?? "")
        }
    }

    private struct UeberspringenAuswahl: Identifiable {
        let datum: Kalendertag
        var id: Kalendertag { datum }
    }

    // MARK: - Pause

    @ViewBuilder
    private var pauseAbschnitt: some View {
        if status == .pausiert {
            Section("regeln.detail.pause.titel") {
                if !zeigtFortsetzenFormular {
                    Button("regeln.detail.fortsetzen") { zeigtFortsetzenFormular = true }
                        .accessibilityIdentifier("regeln.detail.fortsetzen.schaltflaeche")
                } else {
                    // Opus-Review-Befund B-1: `Wiederholungspause.fortgesetzt(ab:)` validiert die
                    // Vorbedingung `ab > von` bewusst NICHT (Wither-Methode, siehe dortige
                    // Dokumentation) – ohne diese Untergrenze und den Guard in `fortsetzen()` unten
                    // ließe sich eine ungültige Pause persistieren, die anschließend jeden Ladevorgang
                    // dieser Ansicht, der Übersicht und jeden Erzeugungslauf mit einem Fehler abbrechen
                    // ließe (`WiederholungspauseMapping.domaene(_:)` verwendet den validierenden Init).
                    DatePicker(
                        "regeln.detail.fortsetzen.ab", selection: $fortsetzenAb,
                        in: (offenePause?.von.plus(tage: 1) ?? heute).alsUTCDatum()...,
                        displayedComponents: .date
                    )
                    .environment(\.timeZone, TimeZone(identifier: "UTC") ?? .gmt)
                    .accessibilityIdentifier("regeln.detail.fortsetzen.datum")
                    Text("regeln.detail.fortsetzen.hinweis")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Button("regeln.detail.fortsetzen.bestaetigen") { fortsetzen() }
                        .accessibilityIdentifier("regeln.detail.fortsetzen.bestaetigen")
                }
            }
        } else {
            Section("regeln.detail.pause.titel") {
                if !zeigtPauseFormular {
                    Button("regeln.detail.pausieren") { zeigtPauseFormular = true }
                        .accessibilityIdentifier("regeln.detail.pausieren.schaltflaeche")
                } else {
                    DatePicker("regeln.detail.pause.von", selection: $pauseVon, displayedComponents: .date)
                        .environment(\.timeZone, TimeZone(identifier: "UTC") ?? .gmt)
                        .accessibilityIdentifier("regeln.detail.pause.von")
                    Toggle("regeln.detail.pause.hat_ende", isOn: $pauseHatEnde)
                        .accessibilityIdentifier("regeln.detail.pause.hat_ende")
                    if pauseHatEnde {
                        DatePicker("regeln.detail.pause.bis", selection: $pauseBis, displayedComponents: .date)
                            .environment(\.timeZone, TimeZone(identifier: "UTC") ?? .gmt)
                            .accessibilityIdentifier("regeln.detail.pause.bis")
                    }
                    Text("regeln.detail.pause.hinweis")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Button("regeln.detail.pause.bestaetigen") { pausieren() }
                        .accessibilityIdentifier("regeln.detail.pause.bestaetigen")
                }
            }
        }
    }

    // MARK: - Kündigen

    @ViewBuilder
    private var kuendigenAbschnitt: some View {
        Section("regeln.detail.kuendigen.titel") {
            if !zeigtKuendigenFormular {
                Button("regeln.detail.kuendigen.schaltflaeche") { zeigtKuendigenFormular = true }
                    .foregroundStyle(.red)
                    .accessibilityIdentifier("regeln.detail.kuendigen.schaltflaeche")
            } else {
                DatePicker(
                    "regeln.detail.kuendigen.datum", selection: $kuendigungsDatum, in: heute.alsUTCDatum()...,
                    displayedComponents: .date
                )
                .environment(\.timeZone, TimeZone(identifier: "UTC") ?? .gmt)
                .accessibilityIdentifier("regeln.detail.kuendigen.datum")
                Text("regeln.detail.kuendigen.hinweis")
                    .font(.caption)
                    .foregroundStyle(.red)
                    .accessibilityIdentifier("regeln.detail.kuendigen.hinweis")
                Button("regeln.detail.kuendigen.bestaetigen") { kuendigen() }
                    .foregroundStyle(.red)
                    .accessibilityIdentifier("regeln.detail.kuendigen.bestaetigen")
            }
        }
    }

    private var statusText: String {
        switch status {
        case .aktiv: return String(localized: "regeln.status.aktiv")
        case .pausiert: return String(localized: "regeln.status.pausiert")
        case .gekuendigt: return String(localized: "regeln.status.gekuendigt")
        case nil: return ""
        }
    }

    private func zeitplanText(_ version: WiederholungsRegelVersion) -> String {
        let anzeigeEinheit = IntervallAnzeigeEinheit.anzeige(
            fuer: version.intervall.einheit, vielfaches: version.intervall.vielfaches)
        let einheitText = String(localized: String.LocalizationValue(anzeigeEinheit.schluessel))
        if anzeigeEinheit == .vierteljaehrlich {
            return einheitText
        }
        return "\(String(localized: "regeln.zeitplan.alle")) \(version.intervall.vielfaches) \(einheitText)"
    }

    private func pausenzeile(_ pause: Wiederholungspause) -> String {
        let von = pause.von.formatiertFuerAnzeige()
        guard let bis = pause.bis else {
            return "\(von) – \(String(localized: "regeln.detail.pause.offen"))"
        }
        return "\(von) – \(bis.formatiertFuerAnzeige())"
    }

    private func laden() async {
        let (_, istAktuell) = ladekoordinator.neuerDurchlauf()
        do {
            async let geladeneSerie = repositories.wiederholungsSerien.finden(id: serieID)
            async let geladeneVersionen = repositories.wiederholungsRegelVersionen.versionen(serieID: serieID)
            async let geladenePausen = repositories.wiederholungspausen.pausen(serieID: serieID)
            async let geladeneVorkommnisse = repositories.wiederholungsVorkommnisse.vorkommnisse(serieID: serieID)
            async let kategorien = repositories.kategorien.alle(einschliesslichArchivierter: true)

            let geladeneSerieErgebnis = try await geladeneSerie
            let geladeneVersionenErgebnis = try await geladeneVersionen
            let geladenePausenErgebnis = try await geladenePausen
            let geladeneVorkommnisseErgebnis = try await geladeneVorkommnisse
            let kategorienErgebnis = try await kategorien

            guard istAktuell() else { return }
            serie = geladeneSerieErgebnis
            versionen = geladeneVersionenErgebnis
            pausen = geladenePausenErgebnis
            vorkommnisse = geladeneVorkommnisseErgebnis
            kategorienNachID = Dictionary(
                kategorienErgebnis.map { ($0.metadaten.id, $0) },
                uniquingKeysWith: { erste, _ in erste }
            )
        } catch {
            guard istAktuell() else { return }
            fehlermeldung = error.localizedDescription
        }
    }

    private func ladenUndMelden() async {
        await laden()
        await onAenderung()
    }

    private func pausieren() {
        guard let von = try? Kalendertag(ausUTCDatum: pauseVon) else { return }
        let bis: Kalendertag?
        if pauseHatEnde {
            guard let bisWert = try? Kalendertag(ausUTCDatum: pauseBis) else { return }
            bis = bisWert
        } else {
            bis = nil
        }
        // Opus-Review-Befund N-5: Eine bereits bestehende offene (nicht endende) Pause – auch eine,
        // die erst in der Zukunft beginnt und den Status deshalb noch nicht auf „pausiert" setzt –
        // würde sonst durch eine zweite offene Pause verdeckt; `fortsetzen()` griffe danach über
        // `pausen.first(where:)` mehrdeutig auf eine der beiden zu.
        guard offenePause == nil else {
            fehlermeldung = "Es besteht bereits eine offene Pause ohne Enddatum. Bitte diese zuerst fortsetzen."
            return
        }
        wirdBearbeitet = true
        Task {
            defer { wirdBearbeitet = false }
            do {
                let pause = try Wiederholungspause(
                    metadaten: .neuAngelegt(heute: heute), serieID: serieID, von: von, bis: bis)
                _ = try await repositories.wiederholungspausen.speichern(pause, heute: heute)
                zeigtPauseFormular = false
                await ladenUndMelden()
            } catch {
                fehlermeldung = error.localizedDescription
            }
        }
    }

    private func fortsetzen() {
        guard let ab = try? Kalendertag(ausUTCDatum: fortsetzenAb) else { return }
        guard let offenePause else { return }
        // Opus-Review-Befund B-1: `fortgesetzt(ab:)` validiert `ab > von` nicht selbst (siehe
        // Wiederholungspause-Dokumentation) – diese Vorbedingung muss hier technisch erzwungen werden,
        // sonst entsteht eine ungültige, aber unvalidiert persistierte Pause, die jeden künftigen
        // Ladevorgang und jeden Erzeugungslauf mit einem Fehler abbricht.
        guard ab > offenePause.von else {
            fehlermeldung = "Das Fortsetzungsdatum muss nach dem Beginn der Pause liegen."
            return
        }
        wirdBearbeitet = true
        Task {
            defer { wirdBearbeitet = false }
            do {
                _ = try await repositories.wiederholungspausen.speichern(offenePause.fortgesetzt(ab: ab), heute: heute)
                zeigtFortsetzenFormular = false
                await ladenUndMelden()
            } catch {
                fehlermeldung = error.localizedDescription
            }
        }
    }

    private func kuendigen() {
        guard let serie, let datum = try? Kalendertag(ausUTCDatum: kuendigungsDatum) else { return }
        // Opus-Review-Befund B-3: Der DatePicker-Wertebereich `in:` begrenzt nur die Darstellung, nicht
        // den bereits gesetzten Bindungswert – diese zweite Verteidigungslinie erzwingt Invariante 7
        // (Kündigungsdatum >= heute) technisch, nicht nur durch die Konvention eines vorbelegten Werts.
        guard datum >= heute else {
            fehlermeldung = "Das Kündigungsdatum darf nicht in der Vergangenheit liegen."
            return
        }
        wirdBearbeitet = true
        Task {
            defer { wirdBearbeitet = false }
            do {
                let gekuendigt = WiederholungsSerie(
                    metadaten: serie.metadaten, name: serie.name, erzeugungAb: serie.erzeugungAb, beendetAm: datum)
                _ = try await repositories.wiederholungsSerien.speichern(gekuendigt, heute: heute)
                zeigtKuendigenFormular = false
                await ladenUndMelden()
            } catch {
                fehlermeldung = error.localizedDescription
            }
        }
    }
}
