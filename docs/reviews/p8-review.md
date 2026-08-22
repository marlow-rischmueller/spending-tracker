# Opus-Review: P8 – Wiederkehrende UI

Pflicht-Review nach `CLAUDE.md` §8 (Regelverwaltungs-Oberfläche über sämtliche F-11–F-16-Vorgänge,
Persistenz/Datenintegrität von Pause/Kündigung/Ausnahme, sowie die strukturelle Schließung von vier
P7-Restpunkten – riskantes, schwer reversibles Paket). Vom Hauptagenten dokumentiert; Opus selbst legt
keine Dateien an und schreibt keinen Produktivcode.

## Auftrag und geprüfter Stand

**Auftrag:** Unabhängige, rein lesende Prüfung der vollständigen P8-Implementierung gegen
`docs/reviews/p8-akzeptanzmatrix.md`: Regelübersicht/-anlage, Inhalts-/Rhythmusänderung,
Einzelausnahme, Überspringen, Pause/Fortsetzen, Kündigung (F-11 bis F-16 vollständig über die
Oberfläche erreichbar), sowie die auf ausdrücklichen Benutzerauftrag in P8 vorgezogene strukturelle
Schließung von vier P7-Restpunkten (Snapshot-Fall bei Regeländerung über das Kettenspitzen-Modell,
strukturelle Nachlauf-Sperre statt `Task.yield()`, serialisiertes Laden der Ausgabenliste über
`Ladekoordinator`, Cancellation-Verhalten).

**Geprüfter Stand (Runde 1):** `git diff e2109d0..4e2fa36` – `e2109d0` ist der Stand nach Abschluss des
P7-Nachprüfungs-Runde-4-Endurteils, `4e2fa36` („P8: Regelverwaltungs-Oberfläche vollständig") die
vollständige P8-Erstimplementierung über sechs Commits (`d424d6b` Matrix v1.1, `cda75d9`/`101b309`
P7-Restpunkte und Domänen-Vorarbeit, `79210f0`/`5aec211` Kettenspitzen-Modell und dessen
deterministischer Testnachweis, `68f276b` Doku-Abschluss der P7-Restpunkte, `4e2fa36` die vollständige
UI-Schicht samt `RegelnUITests.swift`). `bash scripts/pruefen.sh` grün, alle neun ursprünglichen
`RegelnUITests` einzeln auf dem Simulator grün.

## Runde 1 — Erstprüfung

**Ergebnis: `REVISION_REQUIRED`**

> Der gewählte Lösungsweg ist richtig — das Kettenspitzen-Modell ist die riskanteste Stelle des Pakets
> und hält meiner eigenständigen Prüfung stand, die Domänenergänzungen sind sauber und gut getestet,
> die Architekturgrenzen sind gewahrt. Die Mängel liegen ausschließlich in der neuen UI-Schicht und in
> der Testabdeckung: B-1 kann die wiederkehrende Erzeugung dauerhaft und ohne UI-Reparaturweg
> zerstören, B-2 macht eine explizite F-13-Anforderung unerreichbar und erlaubt Daten, die die eigene
> Sicherungsprüfung ablehnt, B-3 verletzt Invariante 7, und B-4 erklärt, warum nichts davon
> aufgefallen ist. Kein Grund für `REPLAN_REQUIRED` — alle vier Befunde sind lokal und ohne
> Architekturänderung zu beheben.

Die folgende Auflistung der einzelnen Befunde ist eine vom Hauptagenten erstellte, inhaltsgetreue
Zusammenfassung des vollständigen Reviewer-Berichts (CLAUDE.md §8: „…der Opus' Antworten dafür
zusammenfasst bzw. wörtlich übernimmt"); der obige Absatz ist wörtlich übernommen. Jede Zusammenfassung
wurde vor der Nachbesserung gegen den tatsächlichen Code verifiziert und traf zu.

**Blockierend:**

- **B-1:** `Wiederholungspause.fortgesetzt(ab:)` ist eine nicht-validierende Wither-Methode (nutzt den
  ungeprüften Init) – die Vorbedingung `ab > von` ist dort nur dokumentiert, nicht erzwungen. Die
  UI (`RegelDetailAnsicht`) rief sie ohne eigene Validierung und ohne DatePicker-Untergrenze auf. Eine
  so entstandene ungültige Pause (`bis <= von`) hätte beim nächsten Laden über
  `WiederholungspauseMapping.domaene(_:)` (verwendet den **validierenden** Init) jeden Ladevorgang
  dieser Ansicht, der Übersicht und jeden Erzeugungslauf mit einem Fehler abbrechen lassen – ohne
  Reparaturweg über die Oberfläche.
- **B-2:** Nach einem Kategoriewechsel im Anlage-/Änderungsformular wurden die Unterkategorien nicht
  neu geladen. Damit war F-13 (Unterkategorie wählen) über die UI faktisch unerreichbar, und
  `RegelInhaltAendernAnsicht` konnte eine Vorlage mit einer zur neu gewählten Kategorie nicht
  passenden `unterkategorieID` speichern – ein Zustand, den
  `ReferentielleValidierung.unterkategorieGehoertNichtZurKategorie` an anderer Stelle im Projekt
  bereits als Integritätsverletzung behandelt.
- **B-3:** Fünf `@State`-Datumsfelder in `RegelAnlageAnsicht`/`RegelDetailAnsicht` waren mit `Date()`
  statt einem UTC-Kalendertag vorbelegt; zusammen mit der UTC-Zeitzonenumgebung der zugehörigen
  `DatePicker` konnte das je nach Zeitzone nahe Mitternacht zu einem stillen Tagesversatz führen.
  Zusätzlich war Invariante 7 (Kündigungsdatum darf nicht in der Vergangenheit liegen) nur über die
  `DatePicker`-Untergrenze abgesichert, nicht technisch im Schreibpfad selbst.
- **B-4:** Testabdeckungslücken, die B-1 bis B-3 unentdeckt ließen: kein Test für Vorgang 3 (Inhalt
  ändern); kein Test für den Pausieren-→-Fortsetzen-Ablauf; der Persistenznachweis für Vorgang 5
  (Einzelausnahme) prüfte nur das noch offene Formular, nicht einen erneuten Ladevorgang über die
  Liste; kein Test belegte, dass die Wahl „vergangene Termine nacherzeugen" tatsächlich eine Ausgabe
  erzeugt statt nur die Regel selbst anzulegen.

**Nachrangig:**

- **N-1:** `generationVorSchreibenErmitteln` beschrieb mit seinem Namen den falschen Zeitpunkt (die
  Generation wird nach dem eigenen Schreibvorgang gelesen, nicht davor).
- **N-2:** Der vorbelegte Stichtag in `RegelInhaltAendernAnsicht`/`RegelRhythmusAendernAnsicht` war
  schlicht `heute`, was direkt nach Neuanlage einer Regel unterhalb der Picker-Untergrenze
  `wirksamAb + 1` liegen konnte – der Picker zeigte dann einen irreführenden Wert, „Speichern" blieb
  ohne erkennbaren Grund deaktiviert.
- **N-3:** `VorlagenFelderZustand.betragFehler` wurde nie gesetzt – die zugehörige Fehlerzeile im
  Formular war toter Code.
- **N-4:** Ein sinnloser optionaler Cast (`offeneVersion.vorlage.kategorieID as UUID?`) in
  `RegelDetailAnsicht`.
- **N-5:** Keine Sperre gegen eine zweite offene Pause, während bereits eine offene (auch eine erst
  künftig beginnende) besteht.
- **N-6:** Drei hartkodierte deutsche Fehlertexte (`RegelTerminUeberspringenFehler`,
  `WiederkehrendeAusnahmeFehler`, `VorlagenFelderFehler`) statt Einträgen in `Localizable.xcstrings`.
- **N-7:** `RegelDetailAnsicht` serialisierte ihre mehreren `laden()`-Auslöser nicht, anders als
  `AusgabenListeAnsicht` (vormals Opus-Review-Befund R-2 in P7) – mit mehr Auslösern (vier
  Sheets/Aktionen plus `.task`) sogar wahrscheinlicher betroffen.
- **N-8:** Der Persistenztest für `vorkommnis(ausgabeID:)` verwendete für jedes Vorkommnis eine eigene
  `serieID` statt derselben Serie mit mehreren Vorkommnissen, und keine Negativkontrolle ohne
  `ausgabeID`.

## Vorgenommene Nachbesserung

Alle zwölf Befunde wurden gebündelt in einem Fix-Commit behoben (Commit `b8421fc`, „P8-Nachbesserung:
Opus-Review-Befunde B-1 bis B-4, N-1 bis N-8 gebündelt behoben"), gemäß CLAUDE.md §8:

- **B-1:** `offenePause`-Hilfsvariable ergänzt; `DatePicker`-Untergrenze `offenePause?.von.plus(tage:
  1) ?? heute`; technischer Guard `ab > offenePause.von` in `fortsetzen()` mit Fehlermeldung statt
  stillem Fehlschlag.
- **B-2:** `.onChange(of: zustand.kategorieID)` in `VorlagenFelderAbschnitte` setzt
  `unterkategorieID` zurück und lädt die passenden Unterkategorien neu (Muster wie
  `ErfassungDetailAnsicht`).
- **B-3:** Alle fünf betroffenen `@State`-Felder auf `SystemUhr().heute().alsUTCDatum()` umgestellt;
  zusätzlicher Guard `datum >= heute` in `kuendigen()` als zweite Verteidigungslinie für Invariante 7.
- **B-4:** Vier neue/gestärkte Tests in `RegelnUITests.swift`:
  `testInhaltAendernAendertBetragUndLaesstFaelligkeitsdatenUnveraendert` (Vorgang 3, prüft zusätzlich
  ADR-005 §4.3 – unveränderte erste Vorschau-Fälligkeit), `testPausierenGefolgtVonFortsetzenBleibt
  NachErneutemLadenLadefaehig` (Regressionsschutz für B-1 mit echtem Reload-Nachweis),
  `testEinzelinstanzBearbeitenZeigtWiederkehrendHinweis` um einen Persistenznachweis über die Liste
  (frische Formularinstanz statt offenes Formular) erweitert,
  `testVergangeneTermineNacherzeugenErstelltTatsaechlichAusgabenInDerVergangenheit` (neuer Nachweis
  über die Ausgabenliste). `docs/testing/README.md` entsprechend korrigiert.
- **N-1:** Umbenannt zu `generationNachSchreibenErmitteln` (drei Fundstellen in Sources/Tests, Doku
  konsistent nachgezogen).
- **N-2:** Vorbelegter Stichtag auf `max(heute, offeneVersion.wirksamAb.plus(tage: 1))` geklammert.
- **N-3:** `.onChange(of: zustand.betragEingabe)` verdrahtet `betragFehlerVerzoegertAnzeigen(...)`
  (dasselbe verzögerte Anzeigemuster wie `ErfassungAnsicht`/`ErfassungDetailAnsicht`).
- **N-4:** Cast entfernt.
- **N-5:** Guard `offenePause == nil` vor Anlage einer neuen Pause, mit Fehlermeldung.
- **N-6:** Drei neue Schlüssel in `Localizable.xcstrings` (`regeln.fehler.keine_zustaendige_version`,
  `regeln.fehler.vorkommnis_nicht_gefunden`, `regeln.fehler.kategorie_fehlt`); die drei Fehler-Enums
  nutzen jetzt `String(localized:)`.
- **N-7:** `RegelDetailAnsicht` erhält einen eigenen `Ladekoordinator`; `laden()` liest alle vier
  parallelen Abfragen zuerst in lokale Werte, prüft dann `istAktuell()`, bevor `@State` geschrieben
  wird (auch im Fehlerfall).
- **N-8:** Test nutzt jetzt dieselbe `serieID` für zwei Vorkommnisse mit unterschiedlicher `ausgabeID`
  sowie ein drittes, übersprungenes Vorkommnis ohne `ausgabeID` als Negativkontrolle.

**Verifiziert vor dem Fix-Commit:** `bash scripts/pruefen.sh` (503 Tests, Format/Build/Tests/
Architekturprüfung) grün; `xcrun swift-format lint --strict` auf allen geänderten App-Target-Dateien
sauber; alle zwölf `RegelnUITests` (acht unverändert plus vier neue/gestärkte) einzeln bzw. in kleinen
Gruppen auf dem Simulator grün; die durch N-7/B-3/N-4 mitbetroffenen Regressionssuiten
`AusgabenListeUITests` (4 Tests) und `WiederholungErzeugungAppStartUITests` (1 Test) ebenfalls grün.

## Runde 2 — Gezielte Nachprüfung

**Geprüfter Stand:** `git show b8421fc` (Fix-Commit) plus `git show --stat 7539bec` (nur
`docs/reviews/p8-review.md`/`p8-akzeptanzmatrix.md`, verifiziert doku-only, kein Produktivcode).
Ausdrücklich keine zweite Gesamtprüfung – nur die zwölf nummerierten Befunde aus Runde 1 sowie durch
deren Fix verursachte Regressionen (CLAUDE.md §8).

**Ergebnis: `APPROVED`**

> Alle zwölf Befunde sind tatsächlich behoben, nicht nur oberflächlich: B-1 mit rechnerisch exakt an
> der Wurfbedingung des validierenden Inits liegender Grenze und zwei unabhängigen
> Verteidigungslinien, B-2 und N-3 als saubere Übernahme des projekteigenen Referenzmusters, B-3
> vollständig (grep-verifiziert, kein `Date()` mehr im App-Target), N-7 strukturell identisch zur
> bereits unabhängig getesteten Referenzimplementierung, N-8 jetzt echt trennscharf. Der
> `Localizable.xcstrings`-Eingriff ist rein additiv. Die fünf neuen Punkte NP-1 bis NP-5 sind
> Konventions-, UX-, Doku- und Testhygiene-Mängel; keiner davon gefährdet Daten, Sicherheit oder
> Architektur, und keiner macht eine explizite Anforderung unerreichbar. Sie gehören nach CLAUDE.md §8
> in die Folgearbeit, nicht in einen weiteren Opus-Durchgang.

**Status je Befund** (inhaltsgetreue Zusammenfassung des vollständigen Reviewer-Berichts):

- **B-1 — behoben, technisch exakt.** DatePicker-Untergrenze und Guard `ab > offenePause.von` teilen
  dieselbe `offenePause`-Definition; die Grenze wurde rechnerisch gegen die Wurfbedingung des
  validierenden `Wiederholungspause`-Inits geprüft (`ab > von` ⇔ `bis >= von`, keine Off-by-one). Der
  zweite mögliche Wither-Pfad (`pausieren()`) verwendet ohnehin bereits den validierenden Init.
- **B-2 — behoben.** `.onChange(of: zustand.kategorieID)` identisch zum Referenzmuster in
  `ErfassungDetailAnsicht`; kein Fehlauslösen beim Initialladen.
- **B-3 — behoben.** `grep -rn "= Date()" Ausgaben/` liefert keinen Treffer mehr; zusätzlicher
  `kuendigen()`-Guard korrekt begründet (die `in:`-Bereichsgrenze eines `DatePicker` validiert nur die
  Darstellung, nicht den bereits gesetzten Bindungswert).
- **B-4 — behoben, mit einer benannten Einschränkung.** Drei der vier neuen/erweiterten Tests sind
  nachweislich trennscharf (Rücknahme-Analyse: schlügen bei zurückgenommenem Fix fehl). Der
  Pausieren-→-Fortsetzen-Test belegt Happy Path und echten Reload, kann den B-1-Guard selbst aber
  nicht negativ treffen, weil die Picker-Untergrenze den ungültigen Pfad über die Oberfläche
  unerreichbar macht – das ist eine UI-Testgrenze, kein Mangel des Fixes.
- **N-1 bis N-8 — alle behoben**, jeweils gegen das genannte Referenzmuster bzw. per Grep
  gegengeprüft (Details siehe Reviewer-Bericht, dem Hauptagenten als vollständige Antwort vorliegend).

**Neue, ausdrücklich nicht-blockierende Punkte (NP-1 bis NP-6)** – keiner erfüllt ein
Blockerkriterium nach CLAUDE.md §8 (kein Datenverlust, keine Sicherheitsfrage, kein Architekturbruch,
kein Scope-Bruch, keine unerfüllte explizite Anforderung), daher als Folgearbeit in
`docs/reviews/p8-akzeptanzmatrix.md` §8 vermerkt statt in dieser Paketphase behoben:

- **NP-1:** Der Fix führte drei neue hartkodierte deutsche Fehlertexte in `RegelDetailAnsicht.swift`
  ein (Guards aus B-1/B-3/N-5) – im selben Commit wie die N-6-Bereinigung, widerspricht also der
  gerade erst durchgesetzten Konvention.
- **NP-2:** `fortsetzenAb` wird beim Öffnen des Fortsetzen-Formulars nicht auf die (durch eine erst
  künftig beginnende Pause ggf. verschobene) Untergrenze nachgezogen – derselbe UX-Mangel, den N-2 an
  anderer Stelle behoben hat.
- **NP-3:** `try?` im neuen `.onChange` in `VorlagenFelderAbschnitte.swift` verschluckt einen
  Ladefehler beim Unterkategorien-Nachladen, entgegen dem eigenen Doc-Kommentar wenige Zeilen darunter.
- **NP-4:** `docs/testing/README.md`s Beschreibung des Pausieren-→-Fortsetzen-Tests sollte präzisiert
  werden (Happy Path/Reload statt „Regressionsschutz" für den Guard selbst).
- **NP-5:** `scrolleNachObenBisSichtbar` ist an seiner einzigen Aufrufstelle voraussichtlich ein
  No-op; `isHittable` wäre das treffendere Abbruchkriterium.
- **NP-6 (vorbestehend, nicht fix-induziert):** Eine befristete, `heute` abdeckende Pause lässt
  `WiederholungsSerieStatus.ermitteln` bereits vor diesem Fix `.pausiert` liefern, obwohl
  `offenePause` `nil` ist – „Fortsetzen" führt dann zu einem stillen No-op. Wird genannt, weil der
  B-1-Fix dieselbe Zeile berührt hat, ist aber ausdrücklich nicht Gegenstand dieser Nachprüfung.

Zusätzlich als Testabdeckungs-Restrisiko benannt (kein neuer Befund, sondern eine Beobachtung zur
Reichweite der B-4-Fixes): B-2 (Unterkategorie-Auswahl) hat keinerlei UI-Testabdeckung, B-3
(Zeitzonen-Tagesversatz, Kündigungs-Guard) ist nicht testbelegt, N-3 (verzögerte Betragsfehleranzeige)
ist nicht getestet.

## Endurteil

**`APPROVED`** (nach Runde 1 `REVISION_REQUIRED`, Runde 2 gezielte Nachprüfung `APPROVED`).

P8 ist damit abgeschlossen. Als Folgearbeit eingestuft (kein Blocker, siehe
`docs/reviews/p8-akzeptanzmatrix.md` §8): NP-1 bis NP-6 sowie die fehlende Testabdeckung für B-2/B-3/
N-3.
