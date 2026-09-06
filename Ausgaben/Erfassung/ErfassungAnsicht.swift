import AusgabenDomain
import SwiftUI

/// Zwei-Schritt-Erfassung einer einmaligen Ausgabe (F-02, F-04): Betrag eingeben, Schnellkategorie
/// antippen speichert sofort mit heutigem Datum. „Weitere Details“ öffnet das vollständige Formular
/// für seltene Kategorien sowie Datum, Unterkategorie, Händler, Zahlungsquelle und Notiz.
struct ErfassungAnsicht: View {
    @Environment(\.appRepositories) private var repositories

    var body: some View {
        if let repositories {
            ErfassungInhaltAnsicht(repositories: repositories)
        } else {
            ContentUnavailableView {
                Label("navigation.tab.erfassung", systemImage: "plus.circle")
            } description: {
                Text("erfassung.nicht_verfuegbar")
            }
            .accessibilityIdentifier("erfassung.nicht_verfuegbar")
        }
    }
}

#Preview {
    ErfassungAnsicht()
}

/// Eigene Ansicht statt eines optionalen `repositories` in `ErfassungAnsicht` selbst – analog zu
/// `VerwaltungAnsicht`/`VerwaltungInhaltAnsicht` (P4).
private struct ErfassungInhaltAnsicht: View {
    let repositories: AppRepositories
    private let uhr: any Uhr = SystemUhr()

    @State private var betragEingabe = ""
    @State private var kategorien: [Kategorie] = []
    @State private var schnellkategorien: [Kategorie] = []
    /// Händler-Schnellzugriffe (P9.1, E-12, S-3) – eigene Zeile unterhalb der Kategorien, konkurriert
    /// nicht um deren bis zu acht Plätze.
    @State private var schnellhaendler: [Haendler] = []
    @State private var zeigtDetails = false
    @State private var fehlermeldung: String?
    @State private var rueckgaengig = RueckgaengigZustand()
    /// Sperrt die Schnellkategorien während ein Speichervorgang läuft (Opus-Review-Befund B-3): Ohne
    /// diese Sperre könnte ein zweiter Tipp auf eine Schnellkategorie, bevor der erste `await
    /// speichern(...)` zurückkehrt, eine zweite, identische Ausgabe anlegen – Rückgängig kann laut
    /// Spezifikation nur „genau eine Aktion" rückgängig machen, die zweite Ausgabe bliebe dauerhaft
    /// im Bestand. Dasselbe Muster wie `ErfassungDetailAnsicht.wirdGespeichert`.
    @State private var wirdGespeichert = false
    @FocusState private var betragFokussiert: Bool

    /// Verzögert angezeigter Betragsfehler (F-03) – `nil` bei leerem Feld, gültigem Betrag oder solange
    /// eine gerade erst erkannte ungültige Eingabe noch nicht lange genug unverändert stand
    /// (`betragFehlerVerzoegertAnzeigen(...)`, Opus-Review-Befund B-19: verhindert ein Aufblitzen der
    /// Meldung bei flüchtig ungültigen Zwischenzuständen während des Tippens, z. B. "12," vor "12,50").
    @State private var betragFehler: GeldbetragFehler?
    @State private var betragFehlerAufgabe: Task<Void, Never>?

    /// D-5, ausschließlich für UI-Tests: unterdrückt nur den initialen Autofokus des Betragsfelds
    /// unten (`.task`), keine andere Erfassungs-, Tastatur-, Speicher- oder Navigationslogik. Grund:
    /// Ein programmgesteuerter Fokus unmittelbar nach App-Start führt in der aktuell verwendeten
    /// iOS-26.5-Simulator-Umgebung bei der unmittelbar folgenden XCUITest-Aktion vereinzelt zu einem
    /// ungültigen Trefferpunkt bzw. einer ausbleibenden Sheet-Präsentation. Ob das ein reales
    /// Bedienproblem oder eine Eigenheit dieser Testumgebung ist, ist **nicht geklärt** – das
    /// Produktverhalten selbst bleibt unverändert (Autofokus greift bei jedem echten App-Start); nur
    /// die allgemeinen, fachfremden UI-Tests starten standardmäßig ohne ihn, damit sie nicht auf
    /// diesen ungeklärten Befund treffen. Die gezielten D-5-Tests (`ErfassungUITests`) aktivieren ihn
    /// ausdrücklich. Reale Bedienbarkeit unmittelbar nach dem Autofokus bleibt Teil der
    /// zurückgestellten Geräteprüfungen G-3/G-4.
    private let autofokusDeaktiviert =
        ProcessInfo.processInfo.environment["UI_TESTS_AUTOFOKUS_DEAKTIVIERT"] == "1"

    private var betragIstGueltig: Bool {
        (try? Geldbetrag.auswerten(betragEingabe)) != nil
    }

    var body: some View {
        NavigationStack {
            // B-6 (P9.1 Stopp E, Nachbesserung): Vormals eine nicht scrollende `VStack` mit
            // abschließendem `Spacer()`. Sobald die Händlerzeile (E-12) erscheint, überstieg der
            // Inhalt bei eingeblendeter Tastatur die verbleibende Höhe – „Weitere Details" lag
            // unerreichbar dahinter (siehe `docs/reviews/p9-1-stopp-e-codex-nachbesserung.md`). Eine
            // `ScrollView` nutzt Standard-SwiftUI-Tastaturausweichung: Der sichtbare Bereich erhält
            // automatisch einen unteren Content-Inset in Höhe der Tastatur, wodurch der sonst
            // verdeckte Rest durch Scrollen erreichbar wird – ganz ohne eine feste,
            // gerätespezifische Bildschirmhöhe. `.scrollDismissesKeyboard(.never)` verhindert, dass
            // dieses Scrollen selbst schon die Tastatur schließt: Der B-5-Ausstieg über „Fertig"
            // bleibt der einzige Weg, den Fokus zurückzusetzen.
            ScrollView {
                VStack(spacing: 24) {
                    betragsFeld
                    if let betragFehler {
                        Text(betragFehlermeldungsText(betragFehler))
                            .font(.caption)
                            .foregroundStyle(.red)
                            .multilineTextAlignment(.center)
                            .accessibilityIdentifier("erfassung.betrag.fehlermeldung")
                    }
                    schnellkategorienRaster
                    if !schnellhaendler.isEmpty {
                        schnellhaendlerAbschnitt
                    }
                    Button("erfassung.weitere_details") {
                        betragFokussiert = false
                        zeigtDetails = true
                    }
                    .disabled(!betragIstGueltig || wirdGespeichert)
                    .accessibilityIdentifier("erfassung.weitere_details")
                }
                .padding()
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.never)
            .accessibilityIdentifier("erfassung.inhalt.scroll")
            .navigationTitle("navigation.tab.erfassung")
            // B-5 (P9.1 Stopp E, Nachbesserung): Der Tastaturausstieg liegt bewusst in der
            // **Navigationsleiste** und ausdrücklich *nicht* in einer Tastaturleiste
            // (`.toolbar(placement: .keyboard)`). Zwei am vorhandenen `.xcresult` belegte Gründe:
            //
            // 1. Eine Tastaturleiste wird nicht aufgebaut, wenn der Fokus **programmgesteuert** aus
            //    dem `.task` unten kommt (D-5-Autofokus) statt aus einem Tipp auf das Feld. Genau das
            //    ist aber der von B-5 gemeldete Fall: App öffnen, leeres Feld, Tastatur steht. Im
            //    Fehlerbild des Autofokus-Laufs war die Dezimaltastatur vollständig vorhanden, der
            //    Zubehörbereich (`inputView`) darüber jedoch leer – die „Fertig"-Taste existierte
            //    nicht. Bei tippgesteuertem Fokus wurde dieselbe Leiste dagegen aufgebaut.
            // 2. Eine aufgebaute Tastaturleiste belegt zusätzlich rund 48 pt über der Tastatur.
            //    Zusammen mit der Händlerzeile (E-12) überstieg der Inhalt dieses Bildschirms damit
            //    den verbleibenden Platz so weit, dass „Weitere Details" unter die Tastaturleiste
            //    rutschte und Tipps darauf ins Leere liefen.
            //
            // Ein Navigationsleisten-Knopf hängt allein an `betragFokussiert`, wird also unabhängig
            // davon aufgebaut, wie der Fokus entstanden ist, und überlagert keinen Inhalt.
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if betragFokussiert {
                        Button("allgemein.fertig") { betragFokussiert = false }
                            .accessibilityIdentifier("erfassung.betrag.tastatur_fertig")
                    }
                }
            }
            // D-5: Das Betragsfeld wird genau einmal je vollständigem App-Start fokussiert – `.task`
            // läuft nur einmal für die gesamte Lebensdauer dieser View, nicht bei jedem Tab-Wechsel
            // erneut (geprüft: bleibt bei einem Tab-Wechsel weg und zurück bei genau einem
            // Durchlauf). Eine Rückkehr zum Erfassungsreiter innerhalb derselben App-Sitzung löst
            // deshalb keinen erneuten Autofokus-Aufruf aus; erst ein vollständiger Neustart der App
            // (neue View-Instanz) tut das wieder.
            .task {
                await schnellkategorienNeuBerechnen()
                if !zeigtDetails, !autofokusDeaktiviert { betragFokussiert = true }
            }
            .onChange(of: betragEingabe) { _, neuerText in
                betragFehlerVerzoegertAnzeigen(fuer: neuerText, bisherigeAufgabe: &betragFehlerAufgabe) {
                    betragFehler = $0
                }
            }
            .overlay(alignment: .bottom) {
                if rueckgaengig.sichtbar {
                    RueckgaengigBanner(text: "erfassung.gespeichert") { rueckgaengig.ausloesen() }
                        .padding(.bottom, 8)
                }
            }
            .animation(.default, value: rueckgaengig.sichtbar)
            .sheet(isPresented: $zeigtDetails) {
                ErfassungDetailAnsicht(
                    modus: .neu(betragVorbelegt: betragEingabe),
                    repositories: repositories,
                    kategorien: kategorien
                ) { gespeicherteAusgabe in
                    betragEingabe = ""
                    rueckgaengig.zeigen { await rueckgaengigMachen(gespeicherteAusgabe) }
                    await schnellkategorienNeuBerechnen()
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
    }

    // B-5 (P9.1 Stopp E): Das Dezimal-Tastenfeld hat kein Zeilenschalter-/„Fertig"-Symbol und lässt
    // sich bei leerem Feld auch nicht durch Herunterwischen oder Antippen daneben schließen
    // (Geräte-Neubefund, Schritt 11 Phase 2) – ohne einen eigenen Knopf gäbe es keinen bedienbaren
    // Ausstieg aus dem leeren Zustand außer einer tatsächlichen Eingabe. Der Knopf (in der
    // Navigationsleiste, Begründung der Platzierung in `body`) setzt ausschließlich den Fokus zurück:
    // keine Eingabe wird verändert oder verworfen, keine Ausgabe entsteht, die bestehende
    // Betragsvalidierung bleibt unberührt. Der initiale Autofokus (G-3) bleibt unverändert bestehen –
    // der Knopf wirkt nur auf einen bereits bestehenden Fokus.
    private var betragsFeld: some View {
        TextField("erfassung.betrag.platzhalter", text: $betragEingabe)
            .keyboardType(.decimalPad)
            .font(.system(size: 48, weight: .semibold))
            .multilineTextAlignment(.center)
            .focused($betragFokussiert)
            .accessibilityIdentifier("erfassung.betrag")
    }

    private var schnellkategorienRaster: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 90))], spacing: 12) {
            ForEach(schnellkategorien, id: \.metadaten.id) { kategorie in
                Button {
                    schnellkategorieAntippen(kategorie)
                } label: {
                    VStack {
                        Image(systemName: kategorie.symbol ?? "circle")
                            .font(.title2)
                        Text(kategorie.name)
                            .font(.caption)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                }
                .buttonStyle(.bordered)
                .disabled(!betragIstGueltig || wirdGespeichert)
                .accessibilityIdentifier("erfassung.schnellkategorie.\(kategorie.metadaten.id.uuidString)")
            }
        }
    }

    /// Eigene, klar bezeichnete Zeile unterhalb der Kategorie-Schnellaktionen (E-12): Händler und
    /// Kategorien konkurrieren nicht um Plätze, die bis zu acht Kategorieplätze bleiben unverändert.
    /// Jede Kachel zeigt Name **und** die vorhandene Darstellung aus Symbol, Logo oder
    /// `storefront`-Fallback (`HaendlerDarstellung`, E-7) – das Bild ist dabei nie alleiniger
    /// Bedeutungsträger, weil kein `kennungPraefix` übergeben wird und der Name als Text daneben
    /// steht (wie `HaendlerZeile` in der Verwaltung).
    private var schnellhaendlerAbschnitt: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("erfassung.haendler.titel")
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("erfassung.haendler.titel")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 90))], spacing: 12) {
                ForEach(schnellhaendler, id: \.metadaten.id) { haendler in
                    Button {
                        schnellhaendlerAntippen(haendler)
                    } label: {
                        VStack {
                            HaendlerDarstellung(haendler: haendler, logoSpeicher: repositories.haendlerLogos)
                            Text(haendler.anzeigename)
                                .font(.caption)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                    }
                    .buttonStyle(.bordered)
                    .disabled(!betragIstGueltig || wirdGespeichert)
                    .accessibilityIdentifier("erfassung.schnellhaendler.\(haendler.metadaten.id.uuidString)")
                }
            }
        }
    }

    /// Lädt aktive Kategorien und Händler sowie die Nutzungshäufigkeit aktiver Ausgaben neu und
    /// berechnet daraus sowohl die Schnellkategorien (F-04, `Schnellkategorien.auswahl(...)`) als auch
    /// die Händler-Schnellzugriffe (P9.1, `Schnellhaendler.auswahl(...)`). Nach jeder
    /// Erfassung/Rückgängig und beim initialen Laden erneut aufgerufen (I-3), damit sich häufig
    /// genutzte Kategorien/Händler unmittelbar in der Reihenfolge niederschlagen und eine
    /// Archivierung oder eine geänderte Standardkategorie beim nächsten Durchlauf wirkt.
    ///
    /// Beide Zählungen laufen über dieselbe, einmalig geladene `aktiveAusgaben`-Menge (E-12: „kein
    /// zusätzlicher Fetch" für die Händlernutzung).
    private func schnellkategorienNeuBerechnen() async {
        do {
            kategorien = try await repositories.kategorien.alle(einschliesslichArchivierter: false)
            let aktiveHaendler = try await repositories.haendler.alle(einschliesslichArchivierter: false)
            let aktiveAusgaben = try await repositories.ausgaben.suchen(AusgabenFilter())

            let kategorieNutzung = AusgabenNutzungszaehler.zaehleKategorieNutzung(aktiveAusgaben)
            schnellkategorien = Schnellkategorien.auswahl(kategorien: kategorien, nutzungAnzahl: kategorieNutzung)

            let kategorienNachID = Dictionary(uniqueKeysWithValues: kategorien.map { ($0.metadaten.id, $0) })
            let haendlerNutzung = AusgabenNutzungszaehler.zaehleHaendlerNutzung(aktiveAusgaben)
            schnellhaendler = Schnellhaendler.auswahl(
                haendler: aktiveHaendler,
                kategorienNachID: kategorienNachID,
                nutzungAnzahl: haendlerNutzung
            )
        } catch {
            fehlermeldung = error.localizedDescription
        }
    }

    private func schnellkategorieAntippen(_ kategorie: Kategorie) {
        wirdGespeichert = true
        Task {
            do {
                let betrag = try Geldbetrag.auswerten(betragEingabe)
                let heute = uhr.heute()
                // Die wirksame Standardquelle wird bewusst **hier**, unmittelbar vor dem Speichern,
                // gelesen und nicht in einem `@State` vorgehalten (E-10): `.task` dieser Ansicht läuft
                // nur einmal je App-Start (siehe Autofokus-Kommentar oben), eine zwischenzeitliche
                // Änderung in der Verwaltung würde eine vorgehaltene Fassung sonst dauerhaft veralten
                // lassen. Ein zusätzlicher Repository-Aufruf je Schnellerfassung ist der ehrlichere
                // Preis gegenüber einer stillen Vorbelegung mit der falschen Quelle.
                let aktiveQuellen = try await repositories.zahlungsquellen.alle(einschliesslichArchivierter: false)
                let ausgabe = try Ausgabe(
                    metadaten: .neuAngelegt(heute: heute),
                    betrag: betrag,
                    datum: heute,
                    heute: heute,
                    kategorieID: kategorie.metadaten.id,
                    zahlungsquelleID: StandardZahlungsquelle.ermitteln(aktiveQuellen)?.metadaten.id
                )
                let gespeichert = try await repositories.ausgaben.speichern(ausgabe, heute: heute)
                betragEingabe = ""
                betragFokussiert = false
                wirdGespeichert = false
                rueckgaengig.zeigen { await rueckgaengigMachen(gespeichert) }
                await schnellkategorienNeuBerechnen()
            } catch {
                wirdGespeichert = false
                fehlermeldung = error.localizedDescription
            }
        }
    }

    /// Ein Tap setzt Händler **und** dessen verwaltete Standardkategorie gemeinsam (E-12) – es gibt
    /// keine automatische Händlerwahl ohne diesen bewussten Tap (I-3, K12). Genau ein vorhandener
    /// `AusgabeErfassung`-Aufruf mit `neuerHaendler: nil`, da hier stets ein bereits bestehender,
    /// gerade als Kandidat geladener Händler angetippt wird – keine zweite Transaktion.
    private func schnellhaendlerAntippen(_ haendler: Haendler) {
        // `Schnellhaendler.auswahl(...)` liefert ausschließlich Händler mit gesetzter, vorhandener und
        // nicht archivierter Standardkategorie (I-2); `standardKategorieID` ist an dieser Stelle also
        // strukturell gesetzt. Der `guard` bleibt dennoch defensiv, statt einen Force-Unwrap zu wagen.
        guard let standardKategorieID = haendler.standardKategorieID else { return }
        wirdGespeichert = true
        Task {
            do {
                let betrag = try Geldbetrag.auswerten(betragEingabe)
                let heute = uhr.heute()
                let aktiveQuellen = try await repositories.zahlungsquellen.alle(einschliesslichArchivierter: false)
                let ausgabe = try Ausgabe(
                    metadaten: .neuAngelegt(heute: heute),
                    betrag: betrag,
                    datum: heute,
                    heute: heute,
                    kategorieID: standardKategorieID,
                    haendlerID: haendler.metadaten.id,
                    zahlungsquelleID: StandardZahlungsquelle.ermitteln(aktiveQuellen)?.metadaten.id
                )
                let gespeichert = try await repositories.ausgabeErfassung.speichern(
                    ausgabe,
                    neuerHaendler: nil,
                    heute: heute
                )
                betragEingabe = ""
                betragFokussiert = false
                wirdGespeichert = false
                rueckgaengig.zeigen { await rueckgaengigMachen(gespeichert) }
                await schnellkategorienNeuBerechnen()
            } catch {
                wirdGespeichert = false
                fehlermeldung = error.localizedDescription
            }
        }
    }

    /// Rückgängig einer soeben gespeicherten Ausgabe: verschiebt sie in den Papierkorb (F-10) statt sie
    /// endgültig zu löschen – `AusgabeRepository` bietet dafür bewusst keine eigene Löschmethode
    /// (`geloescht(am:)` ist eine reguläre inhaltliche Änderung über `speichern(_:heute:)`).
    private func rueckgaengigMachen(_ ausgabe: Ausgabe) async {
        do {
            let heute = uhr.heute()
            _ = try await repositories.ausgaben.speichern(ausgabe.geloescht(am: heute), heute: heute)
            await schnellkategorienNeuBerechnen()
        } catch {
            fehlermeldung = error.localizedDescription
        }
    }
}
