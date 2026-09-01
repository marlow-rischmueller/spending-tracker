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
        let januarOption = app.element(mitText: "1")
        XCTAssertTrue(januarOption.waitForExistence(timeout: 2))
        januarOption.tap()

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
}
