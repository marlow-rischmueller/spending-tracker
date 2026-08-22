import AusgabenDomain
import SwiftUI

/// Regel ab Stichtag im Rhythmus ändern (F-14, UC-05, ADR-005 §4.3.1). Der neue Anker wird
/// standardmäßig aus dem Stichtag abgeleitet – die Person kann ihn abweichend setzen. Pflichtvorschau
/// der resultierenden ersten neuen Fälligkeit vor dem Bestätigen-Button (P8-Akzeptanzmatrix
/// Invariante 3).
struct RegelRhythmusAendernAnsicht: View {
    let repositories: AppRepositories
    let serieID: UUID
    let offeneVersion: WiederholungsRegelVersion
    let onGespeichert: () async -> Void

    @Environment(\.dismiss) private var dismiss
    private let uhr: any Uhr = SystemUhr()

    @State private var stichtag: Date
    @State private var anzeigeEinheit: IntervallAnzeigeEinheit
    @State private var vielfaches: Int
    @State private var ankerManuell = false
    @State private var ankerWochentag = 1
    @State private var ankerTagImMonat = 1
    @State private var ankerMonat = 1
    @State private var ankerTag = 1
    @State private var wirdGespeichert = false
    @State private var fehlermeldung: String?

    init(
        repositories: AppRepositories, serieID: UUID, offeneVersion: WiederholungsRegelVersion,
        onGespeichert: @escaping () async -> Void
    ) {
        self.repositories = repositories
        self.serieID = serieID
        self.offeneVersion = offeneVersion
        self.onGespeichert = onGespeichert
        // Opus-Review-Befund N-2: `heute` allein kann unterhalb der Picker-Untergrenze `wirksamAb + 1`
        // liegen (Normalfall direkt nach dem Anlegen einer Regel) – der Picker zeigt dann einen
        // irreführenden Wert, während „Speichern" ohne erkennbaren Grund deaktiviert bleibt.
        let heute = SystemUhr().heute()
        let fruehesterStichtag = max(heute, offeneVersion.wirksamAb.plus(tage: 1))
        _stichtag = State(initialValue: fruehesterStichtag.alsUTCDatum())
        _anzeigeEinheit = State(
            initialValue: IntervallAnzeigeEinheit.anzeige(
                fuer: offeneVersion.intervall.einheit, vielfaches: offeneVersion.intervall.vielfaches))
        _vielfaches = State(initialValue: offeneVersion.intervall.vielfaches)
    }

    private var stichtagKalendertag: Kalendertag? { try? Kalendertag(ausUTCDatum: stichtag) }

    private var abgeleiteterAnker: Terminanker? {
        guard let stichtagKalendertag else { return nil }
        return Terminanker.abgeleitet(aus: stichtagKalendertag, einheit: anzeigeEinheit.einheit)
    }

    private var manuellerAnker: Terminanker? {
        switch anzeigeEinheit.einheit {
        case .tage: return nil
        case .wochen: return try? Terminanker(wochentag: ankerWochentag)
        case .monate: return try? Terminanker(tagImMonat: ankerTagImMonat)
        case .jahre: return try? Terminanker(monat: ankerMonat, tag: ankerTag)
        }
    }

    private var effektiverAnker: Terminanker? {
        ankerManuell ? manuellerAnker : abgeleiteterAnker
    }

    private var intervall: Wiederholungsintervall? {
        try? Wiederholungsintervall(einheit: anzeigeEinheit.einheit, vielfaches: vielfaches)
    }

    private var ersteNeueFaelligkeit: Kalendertag? {
        guard let stichtagKalendertag, let intervall else { return nil }
        return intervall.ersterTermin(aufOderNach: stichtagKalendertag, anker: effektiverAnker)
    }

    private var kannSpeichern: Bool {
        guard !wirdGespeichert, let stichtagKalendertag, ersteNeueFaelligkeit != nil else { return false }
        return stichtagKalendertag > offeneVersion.wirksamAb
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("regeln.aendern.stichtag.titel") {
                    DatePicker(
                        "regeln.aendern.stichtag.titel", selection: $stichtag,
                        in: offeneVersion.wirksamAb.plus(tage: 1).alsUTCDatum()...,
                        displayedComponents: .date
                    )
                    .labelsHidden()
                    .environment(\.timeZone, TimeZone(identifier: "UTC") ?? .gmt)
                    .accessibilityIdentifier("regeln.aendern.stichtag")
                }

                Section("regeln.intervall.titel") {
                    IntervallAuswahl(anzeigeEinheit: $anzeigeEinheit, vielfaches: $vielfaches)
                }

                if anzeigeEinheit.einheit != .tage {
                    Section("regeln.aendern.anker.titel") {
                        Toggle("regeln.aendern.anker.manuell", isOn: $ankerManuell)
                            .accessibilityIdentifier("regeln.aendern.anker.manuell")
                        if ankerManuell {
                            ankerEingabe
                        }
                    }
                }

                Section("regeln.aendern.vorschau.titel") {
                    if let ersteNeueFaelligkeit {
                        LabeledContent(
                            "regeln.aendern.vorschau.erste_faelligkeit",
                            value: ersteNeueFaelligkeit.formatiertFuerAnzeige()
                        )
                        .accessibilityIdentifier("regeln.aendern.vorschau.erste_faelligkeit")
                    }
                }
            }
            .navigationTitle("regeln.aendern.rhythmus.titel")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("allgemein.abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("allgemein.speichern") { speichern() }
                        .accessibilityIdentifier("regeln.aendern.rhythmus.speichern")
                        .disabled(!kannSpeichern)
                }
            }
            .disabled(wirdGespeichert)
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
    }

    @ViewBuilder
    private var ankerEingabe: some View {
        switch anzeigeEinheit.einheit {
        case .tage:
            EmptyView()
        case .wochen:
            Picker("regeln.aendern.anker.wochentag", selection: $ankerWochentag) {
                ForEach(1...7, id: \.self) { tag in
                    Text(wochentagName(tag)).tag(tag)
                }
            }
            .accessibilityIdentifier("regeln.aendern.anker.wochentag")
        case .monate:
            Stepper(value: $ankerTagImMonat, in: 1...31) {
                Text(String(format: String(localized: "regeln.aendern.anker.tag_im_monat"), ankerTagImMonat))
            }
            .accessibilityIdentifier("regeln.aendern.anker.tag_im_monat")
        case .jahre:
            Stepper(value: $ankerMonat, in: 1...12) {
                Text(String(format: String(localized: "regeln.aendern.anker.monat"), ankerMonat))
            }
            .accessibilityIdentifier("regeln.aendern.anker.monat")
            Stepper(value: $ankerTag, in: 1...31) {
                Text(String(format: String(localized: "regeln.aendern.anker.tag"), ankerTag))
            }
            .accessibilityIdentifier("regeln.aendern.anker.tag")
        }
    }

    private func wochentagName(_ tag: Int) -> String {
        let namen = [
            1: "regeln.wochentag.montag", 2: "regeln.wochentag.dienstag", 3: "regeln.wochentag.mittwoch",
            4: "regeln.wochentag.donnerstag", 5: "regeln.wochentag.freitag", 6: "regeln.wochentag.samstag",
            7: "regeln.wochentag.sonntag",
        ]
        guard let schluessel = namen[tag] else { return "" }
        return String(localized: String.LocalizationValue(schluessel))
    }

    private func speichern() {
        guard let stichtagKalendertag, let intervall else { return }
        wirdGespeichert = true
        Task {
            do {
                let heute = uhr.heute()
                _ = try await repositories.wiederholungsRegelverwaltung.regelAendern(
                    serieID: serieID,
                    stichtag: stichtagKalendertag,
                    neueVorlage: offeneVersion.vorlage,
                    neuerZeitplan: (intervall: intervall, anker: effektiverAnker),
                    heute: heute
                )
                wirdGespeichert = false
                await onGespeichert()
                dismiss()
            } catch {
                wirdGespeichert = false
                fehlermeldung = error.localizedDescription
            }
        }
    }
}
