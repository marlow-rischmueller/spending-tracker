# P9.1 Stopp E – Befund-/Nachbesserungsplan (Codex-Gesamtprüfung)

## Auftrag und geprüfter Stand

Die unabhängige Codex-Gesamtprüfung für Stopp E (P9.1, nach Schritt 11 Phase 2, Basis-Commit
`d63d030`) ergab `REVISION_REQUIRED`. Dies ist der gebündelte Erstbefund nach `CLAUDE.md §8`, dem
dieses Dokument als Befund-/Nachbesserungsplan vorausgeht.

**Dokumentierte Abweichung vom vorgesehenen Ablauf:** Dieser Stopp E war ursprünglich als
unabhängiger **Opus**-Review vorgesehen (`CLAUDE.md §8`, `docs/reviews/p9-1-akzeptanzmatrix.md`).
Auf ausdrückliche Anweisung des Benutzers erfolgte stattdessen eine unabhängige Gesamtprüfung durch
Codex, deren Ergebnis hier als Erstbefund übernommen und nach demselben Prozess (gebündelter
Fix-Commit, gezielte Nachprüfung derselben Befunde) behandelt wird. Es handelt sich um eine
einmalige, für diesen Stopp dokumentierte Abweichung – kein Präzedenzfall für künftige Stopps.

## Erstbefund (Codex, Status `REVISION_REQUIRED`)

- **B-1** – `ErfassungDetailAnsicht` setzte bei einem freitextlich neu angelegten Händler keine
  `standardKategorieID`, obwohl E-2 dies verlangt.
- **B-2** – Der T-23/I-9-Rundlauftest deckte keinen Händler mit tatsächlich referenzierter Kategorie
  ab; eine falsch wiederhergestellte Standardkategorie wäre unentdeckt geblieben.
- **B-3** – Die T-45-Restart-Tests (`UpdateFaehigkeitTests`) riefen die seit Schritt 8 produktiv
  verdrahteten Logo-Startpfade (`HaendlerLogoStartpruefung`, `HaendlerLogoBereinigung`) nicht auf und
  verwendeten keine echte Logodatei – die Matrix-Zusicherung „Logodateien und Deskriptoren erhalten
  (I-15)“ war für T-45 nicht durch einen Test gedeckt.
- **B-4** – Händler-/Vorschlagsfeld im Detailformular verschwand am Gerät hinter der Tastatur; die
  bestehende `ScrollViewReader`-Lösung war unzureichend.
- **B-5** – Bei leerem, fokussiertem Betragsfeld in der Schnellerfassung gab es keinen bedienbaren
  Weg, die Tastatur zu schließen, ohne einen Betrag einzugeben.
- **G-8** – Keine weitere VoiceOver-/Dynamic-Type-Arbeit; die bereits dokumentierte, vom Benutzer
  verbindlich zurückgestellte Abweichung bleibt unverändert sichtbar (`p9-1-schritt-11-phase2-protokoll.md`
  Abschnitt 11).

## Nachbesserungsplan (dieses Dokument, vor der Änderung)

1. **B-1**: `ErfassungDetailAnsicht.speichern()` – neu konstruierter `Haendler` erhält
   `standardKategorieID: kategorieID` aus dem Formular. Bestehende Händler bleiben unverändert,
   derselbe atomare `AusgabeErfassung`-Pfad. Test: neuer UI-Test, der den echten
   Konstruktionspfad über die Oberfläche durchläuft (nicht nur einen vorbereiteten Wert ans
   Repository übergibt) und zusätzlich die Schnellzugriffs-Voraussetzung (I-2) prüft.
2. **B-2**: `HaendlerLogoImportPersistenzTests.testVollstaendigerRundlauf` (T-23) um eine echte
   Kategorie und einen Händler mit darauf zeigender `standardKategorieID` erweitern; nach Restore
   Kategorie, Standardkategorie-Zuordnung, Symbol und bitgleiche Logodatei prüfen. Weiterhin über
   echten `SwiftDataSpeicher`, echten `ImportSchreiber`, echtes JSON, echten Dateispeicher.
3. **B-3**: `UpdateFaehigkeitTests` um einen echten, isolierten Logo-Dateispeicher und eine echte
   Logodatei erweitern; `startpfadeAusfuehren` ruft zusätzlich `HaendlerLogoStartpruefung` und
   `HaendlerLogoBereinigung` in der produktiven Reihenfolge auf. Deskriptor und Datei vor/nach jedem
   Neustartzyklus (T-45, T-46) prüfen.
4. **B-4**: Zustands-/layoutgebundener Fix – fester Höhenrahmen der Händler-Vorschlagsliste, solange
   das Feld fokussiert ist, statt einer mit der Trefferzahl mitwachsenden `ForEach`-Zeilenzahl (die
   identifizierte Ursache der Instabilität während aktiver Eingabe). Keine Sleeps/Retries. Ergänzter
   automatisierter Regressionstest ohne Anspruch auf einen Simulator-Nachweis der tatsächlichen
   Sichtbarkeit über der echten Gerätetastatur (R-5).
5. **B-5**: „Fertig“-Taste in der Tastatur-Werkzeugleiste des Betragsfelds der Schnellerfassung
   (`erfassung.betrag.tastatur_fertig`), die ausschließlich den Fokus zurücksetzt. Autofokus (G-3),
   Sperrung der Schnellaktionen bei ungültigem/leerem Betrag und Betragsvalidierung unverändert.
   Neuer UI-Test für den bedienbaren Ausstieg.
6. **G-8**: keine Codeänderung; Abweichung bleibt wie vom Benutzer entschieden dokumentiert.

## Vorgenommene Nachbesserungen

Siehe Diff des gebündelten Fix-Commits. Kurzfassung:

- `Ausgaben/Erfassung/ErfassungDetailAnsicht.swift`: `standardKategorieID` beim neuen Händler (B-1);
  fester Höhenrahmen der Vorschlagsliste bei fokussiertem Händlerfeld (B-4).
- `Ausgaben/Erfassung/ErfassungAnsicht.swift`: „Fertig“-Ausstieg für die Betragstastatur (B-5) – in
  der **Navigationsleiste**, nicht auf der Tastatur; Begründung im Nachtrag unten.
- `Ausgaben/Localizable.xcstrings`: neuer Schlüssel `allgemein.fertig` = „Fertig“.
- `Tests/AusgabenPersistenzTests/HaendlerLogoImportPersistenzTests.swift`: T-23 um Kategorie/
  Standardkategorie erweitert (B-2).
- `Tests/AusgabenPersistenzTests/UpdateFaehigkeitTests.swift`: echte Logodatei, echter P4-Abgleich
  und echte Bereinigung im Restart-Pfad (B-3).
- `AusgabenUITests/ErfassungDetailUITests.swift`: neuer Test zum echten B-1-Konstruktionspfad
  (`testNeuerHaendlerAusDetailformularUebernimmtGewaehlteKategorieAlsStandard`) sowie ein
  Regressionstest zur Formularstabilität bei wechselnder Vorschlagszahl (B-4,
  `testFormularBleibtBeiWechselnderVorschlagszahlBedienbar`).
- `AusgabenUITests/ErfassungUITests.swift`: neuer Test zum bedienbaren Tastatur-Ausstieg bei leerem
  Betrag (B-5, `testTastaturLaesstSichBeiLeeremBetragOhneEingabeUndOhneSpeichernSchliessen`).
- `docs/testing/README.md`: T-23- und T-45/T-46-Beschreibung an die erweiterte Testabdeckung
  angepasst (keine inhaltliche Abschwächung, nur Nachführung an die jetzt tatsächlich geprüften
  Pfade).

## Ergebnis der automatisierten Prüfung

Abschließender Stand nach der gezielten Nachbesserung (Rohlogs unter
`docs/reviews/p9-1-stopp-e-nachtrag-logs/`, K14-isoliert – keine parallelen Simulator-, UI-Test- oder
Buildläufe):

| Lauf | Ergebnis | Rohlog |
|---|---|---|
| `build-for-testing` | TEST BUILD SUCCEEDED | `08-build-for-testing-nach-zweiter-testabfrage.log` |
| `ErfassungUITests.testHaendlerVorschlagMitExaktemNamen…` | bestanden, 40,3 s | `09-gezielte-nachpruefung-exakter-name.log` |
| `ErfassungUITests` + `ErfassungDetailUITests`, nicht parallel | **21/21**, 559,2 s | `10-ui-suiten-erfassung-vollstaendig-grun.log` |
| Betroffene Persistenztests (`swift test --no-parallel`) | **21/21 in 2 Suites** | `12-domain-persistenztests-korrigierter-filter.log` |
| `scripts/pruefen.sh` | alle 7 Schritte erfolgreich | `13-pruefen-sh.log` |

Die K14-Messungen in `pruefen.sh` blieben unauffällig innerhalb ihrer Zielwerte (Auswertungsaggregat
212 ms gegen 250 ms; alle übrigen ≤ 15 ms gegen 100 ms).

## Nachtrag: gezielte Nachbesserung B-4/B-5 (nach Codex-Nachprüfung)

Die erste Codex-Nachprüfung dieser Nachbesserung ergab erneut `REVISION_REQUIRED`: B-1 bis B-3 waren
in Ordnung, aber vier UI-Tests scheiterten reproduzierbar. Die Ursache wurde ausschließlich anhand des
vorhandenen `.xcresult` (Accessibility-Hierarchien der Fehlerzeitpunkte) bestimmt, ohne
Wiederholungsläufe.

### Belegte Ursache

**Der erste Lösungsversuch über eine Tastatur-Werkzeugleiste (`.toolbar(placement: .keyboard)`) war
wirkungslos** – und zwar in genau dem Szenario, das B-5 meldet. Im Fehlerbild des Autofokus-Tests war
die Dezimaltastatur vollständig vorhanden (`Keyboard, {{0,583},{402,233}}` mit allen Tasten), der
Zubehörbereich darüber jedoch leer (`Other, {{0,566},{402,308}}, identifier: 'inputView'` ohne Kinder):
Bei **programmgesteuertem** Fokus aus dem Autofokus-`.task` baut SwiftUI die Leiste gar nicht auf, die
„Fertig“-Taste existierte nicht. Bei tippgesteuertem Fokus wurde dieselbe Leiste dagegen aufgebaut.
Beide erprobten Platzierungen (an `betragsFeld`, am `NavigationStack`) scheiterten identisch – die
Registrierungsstelle war also nicht die Ursache. Das ist keine fehlende Softwaretastatur im Simulator.

**Die drei Sheet-Fehler wurden durch die überlagernde Tastaturleiste bzw. Tastaturfläche verursacht.**
In allen drei Fehler-Hierarchien identisch: `Button 'erfassung.weitere_details'` bei
`{{143.7, 548.7}, {114.7, 20.3}}` – Mittelpunkt y ≈ 558,9 – liegt innerhalb des überlagernden Bandes
`Toolbar, {{0.0, 518.0}, {402.0, 48.0}}`. XCUITest tippt auf den Mittelpunkt; das Ereignis ging an das
Tastaturfenster, `zeigtDetails` wurde nie gesetzt, es entstand kein Sheet mit falschem Zustand. Erst ab
dem zweiten Erfassungszyklus, weil der B-1-Fix (E-2) den neu angelegten Händler zum Schnellzugriff
macht und die Händlerzeile (E-12, ~119 pt) die Schaltfläche von y 512,0 auf 548,7 schiebt.

### Vorgenommene Korrektur

**Der Navigationsleisten-Ausstieg behebt den programmgesteuerten Autofokus-Fall automatisiert
nachweisbar.** `ToolbarItemGroup(placement: .keyboard)` wurde durch ein
`ToolbarItem(placement: .topBarTrailing)` ersetzt, sichtbar solange `betragFokussiert`; gleiche Kennung
`erfassung.betrag.tastatur_fertig`, gleicher Text, setzt weiterhin ausschließlich den Fokus zurück.
Es hängt allein an `betragFokussiert`, wird also unabhängig von der Fokusherkunft aufgebaut, und
überlagert keinen Inhalt. Autofokus (G-3), Eingabe, Betragsvalidierung, die Sperre von „Weitere
Details“ bei ungültigem Betrag und die B-4-Implementierung blieben unverändert.

Testseitig zwei Anpassungen, beide ohne Abschwächung fachlicher Assertions:

1. Die betroffenen Abläufe schließen die Tastatur ausdrücklich über den neuen Ausstieg, bevor sie
   „Weitere Details“ antippen – der reale Bedienweg.
2. Zwei Abfragen (`app.buttons["Aldi Süd"]`, `app.buttons["Rewe"]`) waren seit E-2 nicht mehr
   eindeutig, weil derselbe Händlername zusätzlich als Schnellzugriff hinter dem Sheet erscheint. Sie
   grenzen jetzt strukturell auf `erfassung.detail.haendler.vorschlag` ein und innerhalb dieser über
   das Label – bewusst kein `firstMatch` auf der globalen Label-Abfrage.

### Ursprünglich nicht gelöst: Platzgrenze bei eingeblendeter Tastatur (seither behoben, siehe B-6)

Der Inhalt der Erfassung maß zu diesem Zeitpunkt 515,7 pt, das bei eingeblendeter Tastatur
verbleibende Band 154–566 (412 pt). Sobald die Händlerzeile erschien, lag „Weitere Details“ deshalb
hinter der Tastatur – auch ohne die inzwischen entfernte Tastaturleiste. Das war eine bestehende
Layoutgrenze dieses Bildschirms (seit E-12, durch B-1 nur häufiger sichtbar) und wurde hier
ausdrücklich **nicht** als bestandener oder abschließend gelöster Nachweis dargestellt: Die Tests
umgingen sie über den realen Bedienweg, die Behebung war als Folgearbeit eingeplant. Diese
Folgearbeit wurde als Befund B-6 nachträglich freigegeben und ist im entsprechenden Abschnitt unten
behoben.

### Rohlogs

Alle Läufe dieser Nachbesserung liegen unter `docs/reviews/p9-1-stopp-e-nachtrag-logs/`, **einschließlich
der fehlgeschlagenen**: `02-ui-tests-nach-b5-fix.log` (vier Fehler, Tastaturleisten-Ansatz),
`04-gezielte-nachpruefung-b5-und-sheet.log` (B-5 bestanden, Sheet-Test an mehrdeutiger Abfrage
gescheitert), `07-ui-suiten-erfassung-vollstaendig.log` (20/21, zweite mehrdeutige Abfrage) und
`11-domain-persistenztests.log` (unwirksamer XCTest-Filter auf Swift-Testing-Suiten, 0 Tests
ausgeführt). Sie bleiben unverändert erhalten.

## Befund B-6 (nachträglich freigegeben): Platzgrenze der Schnellerfassung

Auf ausdrückliche Freigabe des Benutzers wurde die oben dokumentierte, bis dahin offene Layoutgrenze
zusätzlich behoben: Ist ein Händler-Schnellzugriff sichtbar und bleibt die Betrags-Tastatur geöffnet,
lag „Weitere Details“ zuvor unter bzw. hinter der Tastatur. Der B-5-Ausstieg ermöglicht zwar das
Schließen der Tastatur, ersetzt aber keine grundsätzlich bedienbare kleine Bildschirmhöhe.

### Korrektur

`ErfassungAnsicht.swift`: Der Inhalt (Betrag, Fehlermeldung, Kategorie-Schnellaktionen,
Händler-Schnellzugriffe, „Weitere Details“) sitzt jetzt in einer `ScrollView` statt in einer nicht
scrollenden `VStack` mit abschließendem `Spacer()`. SwiftUIs eingebaute Tastaturausweichung fügt der
`ScrollView` bei eingeblendeter Tastatur automatisch einen unteren Content-Inset in Tastaturhöhe
hinzu – der sonst verdeckte Rest wird dadurch durch Scrollen erreichbar, ohne eine feste,
gerätespezifische Bildschirmhöhe als Geschäftslogik. `.scrollDismissesKeyboard(.never)` verhindert,
dass dieses Scrollen selbst schon die Tastatur schließt – der B-5-Ausstieg über „Fertig“ bleibt der
bewusste, explizite Weg dafür. Autofokus (G-3), Betragsvalidierung, die Sperre von „Weitere Details“
bei ungültigem Betrag und das sofortige Speichern der Schnellkategorie-/Händler-Schnellzugriffe
blieben unverändert; keine Änderung an fachlicher Validierung oder Repository-Aufrufen.

### Automatisierter Nachweis

Neuer UI-Test `ErfassungUITests.testWeitereDetailsBleibtBeiGeoeffneterTastaturUndSichtbarerHaendlerzeileErreichbar`:
Legt einen Händler mit Standardkategorie an (Schnellzugriffszeile sichtbar), fokussiert das Betragsfeld
über einen echten Tipp und gibt einen gültigen Betrag ein (Tastatur eingeblendet), prüft **vor** dem
Scrollen ausdrücklich `weitereDetails.isHittable == false` (belegt, dass der Test tatsächlich den
gemeldeten Zustand trifft), scrollt anschließend innerhalb der neuen `ScrollView`
(`erfassung.inhalt.scroll`) – ohne zuvor den B-5-Ausstieg zu verwenden und ohne auf ein verdecktes
Element zu tippen –, prüft danach `isHittable == true` **und** dass die Tastatur währenddessen nicht
geschlossen wurde (`erfassung.betrag.tastatur_fertig` weiterhin vorhanden), tippt „Weitere Details“ und
prüft, dass sich das Detailformular mit sichtbarem Kategorie-Picker öffnet. Die bestehenden B-5- und
Wiederöffnungsnachweise bleiben unverändert erhalten.

| Lauf | Ergebnis | Rohlog |
|---|---|---|
| `build-for-testing` | TEST BUILD SUCCEEDED | `14-build-for-testing-b6.log` |
| neuer B-6-Test, isoliert | bestanden, 32,4 s (ein `swipeUp()` genügte) | `15-b6-test-erstlauf.log` |
| B-5-Test, isoliert | weiterhin bestanden, 8,8 s | `16-b5-test-nach-b6-fix.log` |
| Speichern/Rückkehr/Wiederöffnen, isoliert | weiterhin bestanden, 80,2 s | `17-speichern-rueckkehr-wiederoeffnen.log` |
| `ErfassungUITests` + `ErfassungDetailUITests`, nicht parallel | **22/22**, 584,9 s | `18-ui-suiten-erfassung-vollstaendig-b6.log` |
| Betroffene Persistenztests (`swift test --no-parallel`) | **21/21 in 2 Suites**, unverändert | `19-domain-persistenztests-b6.log` |
| `scripts/pruefen.sh` | alle 7 Schritte erfolgreich, 833 Tests in 98 Suiten | `20-pruefen-sh-b6.log` |

K14-Messungen unauffällig innerhalb der Zielwerte: Auswertungsaggregat 210,9 ms gegen 250 ms, übrige
K14-Werte ≤ 15 ms gegen 100 ms bzw. 20 ms.

## Interner Opus-Diffreview (B-1 bis B-6)

Zusätzlich zum bereits abgeschlossenen, unabhängigen Codex-Gesamtreview (Erstbefund B-1 bis B-5, siehe
oben) wurde nach Abschluss der automatisierten Prüfkette für B-1 bis B-6 ein frischer, rein lesender
**interner** Opus-Reviewer beauftragt, der ausschließlich den vollständigen uncommitteten Diff gegen
Akzeptanzmatrix, ADRs und die vorhandenen Rohlogs prüfte. **Dies ist keine Wiederholung oder ein Ersatz
des unabhängigen Codex-Gesamtreviews** – jener bleibt der für Stopp E maßgebliche, dokumentierte
Erstbefund; der interne Opus-Diffreview ist eine zusätzliche, im Rahmen dieses Nachbesserungsauftrags
selbst veranlasste Absicherung vor dem Commit.

**Erstbefund (intern, Opus, Status `REVISION_REQUIRED`):** B-1 bis B-6 wurden inhaltlich als korrekt
umgesetzt bestätigt (E-2-Semantik von B-1, Aussagekraft von T-23/T-45/T-46, B-4-Layout,
B-5-Robustheit gegen den B-6-Umbau, B-6 als kleinste tragfähige Lösung ohne feste Bildschirmhöhe). Ein
blockierender Befund:

- **B-7** – `AuswertungenUITests.erfasseMitHaendler(...)` (T-41) wird achtmal in Folge aufgerufen und
  tippt dabei direkt auf „Weitere Details“, ohne die Tastatur vorher zu schließen. Ab dem zweiten
  Durchlauf hat der zuvor angelegte Händler durch B-1 bereits eine Standardkategorie und erfüllt damit
  die Schnellzugriffs-Voraussetzung (I-2) – die Händlerzeile erscheint, und der direkte Tipp träfe
  dieselbe B-6-Platzgrenze. Diese Suite war seit B-1/B-5/B-6 kein einziges Mal erneut gelaufen.

Zusätzlich acht nachrangige, nicht blockierende Beobachtungen (B-8 bis B-15: unpräzise
Dokumentationsformulierungen zu T-23/den Startpfaden, ein indirekter statt direkter Tastatur-Nachweis
im B-6-Test, eine an die Simulatorgeometrie gebundene B-6-Testvorbedingung, eine leicht zu absolute
Kommentaraussage zu `.scrollDismissesKeyboard(.never)`, der nicht mit Dynamic Type skalierende
B-4-Höhenrahmen, eine fehlende R-5-Hinweisnotiz für B-6, sowie ein vorbestehender, durch dieses Paket
unberührter Lint-Scope-Hinweis zu `scripts/pruefen.sh`). Keiner davon erfüllt ein Blockerkriterium nach
`CLAUDE.md §8` (kein Datenverlust, kein Sicherheitsrisiko, kein Architekturbruch, kein Scope-Bruch,
keine unerfüllte explizite Anforderung) – sie werden unten als Folgearbeit dokumentiert, nicht in
diesem Paket behoben.

### Nachbesserung B-7

`AusgabenUITests/AuswertungenUITests.swift`, `erfasseMitHaendler(...)`: Vor dem Tipp auf „Weitere
Details“ schließt die Methode jetzt zuerst über den B-5-Ausstieg (`erfassung.betrag.tastatur_fertig`)
die Tastatur – dasselbe Muster wie `ErfassungDetailUITests.oeffneWeitereDetails(in:)`. Reiner
Testablaufwechsel, keine fachliche Zusicherung verändert oder abgeschwächt; die Zusicherung, dass der
Ausstieg existiert, kommt neu hinzu.

| Lauf | Ergebnis | Rohlog |
|---|---|---|
| `build-for-testing` | TEST BUILD SUCCEEDED | `21-build-for-testing-b7-fix.log` |
| `testAuswertungenHaendlerverteilungUmschaltungOhneHaendlerUndWeitere`, isoliert | bestanden, 170,9 s | `22-b7-gezielte-nachpruefung.log` |
| `AuswertungenUITests`, vollständig | **13/13**, 634,3 s | `23-auswertungenuitests-vollstaendig.log` |
| `scripts/pruefen.sh` | alle 7 Schritte erfolgreich, 833 Tests in 98 Suiten | `24-pruefen-sh-b7-fix.log` |

K14-Auswertungsaggregat 210,6 ms gegen 250 ms – unverändert gegenüber den vorherigen Läufen.

### Gezielte Nachprüfung (derselbe interne Reviewer, kein neuer Gesamt-Review)

Derselbe Opus-Reviewer prüfte anschließend ausschließlich, ob B-7 korrekt und vollständig (für alle
acht Schleifendurchläufe, nachgezählt anhand der Rohlog-Ereignisse) behoben wurde und ob der Fix selbst
neue Probleme einführt. **Ergebnis: `APPROVED`**, bezogen ausschließlich auf B-7. Der Reviewer bestätigt
zusätzlich, für die verbleibenden `erfassung.weitere_details`-Aufrufstellen im UI-Test-Target
(`HaendlerUITests`, `UebersichtUITests`, `StandardZahlungsquelleUITests`) denselben B-7-Mechanismus auf
Codeebene ausgeschlossen zu haben (jeweils frischer Bestand ohne Standardkategorie zum Tippzeitpunkt,
keine Händlerzeile). Ein einmaliger vollständiger Lauf des gesamten `AusgabenUITests`-Targets bliebe die
billigste Möglichkeit, diese Restanalyse zusätzlich empirisch abzusichern; der Reviewer stuft dies
ausdrücklich als **nicht blockierend** ein. Damit ist der Nachbesserungszyklus nach einem Durchlauf
abgeschlossen (`CLAUDE.md §8`: höchstens eine Wiederholung).

### Folgearbeit aus dem internen Opus-Diffreview (nicht in diesem Paket behoben)

- **B-8**: Die Kommentar-/README-Aussage zur Reihenfolge der App-Start-Pfade in
  `UpdateFaehigkeitTests.swift` überzeichnet die Testtreue – produktiv laufen drei unabhängige,
  nebenläufige Tasks, der Test prüft streng sequenziell und in anderer Quelltextreihenfolge. Nur das
  Logo-Paar (`HaendlerLogoStartpruefung` → `HaendlerLogoBereinigung`) liegt tatsächlich in einem
  gemeinsamen Task und in der belastbaren Reihenfolge. Funktional unkritisch (Startpfade sind
  konstruktionsbedingt reihenfolgeunabhängig), Wortlaut ist zu präzisieren.
- **B-9**: README-Formulierung zu T-23 sollte präzisieren, dass die Kategorie über ID und Namen, nicht
  über alle Metadaten (`sortierung`, `symbol`) verglichen wird.
- **B-10**: Der B-6-Test könnte zusätzlich direkt auf eine sichtbare Softwaretastatur prüfen
  (`app.keyboards.element.exists`), statt nur indirekt über das Vorhandensein des „Fertig“-Knopfs.
- **B-11**: Die B-6-Testvorbedingung (`isHittable == false`) gilt nur für das gepinnte Simulatorziel
  (iPhone 17, Hochformat); auf größeren Geräten/im Querformat wäre sie ggf. nicht mehr gegeben. Sollte
  im Testkommentar festgehalten oder als Vorbedingung abgesichert werden.
- **B-12**: Kommentar in `ErfassungAnsicht.swift` zu `.scrollDismissesKeyboard(.never)` sollte präzisieren,
  dass „Fertig“ der einzige Weg ist, die Tastatur zu schließen, ohne den Erfassungsvorgang zu verlassen
  (nicht der einzige Weg, `betragFokussiert` überhaupt zurückzusetzen).
- **B-13**: Der feste Höhenrahmen `haendlerVorschlaegeHoehe` (B-4) skaliert nicht mit Dynamic Type –
  vereinbar mit dem vom Benutzer verbindlich zurückgestellten G-8, aber am Konstanten-Kommentar bislang
  nicht benannt.
- **B-14**: Für B-6 fehlt eine explizite R-5-Hinweisnotiz im Code (analog zu B-4), obwohl auch dort die
  Simulator-Tastaturhöhe nicht der des echten Geräts entspricht.
- **B-15**: `scripts/pruefen.sh` Schritt 1 (Formatprüfung) lintet ausschließlich `Sources`/`Tests`, nicht
  `Ausgaben/`/`AusgabenUITests/` – vorbestehender Scope-Hinweis, durch dieses Paket nicht verursacht und
  nicht verändert.

## Gerätenachprüfung

B-4, B-5 und B-6 werden am Gerät nachgeprüft, als Update ohne Neuinstallation/-löschung, nach gezielter
Freigabe durch den Benutzer. G-8 wird nicht nachgeprüft (siehe oben). Kein erneuter vollständiger
Gesamt- oder Opus-Review für dieses Paket.

**Die physische Gerätebestätigung für B-4, B-5 und B-6 steht weiterhin aus.** Kein Simulatorlauf kann
sie vollständig ersetzen (R-5: kein reales Tastatur-Layout). Geplanter Ablauf:

- **B-5**: App aus dem Hintergrund frisch öffnen, Betragsfeld leer und autofokussiert. Prüfen, dass
  „Fertig“ oben rechts erscheint, die Tastatur schließt, das Feld leer bleibt, keine Ausgabe entsteht
  und „Weitere Details“ gesperrt bleibt.
- **B-4**: Drei Händler mit gemeinsamem Namensbestandteil anlegen, im Detailformular zeichenweise
  tippen und beobachten, ob Händlerfeld und Vorschlagsliste bei wechselnder Trefferzahl (null bis
  drei) durchgehend oberhalb der Tastatur sichtbar bleiben; anschließend ins Notizfeld wechseln.
- **B-6**: Einen Händler mit Standardkategorie anlegen, in der Schnellerfassung einen Betrag eingeben,
  bei sichtbarer Händlerzeile und weiterhin geöffneter Tastatur zu „Weitere Details“ scrollen und
  prüfen, dass es tatsächlich erreichbar wird und antippbar ist, ohne vorher „Fertig“ zu verwenden.

Diese Nachprüfung ist ausschließlich eine physische Bestätigung der bereits automatisiert nachgewiesenen
Zustandsübergänge, kein neuer Review und keine neue Anforderung.

## Finales Urteil

Automatisierte Implementierung und vollständige lokale Prüfkette für B-1 bis B-6 sind grün; der interne
Opus-Diffreview hat nach einem Nachbesserungszyklus (Befund B-7) `APPROVED` bestätigt. Die
Commit-Voraussetzungen nach `CLAUDE.md §8` sind damit erfüllt. **Die physische Gerätebestätigung für
B-4, B-5 und B-6 bleibt gesondert ausstehend** und wird nicht als am Gerät bestätigt dargestellt – sie
erfolgt separat nach gezielter Freigabe durch den Benutzer und ist keine Voraussetzung für diesen
Commit.
