import AusgabenDomain
import SwiftUI

/// Detailformular für eine einmalige Ausgabe (F-02) – sowohl für „Weitere Details“ während der
/// Schnellerfassung als auch für das Bearbeiten einer bestehenden Ausgabe (F-09). Datum, Kategorie
/// (Pflicht), Unterkategorie, Händler (mit Vorschlägen, K12) und Zahlungsquelle sind erreichbar; nur
/// Kategorie und ein gültiger Betrag sind zum Speichern erforderlich.
struct ErfassungDetailAnsicht: View {
    enum Modus {
        /// Neuanlage. `betragVorbelegt` ist der bereits in der Schnellerfassung eingegebene Betrag
        /// (hier weiterhin änderbar); die Kategorie ist zu Beginn unausgewählt – für seltene
        /// Kategorien läuft der Ablauf laut UX-Vorgabe „Betrag -> Kategorie -> Speichern“.
        case neu(betragVorbelegt: String)
        /// Bearbeiten einer bestehenden Ausgabe (F-09) – alle Felder sind vorbelegt. `herkunft` und
        /// eine bestehende Papierkorb-Markierung bleiben beim Speichern unverändert erhalten.
        case bearbeiten(Ausgabe)
    }

    let modus: Modus
    let repositories: AppRepositories
    /// Aktive Kategorien für die Auswahl, bereits vom Aufrufer geladen (vermeidet einen erneuten
    /// Ladevorgang bei jedem Formularaufruf).
    let kategorien: [Kategorie]
    /// Ersetzt bei Bedarf den Standard-Schreibpfad (`AusgabeErfassung.speichern(...)`) – z. B. für
    /// eine wiederkehrend erzeugte Ausgabe (F-14): `AusgabenListeAnsicht` übergibt dafür einen
    /// Aufruf von `WiederholungsAusnahmeBearbeitung.bearbeiten(...)`, der zugleich das zugehörige
    /// Vorkommnis als Ausnahme markiert. `ErfassungDetailAnsicht` selbst bleibt dadurch ohne
    /// ADR-005-Bezug (P8-Akzeptanzmatrix Entscheidung 5) – sie kennt nur die Signatur, nicht die
    /// dahinterliegende Fachlogik. `nil` (Vorgabewert) belässt das bisherige Verhalten unverändert.
    var speicherUeberschreibung: ((Ausgabe, Haendler?, Kalendertag) async throws -> Ausgabe)?
    /// Wird nach erfolgreichem Speichern mit der gespeicherten Ausgabe aufgerufen, bevor sich das
    /// Formular schließt.
    let onGespeichert: (Ausgabe) async -> Void

    private let uhr: any Uhr = SystemUhr()

    @Environment(\.dismiss) private var dismiss

    @State private var betragEingabe: String
    @State private var datum: Date
    @State private var kategorieID: UUID?
    @State private var unterkategorieID: UUID?
    @State private var haendlerText = ""
    @State private var ausgewaehlteHaendlerID: UUID?
    /// Name des zuletzt bewusst zugeordneten Händlers (per Vorschlag ausgewählt oder beim Bearbeiten
    /// vorbelegt) – wertbasiert statt über ein Flag: Ein Flag, das nur „die nächste Textänderung
    /// ignorieren" markiert, wird nie zurückgesetzt, wenn ein Vorschlag exakt dem bereits getippten
    /// Text entspricht (`haendlerText` ändert sich dann nicht, `onChange` feuert nicht). Der Flag
    /// blieb in diesem Fall bis zur nächsten echten Eingabe „scharf" und unterdrückte dort
    /// fälschlich das Zurücksetzen von `ausgewaehlteHaendlerID` – eine Ausgabe konnte so einem
    /// falschen, zufällig namensgleichen Händler zugeordnet werden (K12-Verletzung, Opus-Review-Befund
    /// B-2). Der Wertvergleich `neuerText == ausgewaehlterHaendlerName` ist dagegen unabhängig davon,
    /// ob sich der Text tatsächlich geändert hat.
    @State private var ausgewaehlterHaendlerName: String?
    @State private var haendlerVorschlaege: [Haendler] = []
    @State private var zahlungsquelleID: UUID?
    /// `true`, sobald `zahlungsquelleID` einen feststehenden Wert hat – entweder durch die einmalige
    /// Vorbelegung mit der wirksamen Standardquelle (E-10) oder durch eine ausdrückliche Wahl bzw.
    /// Leerung im Picker. Verhindert, dass ein späteres Nachladen eine getroffene Entscheidung
    /// überschreibt; insbesondere darf eine bewusste Leerung („keine Zahlungsquelle") nicht
    /// stillschweigend wieder auf den Standard zurückspringen. Beim Bearbeiten (`.bearbeiten`) steht
    /// der Wert von Beginn an fest, dort findet nie eine Vorbelegung statt.
    @State private var zahlungsquelleSteht = false
    @State private var notiz: String

    @State private var unterkategorien: [Unterkategorie] = []
    @State private var zahlungsquellen: [Zahlungsquelle] = []
    /// Die aktuell zugeordnete Kategorie einer bearbeiteten Ausgabe, falls sie inzwischen archiviert
    /// wurde und deshalb nicht in `kategorien` (nur aktive) enthalten ist – ohne diese Ergänzung würde
    /// die Auswahl beim Öffnen des Formulars stillschweigend auf „keine“ zurückfallen.
    @State private var zusaetzlicheKategorie: Kategorie?

    @State private var wirdGespeichert = false
    /// Eigenes Flag statt Wiederverwendung von `wirdGespeichert` (D-6): „In den Papierkorb“ ist kein
    /// Speichervorgang, soll das Formular während des Schreibens aber ebenso sperren.
    @State private var wirdInDenPapierkorbVerschoben = false
    @State private var fehlermeldung: String?

    /// Verzögert angezeigter Betragsfehler (F-03), siehe `betragFehlerVerzoegertAnzeigen(...)` in
    /// `BetragValidierung.swift` (Opus-Review-Befund B-19, P5-Nachbesserung Runde 4) – dieselbe Logik
    /// wie in `ErfassungAnsicht`.
    @State private var betragFehler: GeldbetragFehler?
    @State private var betragFehlerAufgabe: Task<Void, Never>?

    /// D-7: Felder, die eine Tastatur einblenden und deshalb über das `ScrollViewReader`-Ziel unten
    /// aktiv über die Tastatur gescrollt werden. Datum (`DatePicker`) sowie die drei `Picker` lösen
    /// keine Tastatur aus und sind deshalb bewusst nicht Teil dieses Mechanismus.
    private enum FormFeld: Hashable {
        case betrag, haendler, notiz
    }
    @FocusState private var fokussiertesFeld: FormFeld?

    /// B-4: fester Höhenrahmen der Händler-Vorschlagsliste bei fokussiertem Feld (~drei Zeilen sichtbar,
    /// weitere Treffer scrollbar) – unabhängig von der tatsächlichen Trefferzahl, siehe Kommentar an der
    /// Aufrufstelle in `formInhalt`.
    private static let haendlerVorschlaegeHoehe: CGFloat = 132

    init(
        modus: Modus,
        repositories: AppRepositories,
        kategorien: [Kategorie],
        speicherUeberschreibung: ((Ausgabe, Haendler?, Kalendertag) async throws -> Ausgabe)? = nil,
        onGespeichert: @escaping (Ausgabe) async -> Void
    ) {
        self.modus = modus
        self.repositories = repositories
        self.kategorien = kategorien
        self.speicherUeberschreibung = speicherUeberschreibung
        self.onGespeichert = onGespeichert

        switch modus {
        case .neu(let betragVorbelegt):
            _betragEingabe = State(initialValue: betragVorbelegt)
            // Eine eigene, kurzlebige `SystemUhr()`-Instanz statt `self.uhr`: `self` ist an dieser
            // Stelle im Initialisierer noch nicht vollständig aufgebaut, ein Zugriff auf eine
            // gespeicherte Eigenschaft ist deshalb nicht möglich. `self.uhr` wird ab `body` regulär
            // für `heuteDate`/`speichern()` verwendet – dort existieren dann keine zwei Uhrquellen.
            _datum = State(initialValue: SystemUhr().heute().alsUTCDatum())
            _kategorieID = State(initialValue: nil)
            _unterkategorieID = State(initialValue: nil)
            _ausgewaehlteHaendlerID = State(initialValue: nil)
            _zahlungsquelleID = State(initialValue: nil)
            _notiz = State(initialValue: "")
        case .bearbeiten(let ausgabe):
            _betragEingabe = State(initialValue: ausgabe.betrag.formatiert())
            _datum = State(initialValue: ausgabe.datum.alsUTCDatum())
            _kategorieID = State(initialValue: ausgabe.kategorieID)
            _unterkategorieID = State(initialValue: ausgabe.unterkategorieID)
            _ausgewaehlteHaendlerID = State(initialValue: ausgabe.haendlerID)
            _zahlungsquelleID = State(initialValue: ausgabe.zahlungsquelleID)
            _notiz = State(initialValue: ausgabe.notiz ?? "")
        }
    }

    private var navigationsTitel: LocalizedStringKey {
        switch modus {
        case .neu: return "erfassung.detail.titel.neu"
        case .bearbeiten: return "erfassung.detail.titel.bearbeiten"
        }
    }

    private var heuteDate: Date { uhr.heute().alsUTCDatum() }

    private var betragIstGueltig: Bool {
        (try? Geldbetrag.auswerten(betragEingabe)) != nil
    }

    private var kannSpeichern: Bool {
        kategorieID != nil && betragIstGueltig && !wirdGespeichert
    }

    private var anzeigbareKategorien: [Kategorie] {
        guard let zusaetzlicheKategorie,
            !kategorien.contains(where: { $0.metadaten.id == zusaetzlicheKategorie.metadaten.id })
        else {
            return kategorien
        }
        return (kategorien + [zusaetzlicheKategorie]).sorted { $0.sortierung < $1.sortierung }
    }

    private var anzeigbareZahlungsquellen: [Zahlungsquelle] {
        zahlungsquellen.filter { !$0.archiviert || $0.metadaten.id == zahlungsquelleID }
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { bildschirmPosition in
                formInhalt(scrollTo: bildschirmPosition)
            }
            .navigationTitle(navigationsTitel)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("allgemein.abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("allgemein.speichern") { speichern() }
                        .accessibilityIdentifier("erfassung.detail.speichern")
                        .disabled(!kannSpeichern)
                }
            }
            .disabled(wirdGespeichert || wirdInDenPapierkorbVerschoben)
            .task { await initialLaden() }
            .onChange(of: betragEingabe) { _, neuerText in
                betragFehlerVerzoegertAnzeigen(fuer: neuerText, bisherigeAufgabe: &betragFehlerAufgabe) {
                    betragFehler = $0
                }
            }
            .onChange(of: kategorieID) { _, neueKategorieID in
                unterkategorieID = nil
                Task { await unterkategorienLaden(kategorieID: neueKategorieID, einschliesslichAktueller: nil) }
            }
            .onChange(of: zahlungsquelleID) { _, _ in
                // Jede Änderung – auch die Rückkehr auf „keine" – macht den Wert endgültig. Die
                // einmalige Vorbelegung unten löst dies ebenfalls aus, was unschädlich ist: Danach
                // gibt es ohnehin nichts mehr vorzubelegen.
                zahlungsquelleSteht = true
            }
            .onChange(of: haendlerText) { _, neuerText in
                guard neuerText != ausgewaehlterHaendlerName else { return }
                ausgewaehlteHaendlerID = nil
                ausgewaehlterHaendlerName = nil
                Task { await haendlerVorschlaegeLaden(fuer: neuerText) }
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
    }

    /// Ausgelagert aus `body` (D-7): Ein `ScrollViewReader` benötigt sein Ziel-`proxy` sowohl für den
    /// `Form`-Inhalt selbst als auch für die beiden `onChange`-Korrekturen unten – beides gemeinsam in
    /// `body` hätte die ohnehin schon große Typprüfung des Formulars weiter verschärft.
    private func formInhalt(scrollTo bildschirmPosition: ScrollViewProxy) -> some View {
        Form {
            if case .bearbeiten(let bestehend) = modus, bestehend.herkunft == .wiederkehrend {
                Section {
                    Text("erfassung.detail.wiederkehrend_hinweis")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .accessibilityIdentifier("erfassung.detail.wiederkehrend_hinweis")
            }

            Section("erfassung.detail.betrag.titel") {
                TextField("erfassung.detail.betrag.platzhalter", text: $betragEingabe)
                    .keyboardType(.decimalPad)
                    .focused($fokussiertesFeld, equals: .betrag)
                    .id(FormFeld.betrag)
                    .accessibilityIdentifier("erfassung.detail.betrag")
                if let betragFehler {
                    Text(betragFehlermeldungsText(betragFehler))
                        .font(.caption)
                        .foregroundStyle(.red)
                        .accessibilityIdentifier("erfassung.detail.betrag.fehlermeldung")
                }
            }

            Section("erfassung.detail.datum.titel") {
                DatePicker(
                    "erfassung.detail.datum.titel",
                    selection: $datum,
                    in: ...heuteDate,
                    displayedComponents: .date
                )
                .labelsHidden()
                // `datum` liegt auf UTC-Mitternacht (`Kalendertag.alsUTCDatum()`, ADR-006). Ohne
                // diese Umgebungsvorgabe rendert und mutiert `DatePicker` über
                // `Calendar.current`/die lokale Zeitzone – in Zeitzonen westlich von UTC (z. B.
                // `America/Los_Angeles`) zeigte die Vorbelegung dann den Vortag, die Obergrenze
                // `...heuteDate` schloss den tatsächlichen lokalen heutigen Tag aus, und eine
                // Auswahl behielt die lokale Uhrzeit bei, wodurch `Kalendertag(ausUTCDatum:)`
                // beim Speichern den Folgetag lesen konnte (Opus-Review-Befund B-5). Analog zur
                // Absicherung in `Kalendertag+Anzeige.swift`.
                .environment(\.timeZone, TimeZone(identifier: "UTC") ?? .gmt)
                .accessibilityIdentifier("erfassung.detail.datum")
                // Erklärt die Grenze `in: ...heuteDate` in Worten (F-02): Der Kalender lässt eine
                // zukünftige Auswahl strukturell gar nicht erst zu (kein Fehlerzustand, den man
                // durch Auswahl herbeiführen könnte, siehe `NextMonth` oben), daher ein dauerhafter
                // Hinweistext statt einer bedingten Fehlermeldung.
                Text("erfassung.detail.datum.hinweis")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("erfassung.detail.datum.hinweis")
            }

            Section {
                Picker("erfassung.detail.kategorie.titel", selection: $kategorieID) {
                    Text("erfassung.detail.kategorie.keine_auswahl").tag(UUID?.none)
                    ForEach(anzeigbareKategorien, id: \.metadaten.id) { kategorie in
                        Label(kategorie.name, systemImage: kategorie.symbol ?? "circle")
                            .tag(Optional(kategorie.metadaten.id))
                    }
                }
                .accessibilityIdentifier("erfassung.detail.kategorie")

                if !unterkategorien.isEmpty {
                    Picker("erfassung.detail.unterkategorie.titel", selection: $unterkategorieID) {
                        Text("erfassung.detail.unterkategorie.keine").tag(UUID?.none)
                        ForEach(unterkategorien, id: \.metadaten.id) { unterkategorie in
                            Text(unterkategorie.name).tag(Optional(unterkategorie.metadaten.id))
                        }
                    }
                    .accessibilityIdentifier("erfassung.detail.unterkategorie")
                }
            } header: {
                Text("erfassung.detail.kategorie.titel")
            }

            Section("erfassung.detail.haendler.titel") {
                TextField("erfassung.detail.haendler.platzhalter", text: $haendlerText)
                    .focused($fokussiertesFeld, equals: .haendler)
                    .id(FormFeld.haendler)
                    .accessibilityIdentifier("erfassung.detail.haendler")
                // B-4 (P9.1 Stopp E, Gerätebefund): Solange das Händlerfeld fokussiert ist, bekommt die
                // Vorschlagsliste einen **festen** Höhenrahmen (`haendlerVorschlaegeHoehe`) statt einer
                // mit der Trefferzahl mitwachsenden/schrumpfenden `ForEach`-Zeilenzahl – genau die unten
                // in `formInhalt` identifizierte, am Gerät bestätigte Ursache dafür, dass `Form`s
                // eingebaute Tastatur-Ausweichlogik das Feld nicht zuverlässig sichtbar hielt. Der
                // Rahmen bleibt bei null, einem oder vielen Vorschlägen strukturell dieselbe eine
                // „Zeile" der `Form` – nur sein Inhalt scrollt bei mehr als drei Treffern. Außerhalb des
                // Fokus entfällt der Rahmen vollständig, damit das Bearbeiten-Formular ohne aktive
                // Eingabe keinen dauerhaften Leerraum zeigt.
                if fokussiertesFeld == .haendler {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(haendlerVorschlaege, id: \.metadaten.id) { vorschlag in
                                Button(vorschlag.anzeigename) { haendlerVorschlagWaehlen(vorschlag) }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .accessibilityIdentifier("erfassung.detail.haendler.vorschlag")
                            }
                        }
                    }
                    .frame(height: Self.haendlerVorschlaegeHoehe)
                }
            }

            Section("erfassung.detail.zahlungsquelle.titel") {
                Picker("erfassung.detail.zahlungsquelle.titel", selection: $zahlungsquelleID) {
                    Text("erfassung.detail.zahlungsquelle.keine").tag(UUID?.none)
                    ForEach(anzeigbareZahlungsquellen, id: \.metadaten.id) { zahlungsquelle in
                        Text(zahlungsquelle.name).tag(Optional(zahlungsquelle.metadaten.id))
                    }
                }
                .accessibilityIdentifier("erfassung.detail.zahlungsquelle")
            }

            Section("erfassung.detail.notiz.titel") {
                TextField("erfassung.detail.notiz.platzhalter", text: $notiz, axis: .vertical)
                    .focused($fokussiertesFeld, equals: .notiz)
                    .id(FormFeld.notiz)
                    .accessibilityIdentifier("erfassung.detail.notiz")
            }

            // D-6: „In den Papierkorb“ nur beim Bearbeiten einer bestehenden Ausgabe – bei einer
            // Neuanlage (`.neu`) gibt es noch keine gespeicherte Ausgabe, die man löschen könnte.
            if case .bearbeiten = modus {
                Section {
                    Button("erfassung.detail.papierkorb.schaltflaeche") { inDenPapierkorbVerschieben() }
                        .foregroundStyle(.red)
                        .accessibilityIdentifier("erfassung.detail.papierkorb.schaltflaeche")
                }
            }
        }
        // D-7/B-4 (P9.1 Stopp E): Die ursprüngliche Untersuchung der View-Hierarchie hatte als
        // wahrscheinlichste Ursache das dynamisch wachsende/schrumpfende `ForEach(haendlerVorschlaege,
        // ...)` unmittelbar unter dem Händlerfeld vermutet – bei jedem Tastendruck lädt
        // `haendlerVorschlaegeLaden(fuer:)` neu und änderte damit die Zeilenzahl der `Form`, während
        // die Tastatur eingeblendet war. Die Gerätenachprüfung in Schritt 11 Phase 2 bestätigte genau
        // dieses Verschwinden hinter der Tastatur. Behoben durch den festen Höhenrahmen der
        // Vorschlagsliste oben (`haendlerVorschlaegeHoehe`): Die Zeilenzahl der `Form` ändert sich jetzt
        // während der aktiven Eingabe nicht mehr, unabhängig von der Trefferzahl. Der `ScrollViewReader`
        // bleibt als zusätzliche, weiterhin rein zustandsgebundene Korrektur bestehen (kein
        // zeitbasierter Workaround) – einmal bei jedem Fokuswechsel und zusätzlich, falls sich die
        // Vorschlagsliste dennoch ändert, während das Händlerfeld fokussiert bleibt. Die bestehenden
        // Regressionstests (`ErfassungDetailUITests`) durchlaufen weiterhin Fokus/Eingabe auf Händler-
        // und Notizfeld erfolgreich; die abschließende Sichtbarkeitsbestätigung über der echten
        // Gerätetastatur ist Gegenstand der gezielten Nachprüfung zu B-4 (kein Simulatornachweis, R-5).
        .onChange(of: fokussiertesFeld) { _, neuesFeld in
            guard let neuesFeld else { return }
            withAnimation {
                bildschirmPosition.scrollTo(neuesFeld, anchor: .bottom)
            }
        }
        .onChange(of: haendlerVorschlaege) { _, _ in
            guard fokussiertesFeld == .haendler else { return }
            withAnimation {
                bildschirmPosition.scrollTo(FormFeld.haendler, anchor: .bottom)
            }
        }
    }

    private func haendlerVorschlagWaehlen(_ haendler: Haendler) {
        ausgewaehlterHaendlerName = haendler.anzeigename
        haendlerText = haendler.anzeigename
        ausgewaehlteHaendlerID = haendler.metadaten.id
        haendlerVorschlaege = []
    }

    private func initialLaden() async {
        do {
            zahlungsquellen = try await repositories.zahlungsquellen.alle(einschliesslichArchivierter: true)
            zahlungsquelleVorbelegen()
            await unterkategorienLaden(kategorieID: kategorieID, einschliesslichAktueller: unterkategorieID)

            if case .bearbeiten(let ausgabe) = modus {
                if let haendlerID = ausgabe.haendlerID,
                    let haendler = try await repositories.haendler.finden(id: haendlerID)
                {
                    ausgewaehlterHaendlerName = haendler.anzeigename
                    haendlerText = haendler.anzeigename
                }
                if !kategorien.contains(where: { $0.metadaten.id == ausgabe.kategorieID }) {
                    zusaetzlicheKategorie = try await repositories.kategorien.finden(id: ausgabe.kategorieID)
                }
            }
        } catch {
            fehlermeldung = error.localizedDescription
        }
    }

    /// Belegt eine **neue** Ausgabe mit der wirksamen Standard-Zahlungsquelle vor (E-10) – genau
    /// einmal, und nur solange im Formular noch keine Entscheidung feststeht.
    ///
    /// Beim Bearbeiten einer bestehenden Ausgabe passiert hier nichts: Deren gespeicherte
    /// Zahlungsquelle bleibt erhalten und wird nie durch den aktuellen Standard ersetzt – ein
    /// Standardwechsel verändert keine bestehende Ausgabe (I-1a).
    ///
    /// `ermitteln(_:)` filtert archivierte Quellen selbst heraus; die hier geladene Liste enthält sie
    /// bewusst weiterhin, weil der Picker die archivierte Quelle einer bearbeiteten Ausgabe zeigen
    /// können muss (`anzeigbareZahlungsquellen`).
    private func zahlungsquelleVorbelegen() {
        guard case .neu = modus, !zahlungsquelleSteht else { return }
        zahlungsquelleID = StandardZahlungsquelle.ermitteln(zahlungsquellen)?.metadaten.id
        zahlungsquelleSteht = true
    }

    private func unterkategorienLaden(kategorieID: UUID?, einschliesslichAktueller aktuelleUnterkategorieID: UUID?)
        async
    {
        guard let kategorieID else {
            unterkategorien = []
            return
        }
        do {
            let alle = try await repositories.unterkategorien.fuerKategorie(
                kategorieID, einschliesslichArchivierter: true)
            unterkategorien = alle.filter { !$0.archiviert || $0.metadaten.id == aktuelleUnterkategorieID }
        } catch {
            fehlermeldung = error.localizedDescription
        }
    }

    private func haendlerVorschlaegeLaden(fuer text: String) async {
        let getrimmt = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !getrimmt.isEmpty else {
            haendlerVorschlaege = []
            return
        }
        do {
            haendlerVorschlaege = try await repositories.haendler.vorschlaege(fuerEingabe: text)
        } catch {
            fehlermeldung = error.localizedDescription
        }
    }

    private func speichern() {
        guard let kategorieID else { return }
        wirdGespeichert = true
        Task {
            do {
                let betrag = try Geldbetrag.auswerten(betragEingabe)
                let heute = uhr.heute()
                let ausgabendatum = try Kalendertag(ausUTCDatum: datum)

                // Ein freitextlich eingetragener neuer Händler wird hier nur als Wert konstruiert,
                // nicht separat gespeichert: `EntitaetsMetadaten.neuAngelegt(heute:)` vergibt die ID
                // bereits clientseitig, bevor irgendetwas persistiert wird. Die Ausgabe kann diese ID
                // deshalb sofort referenzieren; `AusgabeErfassung.speichern(...)` schreibt beide
                // Entitäten anschließend gemeinsam in einer Transaktion (P5-Nachbesserung,
                // Opus-Review-Befund B-4: die frühere Zwei-Schritt-Fassung – erst Händler, dann
                // Ausgabe – konnte bei einem Fehlschlag des zweiten Schreibvorgangs einen dauerhaft
                // unreferenzierten Händler hinterlassen).
                var endgueltigeHaendlerID = ausgewaehlteHaendlerID
                var neuerHaendlerWert: Haendler?
                let getrimmterHaendlerText = haendlerText.trimmingCharacters(in: .whitespacesAndNewlines)
                if endgueltigeHaendlerID == nil, !getrimmterHaendlerText.isEmpty {
                    // E-2: Die im Formular gewählte Kategorie wird als Standardkategorie-Vorbelegung
                    // (E-1) auf den neu angelegten Händler übertragen – nur bei der Neuanlage, ein
                    // bereits bestehender, per Vorschlag ausgewählter Händler (oben in
                    // `endgueltigeHaendlerID`) bleibt davon unberührt.
                    let neuerHaendler = try Haendler(
                        metadaten: .neuAngelegt(heute: heute),
                        anzeigename: getrimmterHaendlerText,
                        standardKategorieID: kategorieID
                    )
                    neuerHaendlerWert = neuerHaendler
                    endgueltigeHaendlerID = neuerHaendler.metadaten.id
                }

                let bestehendeMetadaten: EntitaetsMetadaten
                let herkunft: Herkunft
                let geloeschtAm: Kalendertag?
                switch modus {
                case .neu:
                    bestehendeMetadaten = .neuAngelegt(heute: heute)
                    herkunft = .manuell
                    geloeschtAm = nil
                case .bearbeiten(let bestehend):
                    bestehendeMetadaten = bestehend.metadaten
                    herkunft = bestehend.herkunft
                    geloeschtAm = bestehend.geloeschtAm
                }

                let getrimmteNotiz = notiz.trimmingCharacters(in: .whitespacesAndNewlines)
                let ausgabe = try Ausgabe(
                    metadaten: bestehendeMetadaten,
                    betrag: betrag,
                    datum: ausgabendatum,
                    heute: heute,
                    kategorieID: kategorieID,
                    unterkategorieID: unterkategorieID,
                    haendlerID: endgueltigeHaendlerID,
                    zahlungsquelleID: zahlungsquelleID,
                    notiz: getrimmteNotiz.isEmpty ? nil : getrimmteNotiz,
                    herkunft: herkunft,
                    geloeschtAm: geloeschtAm
                )
                let gespeichert: Ausgabe
                if let speicherUeberschreibung {
                    gespeichert = try await speicherUeberschreibung(ausgabe, neuerHaendlerWert, heute)
                } else {
                    gespeichert = try await repositories.ausgabeErfassung.speichern(
                        ausgabe,
                        neuerHaendler: neuerHaendlerWert,
                        heute: heute
                    )
                }
                if let neuerHaendlerWert {
                    ausgewaehlteHaendlerID = neuerHaendlerWert.metadaten.id
                    ausgewaehlterHaendlerName = neuerHaendlerWert.anzeigename
                }
                wirdGespeichert = false
                await onGespeichert(gespeichert)
                dismiss()
            } catch {
                wirdGespeichert = false
                fehlermeldung = error.localizedDescription
            }
        }
    }

    /// D-6: einzige Aktion, die eine bestehende Ausgabe in den Papierkorb verschiebt – ausschließlich
    /// über die vorhandene reversible F-10/K5-Semantik (`Ausgabe.geloescht(am:)`) und denselben
    /// `AusgabeRepository`-Speicherpfad, den auch `PapierkorbAnsicht.wiederherstellen(_:)` und
    /// `ErfassungAnsicht.rueckgaengigMachen(_:)` verwenden – keine neue Löschmethode. Läuft bewusst
    /// über `repositories.ausgaben.speichern(...)`, nicht über `speicherUeberschreibung`: Eine
    /// wiederkehrend erzeugte Ausgabe wird beim Löschen wie jede andere behandelt, ohne
    /// Sonderbehandlung der zugehörigen `WiederholungsVorkommnis` – `geloescht(am:)` ändert nur das
    /// `Ausgabe`-Wertobjekt selbst.
    ///
    /// `onGespeichert` wird bewusst mit aufgerufen, obwohl nichts „gespeichert“ im engeren Sinn wurde:
    /// Der Aufrufer (`AusgabenListeAnsicht.bearbeitenFormular(fuer:)`) reagiert darauf ohnehin nur mit
    /// „Rückgängig“-Banner zurück zur vorherigen Fassung und einem Neuladen der Liste – beides ist für
    /// eine Papierkorb-Verschiebung genauso richtig wie für eine inhaltliche Änderung, eine zweite,
    /// fast identische Callback-Signatur wäre unnötige Duplikation.
    private func inDenPapierkorbVerschieben() {
        guard case .bearbeiten(let bestehend) = modus else { return }
        wirdInDenPapierkorbVerschoben = true
        Task {
            do {
                let heute = uhr.heute()
                let geloescht = bestehend.geloescht(am: heute)
                _ = try await repositories.ausgaben.speichern(geloescht, heute: heute)
                wirdInDenPapierkorbVerschoben = false
                await onGespeichert(geloescht)
                dismiss()
            } catch {
                wirdInDenPapierkorbVerschoben = false
                fehlermeldung = error.localizedDescription
            }
        }
    }
}
