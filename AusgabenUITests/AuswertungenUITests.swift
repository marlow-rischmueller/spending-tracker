//
//  AuswertungenUITests.swift
//  AusgabenUITests
//

import XCTest

/// UI-Tests für den Auswertungsbildschirm (F-18, F-19, UC-09): gleiche Gesamtsumme wie die Übersicht
/// für denselben Zeitraum, Kreisdiagramm-Drill-down in eine Unterkategorie-Verteilung, der K11-
/// Vergleichszeitraum sowohl für einen einfachen Monatswechsel als auch über eine Jahresgrenze hinweg,
/// die Ablehnung eines benutzerdefinierten Zeitraums über einem Jahr sowie ein Leerzustand ohne
/// Absturz. Alle Tests prüfen echte Bedienabläufe gegen über die Oberfläche tatsächlich persistierte
/// Ausgaben, nicht nur internen Zustand.
final class AuswertungenUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: - Hilfsfunktionen (bewusst je Testdatei dupliziert, analog bestehender Testdateien)

    @MainActor
    private func erfasseSchnellAusgabe(betrag: String, kategorie: String, in app: XCUIApplication) {
        let betragFeld = app.textFields["erfassung.betrag"]
        XCTAssertTrue(betragFeld.waitForExistence(timeout: 3))
        betragFeld.tap()
        betragFeld.typeText(betrag)
        let kategorieElement = app.element(mitText: kategorie)
        XCTAssertTrue(kategorieElement.waitForExistence(timeout: 2))
        kategorieElement.tap()
        XCTAssertTrue(app.descendants(matching: .any)["erfassung.rueckgaengig.hinweis"].waitForExistence(timeout: 2))
    }

    @MainActor
    private func oeffneUebersicht(_ app: XCUIApplication) {
        let uebersichtTab = app.tabBars.buttons["Übersicht"]
        XCTAssertTrue(uebersichtTab.waitForExistence(timeout: 2))
        uebersichtTab.tap()
    }

    @MainActor
    private func oeffneAusgabenliste(_ app: XCUIApplication) {
        let ausgabenTab = app.tabBars.buttons["Ausgaben"]
        XCTAssertTrue(ausgabenTab.waitForExistence(timeout: 2))
        ausgabenTab.tap()
    }

    @MainActor
    private func oeffneAuswertungen(_ app: XCUIApplication) {
        let auswertungenTab = app.tabBars.buttons["Auswertungen"]
        XCTAssertTrue(auswertungenTab.waitForExistence(timeout: 2))
        auswertungenTab.tap()
    }

    /// Sucht `element`, scrollt bei Bedarf mehrfach nach oben (in der Liste also nach unten) – Ausweich
    /// gegen den dokumentierten Fallstrick „Lists sind lazy" (`docs/testing/README.md`), wenn die genaue
    /// Scrollposition vom Testaufbau abhängt (z. B. eine zweite Kategorie-Zeile mit kleinerer Summe,
    /// die je nach Bildschirmgröße erst unterhalb des sichtbaren Bereichs liegt).
    @MainActor
    @discardableResult
    private func scrolleBisSichtbar(_ element: XCUIElement, in app: XCUIApplication, maxVersuche: Int = 4) -> Bool {
        for _ in 0..<maxVersuche {
            if element.waitForExistence(timeout: 1) { return true }
            app.swipeUp()
        }
        return element.waitForExistence(timeout: 1)
    }

    /// Öffnet über die Ausgabenliste das Bearbeiten-Formular der Zeile, deren Beschriftung `betrag`
    /// enthält (eindeutig, solange sich `betrag` von allen übrigen sichtbaren Zeilen unterscheidet).
    @MainActor
    private func oeffneBearbeitenFormular(fuerZeileMit betrag: String, in app: XCUIApplication) {
        let zeile = app.element(dasEnthaelt: betrag)
        XCTAssertTrue(zeile.waitForExistence(timeout: 3))
        zeile.tap()
        XCTAssertTrue(app.textFields["erfassung.detail.betrag"].waitForExistence(timeout: 3))
    }

    /// Verschiebt das Datum der aktuell geöffneten Ausgabe um `anzahlMonate` Monate zurück, auf Tag
    /// 15 – unabhängig vom tatsächlichen Ausführungstag immer innerhalb des gültigen Bereichs
    /// (`...heute`). `waehleTag15DesVormonats` ist der Sonderfall `anzahlMonate == 1`.
    @MainActor
    private func waehleTag15VorMonaten(_ anzahlMonate: Int, in app: XCUIApplication) {
        let datumsauswahl = app.buttons["Datumsauswahl"].firstMatch
        XCTAssertTrue(datumsauswahl.waitForExistence(timeout: 2))
        datumsauswahl.tap()

        for _ in 0..<anzahlMonate {
            let vorherigerMonat = app.buttons["DatePicker.PreviousMonth"]
            XCTAssertTrue(vorherigerMonat.waitForExistence(timeout: 2))
            vorherigerMonat.tap()
        }

        let tag15 = app.staticTexts["15"]
        XCTAssertTrue(tag15.waitForExistence(timeout: 2))
        tag15.tap()

        let schliessen = app.buttons["PopoverDismissRegion"]
        XCTAssertTrue(schliessen.waitForExistence(timeout: 2))
        schliessen.tap()
    }

    @MainActor
    private func waehleTag15DesVormonats(in app: XCUIApplication) {
        waehleTag15VorMonaten(1, in: app)
    }

    @MainActor
    private func setzeUnterkategorie(_ name: String, in app: XCUIApplication) {
        let unterkategoriePicker = app.descendants(matching: .any)["erfassung.detail.unterkategorie"]
        XCTAssertTrue(unterkategoriePicker.waitForExistence(timeout: 2))
        unterkategoriePicker.tap()
        let option = app.element(mitText: name)
        XCTAssertTrue(option.waitForExistence(timeout: 2))
        option.tap()
    }

    @MainActor
    private func speichern(in app: XCUIApplication) {
        let speichern = app.buttons["erfassung.detail.speichern"]
        XCTAssertTrue(speichern.waitForExistence(timeout: 2))
        speichern.tap()
    }

    /// Legt über die Stammdatenverwaltung eine Unterkategorie unter der gegebenen Hauptkategorie an
    /// und kehrt zur Verwaltungsliste zurück (identisches Muster wie `AusgabenListeFilterUITests`).
    @MainActor
    private func legeUnterkategorieAn(
        _ unterkategorieName: String, unter kategorieName: String, in app: XCUIApplication
    ) {
        let verwaltungTab = app.tabBars.buttons["Verwaltung"]
        XCTAssertTrue(verwaltungTab.waitForExistence(timeout: 3))
        verwaltungTab.tap()
        XCTAssertTrue(app.descendants(matching: .any)["verwaltung.liste"].waitForExistence(timeout: 3))

        app.element(mitText: kategorieName).tap()
        XCTAssertTrue(app.descendants(matching: .any)["kategorie.detail"].waitForExistence(timeout: 3))

        app.buttons["verwaltung.unterkategorie.neu.schaltflaeche"].tap()
        let nameFeld = app.textFields["stammdaten.formular.name"]
        XCTAssertTrue(nameFeld.waitForExistence(timeout: 2))
        nameFeld.tap()
        nameFeld.typeText(unterkategorieName)
        app.buttons["stammdaten.formular.speichern"].tap()

        XCTAssertTrue(app.element(mitText: unterkategorieName).waitForExistence(timeout: 3))

        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.descendants(matching: .any)["verwaltung.liste"].waitForExistence(timeout: 3))
    }

    // MARK: - UC-09: gleiche Gesamtsumme wie die Übersicht

    /// Übersicht (fest aktueller Monat) und Auswertungen (Standardfilter ebenfalls aktueller Monat)
    /// müssen für dieselben Testdaten dieselbe Gesamtsumme zeigen – beide leiten ihren `AusgabenFilter`
    /// aus einem eigenen, aber strukturell gleichwertigen `AuswertungsFilterkontext` ab.
    @MainActor
    func testAuswertungenZeigenGleicheGesamtsummeWieUebersichtFuerDenselbenZeitraum() throws {
        let app = starteAppNachEinrichtung()

        erfasseSchnellAusgabe(betrag: "12,34", kategorie: "Lebensmittel", in: app)
        erfasseSchnellAusgabe(betrag: "56,78", kategorie: "Wohnen", in: app)

        oeffneUebersicht(app)
        let uebersichtGesamtsumme = app.descendants(matching: .any)["uebersicht.gesamtausgaben"]
        XCTAssertTrue(uebersichtGesamtsumme.waitForExistence(timeout: 3))
        XCTAssertTrue(uebersichtGesamtsumme.label.contains("69,12"))

        oeffneAuswertungen(app)
        let auswertungenGesamtsumme = app.descendants(matching: .any)["auswertungen.gesamtsumme"]
        XCTAssertTrue(auswertungenGesamtsumme.waitForExistence(timeout: 3))
        XCTAssertTrue(
            auswertungenGesamtsumme.label.contains("69,12"),
            "Auswertungen müssen für denselben Zeitraum dieselbe Gesamtsumme wie die Übersicht zeigen (UC-09), tatsächlich: \(auswertungenGesamtsumme.label)"
        )
    }

    // MARK: - Kreisdiagramm-Drill-down

    /// Eine Ausgabe mit gesetzter Unterkategorie „Supermarkt“ unter „Lebensmittel“: Ein Tap auf die
    /// Kategorie-Zeile „Lebensmittel“ zeigt die Unterkategorie-Verteilung mit „Supermarkt“ und einen
    /// Rücksprung – strukturell über `AuswertungsFilterkontext.mitKategorie(...)` (Entscheidung 15).
    @MainActor
    func testKreisdiagrammDrillDownZeigtUnterkategorienDerGewaehltenHauptkategorie() throws {
        let app = starteAppNachEinrichtung()
        legeUnterkategorieAn("Supermarkt", unter: "Lebensmittel", in: app)

        // `legeUnterkategorieAn` verlässt die Verwaltung nicht wieder – zurück zur Erfassung, bevor
        // die Schnellerfassung genutzt wird.
        let erfassungTabNachAnlage = app.tabBars.buttons["Erfassung"]
        XCTAssertTrue(erfassungTabNachAnlage.waitForExistence(timeout: 2))
        erfassungTabNachAnlage.tap()

        erfasseSchnellAusgabe(betrag: "20,00", kategorie: "Lebensmittel", in: app)
        oeffneAusgabenliste(app)
        oeffneBearbeitenFormular(fuerZeileMit: "20,00", in: app)
        setzeUnterkategorie("Supermarkt", in: app)
        speichern(in: app)

        oeffneAuswertungen(app)

        // Nur echte Zeilen-Buttons ansprechen (nicht die vom Diagramm selbst generierte Legende, die
        // denselben Kategorienamen als reines Anzeigeelement trägt).
        let kategorieZeile = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "Lebensmittel"))
            .firstMatch
        XCTAssertTrue(kategorieZeile.waitForExistence(timeout: 3))
        kategorieZeile.tap()

        XCTAssertTrue(
            app.descendants(matching: .any)["auswertungen.kategorien.zurueck"].waitForExistence(timeout: 3),
            "Nach dem Drill-down muss ein Rücksprung zu „Alle Kategorien“ sichtbar sein."
        )
        XCTAssertTrue(
            app.element(dasEnthaelt: "Supermarkt").waitForExistence(timeout: 3),
            "Die Unterkategorie-Verteilung der gewählten Hauptkategorie muss „Supermarkt“ zeigen."
        )

        // Rücksprung setzt den Drill-down vollständig zurück.
        app.descendants(matching: .any)["auswertungen.kategorien.zurueck"].tap()
        XCTAssertTrue(
            kategorieZeile.waitForExistence(timeout: 3),
            "Nach dem Rücksprung muss die vollständige Kategorien-Verteilung wieder sichtbar sein."
        )
    }

    // MARK: - Drill-down-Wettlaufsicherheit (Opus-Review-Befund I-13, Runde 2)

    /// `drillDown(in:)` lädt die gültigen Unterkategorien der Zielkategorie asynchron, bevor es den
    /// Filterkontext setzt. Regressionstest: Ein schneller Wechsel von „Lebensmittel" zu „Wohnen" darf
    /// nie mit einem veralteten Ergebnis für „Lebensmittel" enden, unabhängig davon, ob der erste Tap
    /// zum Zeitpunkt des zweiten bereits vollständig verarbeitet ist (Drill-down-Ansicht sichtbar) oder
    /// nicht (noch die ungefilterte Kategorienliste) – beide Fälle werden explizit behandelt, damit der
    /// Test unabhängig von der tatsächlichen Ausführungsgeschwindigkeit deterministisch bleibt.
    @MainActor
    func testSchnellerKategorienwechselZeigtNurZuletztGewaehlteKategorie() throws {
        let app = starteAppNachEinrichtung()
        erfasseSchnellAusgabe(betrag: "70,00", kategorie: "Lebensmittel", in: app)
        erfasseSchnellAusgabe(betrag: "80,00", kategorie: "Wohnen", in: app)
        oeffneAuswertungen(app)

        let lebensmittelZeile = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "Lebensmittel"))
            .firstMatch
        let wohnenZeile = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "Wohnen")).firstMatch
        let zurueckButton = app.descendants(matching: .any)["auswertungen.kategorien.zurueck"]

        // „Lebensmittel" hat die kleinere Summe, steht deshalb nach „Wohnen" in der sortierten
        // Verteilung und liegt je nach Bildschirmgröße außerhalb des initial sichtbaren Bereichs.
        XCTAssertTrue(scrolleBisSichtbar(lebensmittelZeile, in: app))
        lebensmittelZeile.tap()
        if wohnenZeile.waitForExistence(timeout: 1) {
            wohnenZeile.tap()
        } else {
            // Der Drill-down für „Lebensmittel" ist bereits angewendet; das verschiebt den
            // Scrollversatz der `List` (dokumentierter Fallstrick „Lists sind lazy") – zurück, dann
            // erneut zu „Wohnen".
            app.swipeDown()
            app.swipeDown()
            XCTAssertTrue(zurueckButton.waitForExistence(timeout: 3))
            zurueckButton.tap()
            XCTAssertTrue(wohnenZeile.waitForExistence(timeout: 3))
            wohnenZeile.tap()
        }

        app.swipeDown()
        app.swipeDown()
        XCTAssertTrue(zurueckButton.waitForExistence(timeout: 3))
        XCTAssertTrue(
            app.element(dasEnthaelt: "80,00").waitForExistence(timeout: 3),
            "Nach dem Wechsel zu „Wohnen“ muss dessen Ausgabe in der Unterkategorie-Auflistung erscheinen."
        )
        XCTAssertFalse(
            app.element(dasEnthaelt: "70,00").exists,
            "Ein veraltetes Ergebnis für „Lebensmittel“ darf die zuletzt gewählte Kategorie „Wohnen“ nicht überschreiben."
        )
    }

    /// Ein Zeitraumwechsel direkt nach dem Antippen einer Kategorie (ohne auf den Abschluss des
    /// Drill-downs zu warten) muss gewinnen: Der Zeitraum-Picker liegt in einer eigenen, vom
    /// Drill-down-Inhalt unabhängigen Section und bleibt deshalb unabhängig vom
    /// Verarbeitungsfortschritt des Kategorie-Ladevorgangs erreichbar.
    @MainActor
    func testZeitraumwechselDirektNachKategorieTapSetztDrillDownZurueck() throws {
        let app = starteAppNachEinrichtung()
        erfasseSchnellAusgabe(betrag: "90,00", kategorie: "Lebensmittel", in: app)
        oeffneAuswertungen(app)

        let lebensmittelZeile = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "Lebensmittel"))
            .firstMatch
        let zeitraumPicker = app.descendants(matching: .any)["auswertungen.zeitraum"]
        let zurueckButton = app.descendants(matching: .any)["auswertungen.kategorien.zurueck"]

        XCTAssertTrue(lebensmittelZeile.waitForExistence(timeout: 3))
        lebensmittelZeile.tap()
        // Ist der Drill-down zu diesem Zeitpunkt bereits angewendet, hat sich der Scrollversatz der
        // `List` bereits verschoben (dokumentierter Fallstrick „Lists sind lazy") und die
        // Zeitraum-Section liegt kurzzeitig außerhalb des sichtbaren Bereichs.
        if !zeitraumPicker.waitForExistence(timeout: 1) {
            app.swipeDown()
            app.swipeDown()
        }
        XCTAssertTrue(zeitraumPicker.waitForExistence(timeout: 3))
        zeitraumPicker.tap()
        app.element(mitText: "Kalenderjahr").tap()

        XCTAssertTrue(
            zurueckButton.waitForNonExistence(timeout: 3),
            "Nach dem Zeitraumwechsel darf kein Drill-down mehr aktiv sein, auch wenn der zugehörige "
                + "Kategorie-Ladevorgang zum Zeitpunkt des Wechsels noch lief."
        )
    }

    /// Regressionstest zum Rücksprung „alle Kategorien": Der `auswertungen.kategorien.zurueck`-Button
    /// existiert erst, nachdem ein Drill-down tatsächlich angewendet wurde – „vor Abschluss zurück" ist
    /// für die Rücksprung-Aktion selbst UI-strukturell nicht erreichbar. Stattdessen prüft dieser Test
    /// die nächstliegende, tatsächlich erreichbare Variante: Rücksprung, unmittelbar gefolgt von einem
    /// erneuten Drill-down in dieselbe Kategorie, ohne auf die Verarbeitung des Rücksprungs zu warten –
    /// der gemeinsame Koordinator muss auch diese schnelle Abfolge korrekt auflösen.
    @MainActor
    func testRuecksprungGefolgtVonSofortigemErneutenDrillDown() throws {
        let app = starteAppNachEinrichtung()
        erfasseSchnellAusgabe(betrag: "15,00", kategorie: "Lebensmittel", in: app)
        oeffneAuswertungen(app)

        let lebensmittelZeile = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "Lebensmittel"))
            .firstMatch
        let zurueckButton = app.descendants(matching: .any)["auswertungen.kategorien.zurueck"]

        XCTAssertTrue(lebensmittelZeile.waitForExistence(timeout: 3))
        lebensmittelZeile.tap()
        XCTAssertTrue(zurueckButton.waitForExistence(timeout: 3))
        zurueckButton.tap()
        XCTAssertTrue(lebensmittelZeile.waitForExistence(timeout: 3))
        lebensmittelZeile.tap()

        XCTAssertTrue(
            zurueckButton.waitForExistence(timeout: 3),
            "Der erneute Drill-down muss trotz der unmittelbar vorangegangenen Rücksprung-Aktion zuverlässig greifen."
        )
        XCTAssertTrue(
            app.element(dasEnthaelt: "15,00").waitForExistence(timeout: 3),
            "Nach dem erneuten Drill-down muss die Ausgabe wieder in der Unterkategorie-Auflistung erscheinen."
        )
    }

    /// Regressionstest zu Opus-Review-Befund I-5 (P9): Ein Zeitraumwechsel auf „Anderer Monat“ oder
    /// „Benutzerdefiniert“ muss den Kreisdiagramm-Drill-down ebenso zurücksetzen wie die fünf übrigen
    /// Zeitraumarten – vor der Nachbesserung fehlte der Reset genau für diese beiden Fälle, weil der
    /// eigentliche Zeitraumwechsel dort erst im `onUebernehmen`-Callback des jeweiligen Sheets
    /// stattfindet, nicht schon im `Picker`-Setter, der den Reset für die übrigen fünf Fälle auslöst.
    @MainActor
    func testZeitraumwechselAufAnderenMonatUndBenutzerdefiniertSetztDrillDownZurueck() throws {
        let app = starteAppNachEinrichtung()
        legeUnterkategorieAn("Supermarkt", unter: "Lebensmittel", in: app)

        let erfassungTabNachAnlage = app.tabBars.buttons["Erfassung"]
        XCTAssertTrue(erfassungTabNachAnlage.waitForExistence(timeout: 2))
        erfassungTabNachAnlage.tap()
        erfasseSchnellAusgabe(betrag: "20,00", kategorie: "Lebensmittel", in: app)

        oeffneAuswertungen(app)
        let kategorieZeile = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "Lebensmittel"))
            .firstMatch
        let zurueckButton = app.descendants(matching: .any)["auswertungen.kategorien.zurueck"]
        let zeitraumPicker = app.descendants(matching: .any)["auswertungen.zeitraum"]

        // Fall 1: „Anderer Monat“. Der Drill-down-Tap ändert die Höhe der Kategorien-Section spürbar
        // (kleines Kreisdiagramm → größeres Unterkategorien-Diagramm plus Rücksprung-Button); UIKit
        // verschiebt dabei den `List`-Scrollversatz, um die angetippte Zeile optisch an derselben
        // Position zu halten – die oberhalb liegende Zeitraum-Section ist danach nicht mehr sichtbar
        // (dokumentierter Fallstrick „Lists sind lazy", siehe `docs/testing/README.md`; ein bloßer
        // Tab-Wechsel setzt den Scrollversatz nachweislich NICHT zurück). Ein `swipeDown()` scrollt an
        // den Anfang der Liste zurück.
        XCTAssertTrue(kategorieZeile.waitForExistence(timeout: 3))
        kategorieZeile.tap()
        XCTAssertTrue(zurueckButton.waitForExistence(timeout: 3))
        app.swipeDown()
        app.swipeDown()

        XCTAssertTrue(zeitraumPicker.waitForExistence(timeout: 3))
        zeitraumPicker.tap()
        app.element(mitText: "Anderer Monat …").tap()
        let monatPicker = app.descendants(matching: .any)["auswertungen.zeitraum.monat_sheet.monat"]
        XCTAssertTrue(monatPicker.waitForExistence(timeout: 3))
        monatPicker.tap()
        // Der aktuelle Kalendermonat, nicht ein fest gewählter – die erfasste Ausgabe liegt auf
        // „heute" und muss nach der Übernahme weiterhin in der Kategorien-Verteilung erscheinen, sonst
        // ließe sich der Reset unten (`kategorieZeile.waitForExistence`) nicht von einem echten
        // Leerzustand unterscheiden.
        let heuteMonat = Calendar(identifier: .gregorian).component(.month, from: Date())
        app.element(mitText: String(heuteMonat)).tap()
        app.buttons["auswertungen.zeitraum.monat_sheet.uebernehmen"].tap()

        XCTAssertTrue(
            zurueckButton.waitForNonExistence(timeout: 3),
            "Der Wechsel zu „Anderer Monat“ muss den Kreisdiagramm-Drill-down zurücksetzen."
        )
        XCTAssertTrue(
            kategorieZeile.waitForExistence(timeout: 3),
            "Nach dem Reset muss wieder die vollständige Kategorien-Verteilung sichtbar sein."
        )

        // Fall 2: „Benutzerdefiniert“ – erneuter Drill-down, dann Wechsel, mit demselben
        // Scroll-Rücksetzen wie oben.
        XCTAssertTrue(kategorieZeile.waitForExistence(timeout: 3))
        kategorieZeile.tap()
        XCTAssertTrue(zurueckButton.waitForExistence(timeout: 3))
        app.swipeDown()
        app.swipeDown()

        XCTAssertTrue(zeitraumPicker.waitForExistence(timeout: 3))
        zeitraumPicker.tap()
        app.element(mitText: "Benutzerdefiniert …").tap()
        app.buttons["auswertungen.zeitraum.benutzerdefiniert_sheet.uebernehmen"].tap()

        XCTAssertTrue(
            zurueckButton.waitForNonExistence(timeout: 3),
            "Der Wechsel zu „Benutzerdefiniert“ muss den Kreisdiagramm-Drill-down ebenfalls zurücksetzen."
        )
    }

    // MARK: - Erneute Auswahl und Initialisierung der Zeitraum-Sheets (Opus-Review-Befund I-6)

    /// Regressionstest zu Opus-Review-Befund I-6 (P9), Zeitraumart „Anderer Monat": Der Picker muss
    /// sich erneut öffnen lassen, nachdem dieselbe Zeitraumart bereits einmal gewählt wurde, und das
    /// Sheet muss dabei mit dem zuvor übernommenen Monat vorbelegt sein – nicht mit „heute" (am
    /// Simulator verifiziert: Vor der Nachbesserung zeigte das Sheet beim erneuten Öffnen den aktuellen
    /// Kalendermonat statt des zuvor gewählten).
    @MainActor
    func testAndererMonatErneuteAuswahlUndInitialisierungMitBestehendemWert() throws {
        let app = starteAppNachEinrichtung()
        oeffneAuswertungen(app)

        let zeitraumPicker = app.descendants(matching: .any)["auswertungen.zeitraum"]
        XCTAssertTrue(zeitraumPicker.waitForExistence(timeout: 2))
        zeitraumPicker.tap()
        app.element(mitText: "Anderer Monat …").tap()

        let monatPicker = app.descendants(matching: .any)["auswertungen.zeitraum.monat_sheet.monat"]
        XCTAssertTrue(monatPicker.waitForExistence(timeout: 2))
        monatPicker.tap()
        app.element(mitText: "3").tap()
        app.buttons["auswertungen.zeitraum.monat_sheet.uebernehmen"].tap()

        let anzeige = app.descendants(matching: .any)["auswertungen.zeitraum.anzeige"]
        XCTAssertTrue(anzeige.waitForExistence(timeout: 2))
        XCTAssertTrue(anzeige.label.contains("März"), "Anzeige nach erster Übernahme: \(anzeige.label)")

        // Erneute Auswahl derselben Zeitraumart.
        zeitraumPicker.tap()
        let andererMonatErneut = app.element(mitText: "Anderer Monat …")
        XCTAssertTrue(
            andererMonatErneut.waitForExistence(timeout: 2),
            "Der Zeitraum-Picker muss sich auch nach bereits gewählter Zeitraumart erneut öffnen."
        )
        andererMonatErneut.tap()

        let monatPickerErneut = app.descendants(matching: .any)["auswertungen.zeitraum.monat_sheet.monat"]
        XCTAssertTrue(
            monatPickerErneut.waitForExistence(timeout: 3),
            "Das Sheet muss sich bei erneuter Auswahl derselben Zeitraumart erneut öffnen."
        )
        monatPickerErneut.tap()

        let heuteMonat = Calendar(identifier: .gregorian).component(.month, from: Date())
        if heuteMonat != 3 {
            XCTAssertFalse(
                app.element(mitText: String(heuteMonat)).isSelected,
                "Das Sheet darf beim erneuten Öffnen nicht den aktuellen Kalendermonat vorauswählen."
            )
        }
        XCTAssertTrue(
            app.element(mitText: "3").isSelected,
            "Das Sheet muss beim erneuten Öffnen mit dem zuvor übernommenen Monat (3) vorbelegt sein."
        )
    }

    /// Regressionstest zu Opus-Review-Befund I-6 (P9), Zeitraumart „Benutzerdefiniert": Analog zu
    /// „Anderer Monat" muss auch dieses Sheet bei erneuter Auswahl mit dem zuvor übernommenen
    /// Startdatum vorbelegt sein statt mit „heute".
    @MainActor
    func testBenutzerdefiniertErneuteAuswahlUndInitialisierungMitBestehendemWert() throws {
        let app = starteAppNachEinrichtung()
        oeffneAuswertungen(app)

        let zeitraumPicker = app.descendants(matching: .any)["auswertungen.zeitraum"]
        XCTAssertTrue(zeitraumPicker.waitForExistence(timeout: 2))
        zeitraumPicker.tap()
        app.element(mitText: "Benutzerdefiniert …").tap()

        let startKnopf = app.buttons.matching(identifier: "Datumsauswahl").element(boundBy: 0)
        XCTAssertTrue(startKnopf.waitForExistence(timeout: 3))
        startKnopf.tap()
        let vorherigerMonat = app.buttons["DatePicker.PreviousMonth"]
        XCTAssertTrue(vorherigerMonat.waitForExistence(timeout: 2))
        vorherigerMonat.tap()
        let tag15 = app.staticTexts["15"]
        XCTAssertTrue(tag15.waitForExistence(timeout: 2))
        tag15.tap()
        app.buttons["PopoverDismissRegion"].tap()

        app.buttons["auswertungen.zeitraum.benutzerdefiniert_sheet.uebernehmen"].tap()

        let anzeige = app.descendants(matching: .any)["auswertungen.zeitraum.anzeige"]
        XCTAssertTrue(anzeige.waitForExistence(timeout: 2))
        XCTAssertTrue(anzeige.label.contains("15."), "Anzeige nach erster Übernahme: \(anzeige.label)")

        // Erneute Auswahl derselben Zeitraumart.
        zeitraumPicker.tap()
        let benutzerdefiniertErneut = app.element(mitText: "Benutzerdefiniert …")
        XCTAssertTrue(
            benutzerdefiniertErneut.waitForExistence(timeout: 2),
            "Der Zeitraum-Picker muss sich auch nach bereits gewählter Zeitraumart erneut öffnen."
        )
        benutzerdefiniertErneut.tap()

        // Der kompakte `DatePicker`-Knopf trägt das gewählte Datum nicht in seinem
        // Accessibility-Label (nur „Datumsauswahl", unabhängig vom Wert) – deshalb wird die
        // Initialisierung stattdessen über das tatsächlich beobachtbare Verhalten geprüft: Direktes
        // Übernehmen ohne weitere Eingabe muss den zuvor gewählten Tag 15 unverändert erneut anzeigen.
        // Würde das Sheet stattdessen mit „heute" initialisieren, veränderte sich die Anzeige auf das
        // heutige Datum (außer zufällig am 15. eines Monats).
        let startKnopfErneut = app.buttons.matching(identifier: "Datumsauswahl").element(boundBy: 0)
        XCTAssertTrue(
            startKnopfErneut.waitForExistence(timeout: 3),
            "Das Sheet muss sich bei erneuter Auswahl derselben Zeitraumart erneut öffnen."
        )
        app.buttons["auswertungen.zeitraum.benutzerdefiniert_sheet.uebernehmen"].tap()

        XCTAssertTrue(anzeige.waitForExistence(timeout: 2))
        XCTAssertTrue(
            anzeige.label.contains("15."),
            "Das Sheet muss beim erneuten Öffnen mit dem zuvor übernommenen Startdatum (Tag 15) "
                + "vorbelegt sein – nach direktem erneuten Übernehmen ohne Eingabe zeigt die Anzeige "
                + "sonst ein anderes (heutiges) Datum, tatsächlich: \(anzeige.label)"
        )
    }

    // MARK: - Vergleichszeitraum (K11)

    /// Eine Ausgabe im aktuellen Monat (100,00 €) und eine auf den Vormonat verschobene Ausgabe
    /// (50,00 €) ergeben den erwarteten Vergleichswert von +100 % (Standardzeitraum der Auswertungen:
    /// aktueller Monat).
    @MainActor
    func testVergleichszeitraumZeigtKorrektenVorherigenMonat() throws {
        let app = starteAppNachEinrichtung()

        erfasseSchnellAusgabe(betrag: "100,00", kategorie: "Lebensmittel", in: app)
        erfasseSchnellAusgabe(betrag: "50,00", kategorie: "Wohnen", in: app)

        oeffneAusgabenliste(app)
        oeffneBearbeitenFormular(fuerZeileMit: "50,00", in: app)
        waehleTag15DesVormonats(in: app)
        speichern(in: app)

        oeffneAuswertungen(app)

        let vergleich = app.descendants(matching: .any)["auswertungen.vergleich"]
        XCTAssertTrue(vergleich.waitForExistence(timeout: 3))
        XCTAssertTrue(
            vergleich.label.contains("100,0"),
            "100,00 € gegenüber 50,00 € Vorperiode entspricht +100,0 %, tatsächlich: \(vergleich.label)"
        )
        XCTAssertTrue(vergleich.label.contains("+"))
    }

    /// Zeitraum „Anderer Monat“ auf Januar des laufenden Jahres gestellt: Die K11-Vorperiode ist
    /// Dezember des Vorjahres – ein echter Jahreswechsel. Eine Ausgabe in diesem Januar (100,00 €) und
    /// eine im Dezember des Vorjahres (50,00 €) ergeben +100 %. Die Anzahl der „Vorheriger
    /// Monat“-Taps wird unabhängig vom tatsächlichen Ausführungstag aus dem heutigen Monat berechnet
    /// (Testcode, nicht `Sources/` – ADR-006 gilt nur für die Fachlogik selbst).
    @MainActor
    func testVergleichszeitraumBeiJahreswechselIstKorrekt() throws {
        let app = starteAppNachEinrichtung()

        // T-10 (Opus-Review-Befund, P9): Beide Werte sind für jeden möglichen `aktuellerMonat`
        // (1…12) korrekt, auch für den zuvor unausgesprochenen Grenzfall Januar
        // (`aktuellerMonat == 1`): `tapsZuJanuar` wird dann `0` – die Ausgabe bleibt im bereits
        // geöffneten aktuellen Monat (Januar), ohne einen einzigen „Vorheriger Monat“-Tap, was
        // `waehleTag15VorMonaten(0, ...)` bereits unterstützt. `tapsZuDezemberVorjahr` wird dann `1`
        // und trifft exakt Dezember des Vorjahres.
        let aktuellerMonat = Calendar(identifier: .gregorian).component(.month, from: Date())
        let tapsZuJanuar = aktuellerMonat - 1
        let tapsZuDezemberVorjahr = aktuellerMonat

        erfasseSchnellAusgabe(betrag: "100,00", kategorie: "Lebensmittel", in: app)
        oeffneAusgabenliste(app)
        oeffneBearbeitenFormular(fuerZeileMit: "100,00", in: app)
        waehleTag15VorMonaten(tapsZuJanuar, in: app)
        speichern(in: app)

        let erfassungTab = app.tabBars.buttons["Erfassung"]
        XCTAssertTrue(erfassungTab.waitForExistence(timeout: 2))
        erfassungTab.tap()
        erfasseSchnellAusgabe(betrag: "50,00", kategorie: "Wohnen", in: app)
        oeffneAusgabenliste(app)
        oeffneBearbeitenFormular(fuerZeileMit: "50,00", in: app)
        waehleTag15VorMonaten(tapsZuDezemberVorjahr, in: app)
        speichern(in: app)

        oeffneAuswertungen(app)

        let zeitraumPicker = app.descendants(matching: .any)["auswertungen.zeitraum"]
        XCTAssertTrue(zeitraumPicker.waitForExistence(timeout: 2))
        zeitraumPicker.tap()
        let andererMonat = app.element(mitText: "Anderer Monat …")
        XCTAssertTrue(andererMonat.waitForExistence(timeout: 2))
        andererMonat.tap()

        let monatPicker = app.descendants(matching: .any)["auswertungen.zeitraum.monat_sheet.monat"]
        XCTAssertTrue(monatPicker.waitForExistence(timeout: 2))
        monatPicker.tap()
        // T-10 (Opus-Review-Befund, P9): Statt des generischen `element(mitText:)` (matcht den ersten
        // Treffer über *alle* Elementtypen) wird die Eindeutigkeit von „1“ auf dem aktuell sichtbaren
        // Bildschirm hier ausdrücklich geprüft – schlägt dieser Test künftig durch eine mehrdeutige
        // Textselektion fehl (z. B. durch ein SwiftUI-Layout, das „1“ zusätzlich an anderer Stelle
        // zeigt), fällt das laut, statt eine falsche Option lautlos zu treffen.
        let januarKandidaten = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "1"))
        XCTAssertTrue(januarKandidaten.firstMatch.waitForExistence(timeout: 2))
        XCTAssertEqual(
            januarKandidaten.count, 1,
            "Die Beschriftung „1“ (Januar) muss auf diesem Bildschirm eindeutig sein."
        )
        januarKandidaten.firstMatch.tap()

        let uebernehmen = app.buttons["auswertungen.zeitraum.monat_sheet.uebernehmen"]
        XCTAssertTrue(uebernehmen.waitForExistence(timeout: 2))
        uebernehmen.tap()

        let vergleich = app.descendants(matching: .any)["auswertungen.vergleich"]
        XCTAssertTrue(vergleich.waitForExistence(timeout: 3))
        XCTAssertTrue(
            vergleich.label.contains("100,0"),
            "Januar (100,00 €) gegenüber Dezember des Vorjahres (50,00 €) entspricht +100,0 %, tatsächlich: \(vergleich.label)"
        )
        XCTAssertTrue(vergleich.label.contains("+"))
    }

    // MARK: - Benutzerdefinierter Zeitraum über einem Jahr

    /// Ein Startdatum 24 Monate vor dem Standard-Enddatum „heute“ liegt garantiert mehr als ein Jahr
    /// zurück, unabhängig vom Ausführungstag. Die Übernahme muss abgelehnt werden (deutsche
    /// Fehlermeldung im Sheet, Invariante 9) statt eine Abfrage auszulösen.
    @MainActor
    func testBenutzerdefinierterZeitraumLehntMehrAlsEinJahrAb() throws {
        let app = starteAppNachEinrichtung()
        oeffneAuswertungen(app)

        let zeitraumPicker = app.descendants(matching: .any)["auswertungen.zeitraum"]
        XCTAssertTrue(zeitraumPicker.waitForExistence(timeout: 2))
        zeitraumPicker.tap()
        let benutzerdefiniert = app.element(mitText: "Benutzerdefiniert …")
        XCTAssertTrue(benutzerdefiniert.waitForExistence(timeout: 2))
        benutzerdefiniert.tap()

        let startKnopf = app.buttons.matching(identifier: "Datumsauswahl").element(boundBy: 0)
        XCTAssertTrue(startKnopf.waitForExistence(timeout: 2))
        startKnopf.tap()

        for _ in 0..<24 {
            let vorherigerMonat = app.buttons["DatePicker.PreviousMonth"]
            XCTAssertTrue(vorherigerMonat.waitForExistence(timeout: 2))
            vorherigerMonat.tap()
        }
        let tag15 = app.staticTexts["15"]
        XCTAssertTrue(tag15.waitForExistence(timeout: 2))
        tag15.tap()
        let schliessen = app.buttons["PopoverDismissRegion"]
        XCTAssertTrue(schliessen.waitForExistence(timeout: 2))
        schliessen.tap()

        let uebernehmen = app.buttons["auswertungen.zeitraum.benutzerdefiniert_sheet.uebernehmen"]
        XCTAssertTrue(uebernehmen.waitForExistence(timeout: 2))
        uebernehmen.tap()

        XCTAssertTrue(
            app.descendants(matching: .any)["auswertungen.zeitraum.benutzerdefiniert_sheet.fehlermeldung"]
                .waitForExistence(timeout: 3),
            "Ein Zeitraum über einem Jahr muss eine deutsche Fehlermeldung zeigen, statt eine Abfrage auszulösen."
        )
        // Das Sheet bleibt offen – kein Zeitraumwechsel wurde übernommen.
        XCTAssertTrue(startKnopf.exists)
    }

    // MARK: - Leerzustand ohne Absturz

    /// Auf einer frisch eingerichteten App ohne jede Ausgabe hat „Letztes Kalenderjahr“ garantiert
    /// keine Treffer. Kennzahlen zeigen 0, Kategorien- und Größte-Ausgaben-Abschnitte zeigen den
    /// erklärten deutschen Leerzustand statt eines Absturzes oder eines unerklärten leeren Bereichs.
    @MainActor
    func testLeererZeitraumZeigtLeerzustandOhneAbsturz() throws {
        let app = starteAppNachEinrichtung()
        oeffneAuswertungen(app)

        let zeitraumPicker = app.descendants(matching: .any)["auswertungen.zeitraum"]
        XCTAssertTrue(zeitraumPicker.waitForExistence(timeout: 2))
        zeitraumPicker.tap()
        let letztesJahr = app.element(mitText: "Letztes Kalenderjahr")
        XCTAssertTrue(letztesJahr.waitForExistence(timeout: 2))
        letztesJahr.tap()

        XCTAssertTrue(
            app.descendants(matching: .any)["auswertungen.kategorien.leer"].waitForExistence(timeout: 3),
            "Ein Zeitraum ohne Treffer muss einen erklärten Leerzustand statt eines leeren Diagrammbereichs zeigen."
        )

        let gesamtsumme = app.descendants(matching: .any)["auswertungen.gesamtsumme"]
        XCTAssertTrue(gesamtsumme.exists)
        XCTAssertTrue(
            gesamtsumme.label.contains("0,00"),
            "Ohne Treffer muss die Gesamtsumme 0 sein, tatsächlich: \(gesamtsumme.label)"
        )

        // „Größte Einzel-Ausgaben“ ist die letzte Section und auf dem Gerätebildschirm ohne Scrollen
        // nicht materialisiert (SwiftUI `List` erzeugt Zeilen außerhalb des sichtbaren Bereichs lazy).
        app.swipeUp()
        XCTAssertTrue(
            app.descendants(matching: .any)["auswertungen.groesste.leer"].waitForExistence(timeout: 3),
            "Auch „Größte Einzel-Ausgaben“ muss ohne Treffer einen erklärten Leerzustand zeigen."
        )

        // Kein Absturz: Die App bleibt reaktionsfähig, die Tab-Leiste ist weiterhin bedienbar.
        XCTAssertTrue(app.tabBars.buttons["Auswertungen"].exists)
    }

    // MARK: - T-41: Händlerverteilung (S-9, E-13, P9.1 Schritt 10)

    /// Legt über das Detailformular („Weitere Details“) eine Ausgabe mit einem per Freitext neu
    /// angelegten Händler an – analog `ErfassungDetailUITests.testHaendlerVorschlagWirdBewusstUebernommen`.
    ///
    /// Wird von `testAuswertungenHaendlerverteilungUmschaltungOhneHaendlerUndWeitere` achtmal in Folge
    /// mit derselben aktiven Kategorie „Sonstiges“ aufgerufen (interner Opus-Diffreview, P9.1 Stopp E,
    /// Nachbesserung B-6, Befund B-7): Ab dem zweiten Durchlauf hat der zuvor per Freitext angelegte
    /// Händler durch B-1 (E-2) bereits eine `standardKategorieID` und erfüllt damit die
    /// Schnellzugriffs-Voraussetzung (I-2) – die Händlerzeile (E-12) erscheint, und ein Tipp direkt auf
    /// „Weitere Details“ bei weiterhin geöffneter Tastatur träfe dieselbe B-6-Platzgrenze, die
    /// `ErfassungUITests`/`ErfassungDetailUITests` bereits über den B-5-Ausstieg umgehen. Dieselbe
    /// Umgehung hier: Die Tastatur schließt zuerst ausdrücklich über „Fertig“, bevor „Weitere Details“
    /// angetippt wird – der reale Bedienweg, keine Abschwächung der Prüfung.
    @MainActor
    private func erfasseMitHaendler(betrag: String, kategorie: String, haendler: String, in app: XCUIApplication) {
        let erfassungTab = app.tabBars.buttons["Erfassung"]
        XCTAssertTrue(erfassungTab.waitForExistence(timeout: 2))
        erfassungTab.tap()

        let betragFeld = app.textFields["erfassung.betrag"]
        XCTAssertTrue(betragFeld.waitForExistence(timeout: 3))
        betragFeld.tap()
        betragFeld.typeText(betrag)

        let tastaturFertig = app.buttons["erfassung.betrag.tastatur_fertig"]
        XCTAssertTrue(
            tastaturFertig.waitForExistence(timeout: 2),
            "Bei fokussiertem Betragsfeld muss der Tastaturausstieg „Fertig“ verfügbar sein (B-5)."
        )
        tastaturFertig.tap()
        app.buttons["erfassung.weitere_details"].tap()
        let kategoriePicker = app.descendants(matching: .any)["erfassung.detail.kategorie"]
        XCTAssertTrue(kategoriePicker.waitForExistence(timeout: 3))
        kategoriePicker.tap()
        app.element(mitText: kategorie).tap()
        let haendlerFeld = app.textFields["erfassung.detail.haendler"]
        XCTAssertTrue(haendlerFeld.waitForExistence(timeout: 2))
        haendlerFeld.tap()
        haendlerFeld.typeText(haendler)
        app.buttons["erfassung.detail.speichern"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["erfassung.rueckgaengig.hinweis"].waitForExistence(timeout: 2))
    }

    /// T-41: Neun unterschiedliche Händler (Top 8 + ein Rest-Posten „Weitere“) und eine Ausgabe ohne
    /// Händler. Prüft sichtbar: Umschaltung „Kategorien | Händler“, „Ohne Händler“ als eigener Posten,
    /// „Weitere“ bei mehr als acht Händlern, identische Gesamtsumme und identischer Zeitraum vor/nach
    /// der Umschaltung. Der Nachweis „keine neue Repository-Abfrage“ ist bereits durch T-28
    /// (`AusgabenTests/AuswertungenLadezustandTests.swift`) erbracht, nicht Gegenstand dieses Tests.
    @MainActor
    func testAuswertungenHaendlerverteilungUmschaltungOhneHaendlerUndWeitere() throws {
        let app = starteAppNachEinrichtung()

        // Acht unterschiedliche Händler + der „Ohne Händler“-Posten ergeben zusammen neun Posten –
        // genau einer mehr als die Top-8-Grenze, damit „Weitere“ tatsächlich erscheinen muss. Die
        // Sortierung ist Summe absteigend (E-13): „Ohne Händler“ erhält bewusst den größten Betrag
        // (50,00), damit es sicher unter den Top 8 bleibt und sichtbar bleibt, statt selbst – wegen
        // eines zu kleinen Betrags – in „Weitere“ zu landen. Der kleinste Betrag (13,00,
        // „Haendleracht“) ist dadurch eindeutig der neunte Posten, der in „Weitere“ zusammengefasst
        // werden muss.
        let haendlerNamen = [
            "Haendlereins", "Haendlerzwei", "Haendlerdrei", "Haendlervier",
            "Haendlerfuenf", "Haendlersechs", "Haendlersieben", "Haendleracht",
        ]
        for (index, name) in haendlerNamen.enumerated() {
            erfasseMitHaendler(betrag: "\(20 - index),00", kategorie: "Sonstiges", haendler: name, in: app)
        }
        // Eine Ausgabe ohne Händler über die Schnellkategorie – größter Betrag, bleibt sicher sichtbar.
        erfasseSchnellAusgabe(betrag: "50,00", kategorie: "Lebensmittel", in: app)

        oeffneAuswertungen(app)

        let gesamtsummeVorUmschaltung = app.descendants(matching: .any)["auswertungen.gesamtsumme"]
        XCTAssertTrue(gesamtsummeVorUmschaltung.waitForExistence(timeout: 3))
        let gesamtsummeText = gesamtsummeVorUmschaltung.label
        let zeitraumTextVorUmschaltung = app.descendants(matching: .any)["auswertungen.zeitraum"].label

        let modusUmschaltung = app.descendants(matching: .any)["auswertungen.verteilung.modus"]
        XCTAssertTrue(modusUmschaltung.waitForExistence(timeout: 3))
        let haendlerSegment = app.buttons["Händler"]
        XCTAssertTrue(haendlerSegment.waitForExistence(timeout: 3), "Das Segment „Händler“ muss antippbar sein.")
        haendlerSegment.tap()

        XCTAssertTrue(
            app.descendants(matching: .any)["auswertungen.haendler.diagramm"].waitForExistence(timeout: 3),
            "Nach der Umschaltung muss das Händler-Diagramm sichtbar sein."
        )
        XCTAssertTrue(
            app.element(dasEnthaelt: "Ohne Händler").waitForExistence(timeout: 3),
            "„Ohne Händler“ muss als eigener Posten sichtbar sein."
        )
        XCTAssertTrue(
            app.element(dasEnthaelt: "Weitere").waitForExistence(timeout: 3),
            "Bei neun Posten (acht Händler + „Ohne Händler“) muss der neunte in „Weitere“ zusammengefasst werden."
        )

        // Fachliche Vervollständigung (Akzeptanzmatrix T-41): Beträge je Zeile, nicht nur die bloße
        // Textexistenz. Jede Zeile der Händlerverteilung ist ein `Cell`, das genau zwei
        // `StaticText`-Kinder enthält – den Namen (kein eigener Identifier, `LabeledContent`s
        // Label-Teil) und den Betrag (Identifier `auswertungen.haendler.zeile`, der Value-Teil; per
        // Accessibility-Hierarchie-Dump ermittelt, `LabeledContent` verschmilzt Label und Value hier
        // nicht zu einem gemeinsamen `label`). `cells.containing(.staticText, identifier:)` bindet
        // jede Prüfung an ihre eigene Zelle, kein appweiter, von der Zeile losgelöster Texttreffer.
        //
        // SwiftUI `List` materialisiert Zeilen lazy (dokumentierter Fallstrick „Lists sind lazy",
        // `docs/testing/README.md`, vgl. `scrolleBisSichtbar` oben): Bei neun Posten plus dem 200pt
        // hohen Kreisdiagramm passen nicht alle Zeilen gleichzeitig auf den Bildschirm. Der Nachweis
        // ermittelt deshalb ausdrücklich nur die an der jeweiligen Scrollposition tatsächlich
        // sichtbaren Zeilen und rollt gezielt weiter, bis alle erwarteten neun Namen erfasst sind –
        // kein Retry auf eine fehlgeschlagene Assertion, sondern das für virtualisierte Listen
        // notwendige Durchblättern, mit fester Obergrenze statt endloser Wiederholung.
        func nameUndBetrag(inZeile zelle: XCUIElement) -> (name: String, betrag: String) {
            let betragText = zelle.staticTexts["auswertungen.haendler.zeile"]
            let nameText = zelle.staticTexts.allElementsBoundByIndex.first {
                $0.identifier != "auswertungen.haendler.zeile"
            }
            return (nameText?.label ?? "", betragText.label)
        }
        func centsAusBetragstext(_ text: String) -> Int? {
            let bereinigt = text.filter { $0.isNumber || $0 == "," }
            let teile = bereinigt.split(separator: ",")
            guard teile.count == 2, let euro = Int(teile[0]), let cent = Int(teile[1]) else { return nil }
            return euro * 100 + cent
        }

        let erwarteteZeilenAnzahl = 9
        var sichtbareZeilenNachName: [String: String] = [:]
        var scrollVersuche = 0
        let maxScrollVersuche = 12
        while sichtbareZeilenNachName.count < erwarteteZeilenAnzahl && scrollVersuche < maxScrollVersuche {
            let zellen = app.cells.containing(.staticText, identifier: "auswertungen.haendler.zeile")
                .allElementsBoundByIndex
            for zelle in zellen {
                let (name, betrag) = nameUndBetrag(inZeile: zelle)
                if !name.isEmpty {
                    sichtbareZeilenNachName[name] = betrag
                }
            }
            if sichtbareZeilenNachName.count >= erwarteteZeilenAnzahl { break }
            app.swipeUp()
            scrollVersuche += 1
        }
        // Scrollversatz zurücksetzen, bevor unten wieder auf das Picker-Segment „Kategorien“ getippt
        // wird – dasselbe dokumentierte Muster wie bei den übrigen Scroll-Stellen in dieser Datei.
        for _ in 0..<scrollVersuche {
            app.swipeDown()
        }

        XCTAssertEqual(
            sichtbareZeilenNachName.count, erwarteteZeilenAnzahl,
            "Bei acht Händlern plus „Ohne Händler“ müssen genau neun Zeilen (Top 8 + „Weitere“) über den gesamten Scrollbereich sichtbar sein, tatsächlich gefunden: \(sichtbareZeilenNachName.keys.sorted())"
        )

        guard let ohneHaendlerBetrag = sichtbareZeilenNachName["Ohne Händler"] else {
            XCTFail("Kein Posten „Ohne Händler“ unter den Händlerverteilungszeilen gefunden.")
            return
        }
        XCTAssertTrue(
            ohneHaendlerBetrag.contains("50,00"),
            "Der Posten „Ohne Händler“ muss 50,00 € zeigen (die einzige Ausgabe ohne Händler), tatsächlich: \(ohneHaendlerBetrag)"
        )

        guard let weitereBetrag = sichtbareZeilenNachName["Weitere"] else {
            XCTFail("Kein Posten „Weitere“ unter den Händlerverteilungszeilen gefunden.")
            return
        }
        XCTAssertTrue(
            weitereBetrag.contains("13,00"),
            "„Weitere“ muss den neunten, kleinsten Posten (13,00 €, „Haendleracht“) zusammenfassen, tatsächlich: \(weitereBetrag)"
        )

        let summeAllerZeilenCent = sichtbareZeilenNachName.values.reduce(0) { summe, betrag in
            summe + (centsAusBetragstext(betrag) ?? 0)
        }
        guard let gesamtsummeCent = centsAusBetragstext(gesamtsummeText) else {
            XCTFail("Konnte die angezeigte Gesamtsumme „\(gesamtsummeText)“ nicht als Betrag lesen.")
            return
        }
        XCTAssertEqual(
            summeAllerZeilenCent, gesamtsummeCent,
            "Die Summe aller sichtbaren Händlerverteilungszeilen (\(summeAllerZeilenCent) Cent) muss exakt der angezeigten Gesamtsumme (\(gesamtsummeCent) Cent) entsprechen."
        )

        XCTAssertEqual(
            app.descendants(matching: .any)["auswertungen.gesamtsumme"].label, gesamtsummeText,
            "Die Gesamtsumme darf sich durch die reine Anzeigeumschaltung nicht ändern."
        )
        XCTAssertEqual(
            app.descendants(matching: .any)["auswertungen.zeitraum"].label, zeitraumTextVorUmschaltung,
            "Der angezeigte Zeitraum darf sich durch die reine Anzeigeumschaltung nicht ändern."
        )

        // Rückschaltung: die Kategorien-Darstellung bleibt unverändert funktional.
        app.buttons["Kategorien"].tap()
        XCTAssertTrue(
            app.descendants(matching: .any)["auswertungen.kategorien.diagramm"].waitForExistence(timeout: 3),
            "Nach der Rückschaltung muss das Kategorien-Diagramm wieder sichtbar sein."
        )
    }
}
