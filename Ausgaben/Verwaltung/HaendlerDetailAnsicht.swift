import AusgabenDomain
import PhotosUI
import SwiftUI

/// Anzeigen und Bearbeiten eines einzelnen Händlers (P9.1 Schritt 6, um die Logoverwaltung aus
/// Schritt 7 erweitert): Standardkategorie, Symbol/Logo, Archivieren. Anders als
/// `ZahlungsquelleDetailAnsicht` ohne Nachfolge-/Übergabelogik – es gibt kein „genau eine aktive
/// Standardquelle"-Invariant für Händler.
///
/// **Logoverwaltung (E-5 bis E-7).** Diese Ansicht ist die einzige Stelle, an der ein Logo entsteht,
/// ersetzt oder entfernt wird. Sie hält dabei zwei gegenläufige Reihenfolgen ein:
///
/// - **Setzen/Ersetzen:** erst die Datei schreiben und prüfsummenrichtig bestätigen lassen, dann den
///   Deskriptor speichern. Ein neuer Deskriptor wird nie wirksam, bevor die Datei bereitsteht.
/// - **Entfernen:** erst den Deskriptor löschen, dann die Datei. Beim Entfernen ist „kein Logo" die
///   Absicht; eine übrig gebliebene Datei ohne Deskriptor wird nie angezeigt und nie exportiert,
///   während ein Deskriptor ohne Datei sichtbar bliebe.
///
/// Schlägt ein Schritt fehl, wird der **vorherige** Zustand wiederhergestellt: Die Bytes eines
/// bestehenden Logos werden vor dem Ersetzen in den Speicher gelesen und bei einem Fehlschlag des
/// Datenbankschreibvorgangs zurückgeschrieben.
struct HaendlerDetailAnsicht: View {
    @State var haendler: Haendler
    let repositories: AppRepositories
    let onAenderung: () async -> Void

    private let uhr: any Uhr = SystemUhr()

    @State private var zeigtBearbeiten = false
    @State private var fehlermeldung: String?
    @State private var nichtArchivierteKategorien: [Kategorie] = []
    @State private var standardKategorieName: String?

    @State private var logoBefund: LogoBefund?
    @State private var gewaehltesFoto: PhotosPickerItem?
    @State private var zuschnittQuelle: ZuschnittQuelle?
    @State private var wirdLogoVerarbeitet = false

    private var logoNichtLesbar: Bool {
        HaendlerAnzeige.logoNichtLesbar(haendler: haendler, logoBefund: logoBefund)
    }

    var body: some View {
        List {
            Section {
                darstellungsZeile
                LabeledContent("haendler.formular.standardkategorie") {
                    Text(standardKategorieName ?? String(localized: "haendler.formular.standardkategorie.keine"))
                }
                .accessibilityIdentifier("haendler.detail.standardkategorie")
                Button("allgemein.bearbeiten") { zeigtBearbeiten = true }
                    .accessibilityIdentifier("haendler.bearbeiten.schaltflaeche")
                Button(haendler.archiviert ? "stammdaten.entarchivieren" : "stammdaten.archivieren") {
                    archivierungUmschalten()
                }
                .accessibilityIdentifier("haendler.archivieren.schaltflaeche")
            }

            logoAbschnitt
        }
        .navigationTitle(haendler.anzeigename)
        .accessibilityIdentifier("haendler.detail")
        .disabled(wirdLogoVerarbeitet)
        .task { await kategorienLaden() }
        .task(id: haendler.logo?.pruefsumme) { await logoBefundErmitteln() }
        .sheet(isPresented: $zeigtBearbeiten) {
            HaendlerFormularAnsicht(
                titel: "allgemein.bearbeiten",
                name: haendler.anzeigename,
                symbol: haendler.symbol,
                standardKategorieID: haendler.standardKategorieID,
                hatLogo: haendler.logo != nil,
                repositories: repositories
            ) { name, symbol, standardKategorieID in
                await bearbeiten(name: name, symbol: symbol, standardKategorieID: standardKategorieID)
            }
        }
        .sheet(item: $zuschnittQuelle) { quelle in
            HaendlerLogoZuschnittAnsicht(bild: quelle.bild) { daten in
                await logoUebernehmen(daten)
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

    // MARK: - Darstellung und Logo

    private var darstellungsZeile: some View {
        LabeledContent("stammdaten.formular.symbol") {
            HStack(spacing: 8) {
                HaendlerDarstellung(
                    haendler: haendler,
                    logoSpeicher: repositories.haendlerLogos,
                    kantenlaenge: 28,
                    kennungPraefix: "haendler.detail.symbol"
                )
                if haendler.logo != nil {
                    Text("haendler.detail.logo_vorhanden")
                }
            }
        }
    }

    @ViewBuilder
    private var logoAbschnitt: some View {
        Section {
            if logoNichtLesbar {
                Label("haendler.logo.nicht_lesbar", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
                    .accessibilityIdentifier("haendler.logo.nicht_lesbar")
                Text("haendler.logo.nicht_lesbar.hinweis")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            logoWaehlenSteuerung
            if haendler.logo != nil {
                Button("haendler.logo.entfernen", role: .destructive) { logoEntfernen() }
                    .accessibilityIdentifier("haendler.logo.entfernen.schaltflaeche")
            }
        } header: {
            Text("haendler.logo.titel")
        } footer: {
            Text("haendler.logo.hinweis")
        }
        // Bewusst **keine** Kennung auf dem `Section` selbst: SwiftUI vererbt eine Kennung am
        // Container an alle Kinder und überschreibt dabei deren eigene – die Schaltflächen dieses
        // Abschnitts wären dann nicht mehr einzeln adressierbar (dasselbe Muster wie beim
        // `VStack`-Fallstrick in `docs/architecture/projektstruktur.md`).
    }

    /// Die Bildquelle. Im regulären Betrieb ausschließlich `PhotosPicker` – dieser läuft außerhalb
    /// des App-Prozesses, weshalb die App **kein** `NSPhotoLibraryUsageDescription` und keinen
    /// `PHPhotoLibrary`-Berechtigungsdialog benötigt (E-6). Ein direkter `PHPhotoLibrary`-Zugriff
    /// wird ausdrücklich nicht implementiert.
    @ViewBuilder
    private var logoWaehlenSteuerung: some View {
        let titel: LocalizedStringKey = haendler.logo == nil ? "haendler.logo.waehlen" : "haendler.logo.neu_waehlen"
        if let pfad = testbildPfad {
            Button(titel) { testbildLaden(pfad: pfad) }
                .accessibilityIdentifier("haendler.logo.waehlen.schaltflaeche")
        } else {
            // Bewusst **ohne** `photoLibrary:`-Parameter: Nur diese Form läuft außerhalb des
            // App-Prozesses und kommt ohne `NSPhotoLibraryUsageDescription` und ohne
            // Berechtigungsdialog aus (E-6). Die `photoLibrary: .shared()`-Variante würde genau den
            // Dialog auslösen, den der Nicht-Scope ausschließt.
            PhotosPicker(selection: $gewaehltesFoto, matching: .images) {
                Text(titel)
            }
            .accessibilityIdentifier("haendler.logo.waehlen.schaltflaeche")
            .onChange(of: gewaehltesFoto) {
                Task { await fotoLaden() }
            }
        }
    }

    /// Testhook für den nicht zuverlässig automatisierbaren Systemdialog (analog
    /// `UI_TESTS_IMPORT_DATEI_PFAD`): Nur gemeinsam mit dem isolierten UI-Test-Speicher wirksam und
    /// nur als **Ersatz der Bildquelle**. Zuschnittsberechnung, Aufbereitung und Logo-Speicher
    /// laufen unverändert echt – der Hook täuscht keine Berechtigung vor und umgeht keine Prüfung.
    private var testbildPfad: String? {
        guard ProcessInfo.processInfo.environment["UI_TESTS_IN_MEMORY_SPEICHER"] == "1" else { return nil }
        return ProcessInfo.processInfo.environment["UI_TESTS_LOGO_TESTBILD"]
    }

    private func testbildLaden(pfad: String) {
        do {
            let rohdaten = try Data(contentsOf: URL(fileURLWithPath: pfad))
            zuschnittQuelle = ZuschnittQuelle(bild: try HaendlerLogoAufbereiter.bildLaden(rohdaten))
        } catch {
            fehlermeldung = error.localizedDescription
        }
    }

    private func fotoLaden() async {
        guard let gewaehltesFoto else { return }
        do {
            guard let rohdaten = try await gewaehltesFoto.loadTransferable(type: Data.self) else {
                throw LogoAufbereitungsFehler.bildNichtLesbar
            }
            zuschnittQuelle = ZuschnittQuelle(bild: try HaendlerLogoAufbereiter.bildLaden(rohdaten))
        } catch {
            fehlermeldung = error.localizedDescription
        }
        // Zurücksetzen, damit dasselbe Foto erneut gewählt werden kann; die Rohdaten selbst werden
        // nirgends abgelegt (E-5).
        self.gewaehltesFoto = nil
    }

    private func logoBefundErmitteln() async {
        guard let deskriptor = haendler.logo else {
            logoBefund = nil
            return
        }
        logoBefund = await repositories.haendlerLogos.befund(
            haendlerID: haendler.metadaten.id, deskriptor: deskriptor)
    }

    /// Schreibt die zugeschnittenen Bytes und danach den Deskriptor. Liefert bei Erfolg `nil`.
    private func logoUebernehmen(_ daten: Data) async -> String? {
        wirdLogoVerarbeitet = true
        defer { wirdLogoVerarbeitet = false }

        let logoSpeicher = repositories.haendlerLogos
        let haendlerID = haendler.metadaten.id
        // Die Bytes eines bestehenden, gültigen Logos vor dem Ersetzen sichern – sie sind der
        // Rückweg, falls das anschließende Speichern des Deskriptors fehlschlägt. Höchstens 256 KB
        // (E-5), also unbedenklich im Arbeitsspeicher.
        let vorherigeDaten: Data? = await {
            guard let vorheriger = haendler.logo else { return nil }
            return try? await logoSpeicher.lesen(haendlerID: haendlerID, deskriptor: vorheriger)
        }()

        do {
            let deskriptor = try await logoSpeicher.schreiben(
                haendlerID: haendlerID,
                daten: daten,
                kantenlaenge: HaendlerLogo.standardKantenlaenge
            )
            // I-4: Ein Logo schließt ein Systemsymbol aus. Das Symbol wird hier bewusst und sichtbar
            // gelöscht, statt den Domänen-Initialisierer werfen zu lassen.
            let aktualisiert = try Haendler(
                metadaten: haendler.metadaten,
                anzeigename: haendler.anzeigename,
                standardKategorieID: haendler.standardKategorieID,
                symbol: nil,
                logo: deskriptor,
                archiviert: haendler.archiviert
            )
            haendler = try await repositories.haendler.speichern(aktualisiert, heute: uhr.heute())
            await logoBefundErmitteln()
            await onAenderung()
            return nil
        } catch {
            await vorherigenLogozustandWiederherstellen(vorherigeDaten: vorherigeDaten, haendlerID: haendlerID)
            return error.localizedDescription
        }
    }

    /// Stellt nach einem fehlgeschlagenen Deskriptor-Schreibvorgang den vorherigen Dateizustand her:
    /// die alten Bytes zurückschreiben, oder – wenn es zuvor kein Logo gab – die soeben geschriebene
    /// Datei wieder entfernen (Matrix Abschnitt 6).
    private func vorherigenLogozustandWiederherstellen(vorherigeDaten: Data?, haendlerID: UUID) async {
        let logoSpeicher = repositories.haendlerLogos
        if let vorherigeDaten, let vorheriger = haendler.logo {
            _ = try? await logoSpeicher.schreiben(
                haendlerID: haendlerID,
                daten: vorherigeDaten,
                kantenlaenge: vorheriger.kantenlaenge
            )
        } else if haendler.logo == nil {
            try? await logoSpeicher.entfernen(haendlerID: haendlerID)
        }
        await logoBefundErmitteln()
    }

    private func logoEntfernen() {
        Task {
            wirdLogoVerarbeitet = true
            defer { wirdLogoVerarbeitet = false }
            do {
                let ohneLogo = try Haendler(
                    metadaten: haendler.metadaten,
                    anzeigename: haendler.anzeigename,
                    standardKategorieID: haendler.standardKategorieID,
                    symbol: nil,
                    logo: nil,
                    archiviert: haendler.archiviert
                )
                haendler = try await repositories.haendler.speichern(ohneLogo, heute: uhr.heute())
                logoBefund = nil
                try await repositories.haendlerLogos.entfernen(haendlerID: haendler.metadaten.id)
                await onAenderung()
            } catch {
                fehlermeldung = error.localizedDescription
                await onAenderung()
            }
        }
    }

    // MARK: - Stammdaten

    private func kategorienLaden() async {
        do {
            nichtArchivierteKategorien = try await repositories.kategorien.alle(einschliesslichArchivierter: false)
            standardKategorieName = nichtArchivierteKategorien.first {
                $0.metadaten.id == haendler.standardKategorieID
            }?.name
        } catch {
            fehlermeldung = error.localizedDescription
        }
    }

    private func bearbeiten(name: String, symbol: String?, standardKategorieID: UUID?) async -> String? {
        let heute = uhr.heute()
        do {
            let aktualisiert = try Haendler(
                metadaten: haendler.metadaten,
                anzeigename: name,
                standardKategorieID: standardKategorieID,
                symbol: symbol,
                // Logo bleibt unverändert mitgeführt: Ein gewöhnliches Bearbeiten von Name oder
                // Standardkategorie darf weder Deskriptor noch Datei anfassen. Der ausdrückliche
                // Entfernungspfad steht im Logo-Abschnitt dieser Ansicht.
                logo: haendler.logo,
                archiviert: haendler.archiviert
            )
            haendler = try await repositories.haendler.speichern(aktualisiert, heute: heute)
            await kategorienLaden()
            await onAenderung()
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    private func archivierungUmschalten() {
        Task {
            let heute = uhr.heute()
            do {
                let aktualisiert = haendler.archiviert ? haendler.entarchivieren() : haendler.archivieren()
                haendler = try await repositories.haendler.speichern(aktualisiert, heute: heute)
                await onAenderung()
            } catch {
                fehlermeldung = error.localizedDescription
            }
        }
    }
}

/// Hüllentyp, damit das Zuschnitts-Sheet über `sheet(item:)` an ein `UIImage` gebunden werden kann –
/// `UIImage` ist nicht `Identifiable`.
private struct ZuschnittQuelle: Identifiable {
    let id = UUID()
    let bild: UIImage
}
