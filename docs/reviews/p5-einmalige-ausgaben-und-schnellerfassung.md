# Opus-Review: P5 – Einmalige Ausgaben und Schnellerfassung

Pflicht-Review nach `CLAUDE.md` §8 (Persistenzschema-Migration `SchemaV3`, Fachfeld
`Kategorie.istAngeheftet` über alle Schichten, Händler-Zuordnung mit K12-Datenintegritätsbezug –
riskant und schwer reversibel). Vom Hauptagenten dokumentiert; Opus selbst legt keine Dateien an.

## Auftrag

Der Benutzer beauftragte, wie mit fehlendem Pin-Feld für F-04 („angeheftete Favoriten stehen
zuerst") umzugehen sei, mit sieben verbindlichen Ergänzungen zur gewählten Option (`istAngeheftet`
an `Kategorie`, `SchemaV3` mit explizitem Migrationsplan und CloudKit-Auflagen, dauerhafter
`SchemaV2`-Fixture vor der Änderung, Migration von SchemaV1 **und** SchemaV2 mit
Datenwert-Assertions, Anheften/Lösen in der bestehenden Stammdatenverwaltung, keine vorgezogene
Favoriten-/Transaktionsarchitektur, dokumentierte und getestete Tie-Break-Regel für die
Schnellkategorien) – und forderte ausdrücklich, dass der für P5 verpflichtende Opus-Review Migration,
Pinning und Datenintegrität explizit prüft.

## Runde 1 — Erstprüfung

**Auftrag:** Unabhängige, rein lesende Prüfung von P5 („Zwei-Schritt-Erfassung, Details,
Händler-Vorschläge, Validierung, Rückgängig, Bearbeiten") gegen `docs/01_produktspezifikation…md`
(F-02/F-04/F-05/F-09/F-10, UC-01), `docs/02_spezifikations_review…md` (K5, K10, K12, K14) und die
bestehenden Architekturgrenzen (`repository-vertraege.md`, `persistenz-schema.md`,
`systemuebersicht.md`, `projektstruktur.md`), inklusive expliziter Prüfung der sieben Vorgaben aus
dem Benutzerauftrag.

**Geprüfter Stand:** Vollständiger, uncommitteter Arbeitsbaum-Diff gegenüber `4831d5a` (P4-Nachbesserung).

**Ergebnis: `REVISION_REQUIRED`**

> **B-1 – blockierend, empirisch nachgewiesen:** `Geldbetrag.formatiert()` setzt über
> `Decimal.FormatStyle.Currency` (Locale `de_DE`) ein geschütztes Leerzeichen (U+00A0) vor das
> Eurozeichen. `Geldbetrag.auswerten(_:)` akzeptierte davor nur ein reguläres ASCII-Leerzeichen.
> Da `ErfassungDetailAnsicht` das Betragsfeld beim Bearbeiten mit `ausgabe.betrag.formatiert()`
> vorbelegt, war `betragIstGueltig` beim Öffnen einer bestehenden Ausgabe `false` und „Speichern"
> dauerhaft deaktiviert, solange die Person den Betrag nicht vollständig neu eintippte – F-09 war
> damit für sechs der sieben nennbaren Felder (Datum, Kategorie, Unterkategorie, Händler,
> Zahlungsquelle, Notiz) faktisch unbenutzbar. Die bestehenden Bearbeiten-UI-Tests verdeckten den
> Defekt systematisch, weil sie den Betrag vor jeder Prüfung ohnehin neu setzten. Per temporärer,
> wieder entfernter Testprobe empirisch bestätigt.
>
> **B-2 – blockierend, K12-Verletzung:** `ErfassungDetailAnsicht.onChange(of: haendlerText)` nutzte
> ein Flag (`haendlerAuswahlAktiv`), um die durch `haendlerVorschlagWaehlen(_:)` ausgelöste
> Textänderung von echter Tastatureingabe zu unterscheiden. Entspricht der gewählte Vorschlag exakt
> dem bereits getippten Text, ändert sich `haendlerText` nicht, `onChange` feuert nicht, das Flag
> bleibt „scharf" und unterdrückt fälschlich das Zurücksetzen von `ausgewaehlteHaendlerID` bei der
> **nächsten** echten Eingabe. Ergänzt die Person danach Text (z. B. „Rewe" → Vorschlag „Rewe" wählen
> → „ Nord" ergänzen), bleibt die Ausgabe stillschweigend dem alten Händler zugeordnet – direkte
> Verletzung von K12 („Kein Codepfad darf einen bestehenden Händler ohne diese Entscheidung
> zuordnen"). Kein Test auf irgendeiner Ebene deckte den Händler-Pfad der Oberfläche ab.
>
> **Nachrangig, vor dem Commit zu entscheiden:** B-3 (kein Doppeltipp-Schutz bei Schnellkategorien,
> anders als im Detailformular), B-4 (neuer Händler bei fehlgeschlagenem Ausgabe-Speichern nicht
> idempotent gegenüber einem Wiederholungsversuch), B-5 (`DatePicker` mischt UTC-Mitternacht-`Date`
> mit lokaler `Calendar`-Darstellung, Off-by-one in Zeitzonen westlich von UTC), B-6 (kein
> Persistenz-Rundlauftest für `istAngeheftet == true`), B-7 (kein UI-Test, der Anheften mit der
> Schnellkategorien-Reihenfolge verbindet), **B-8 (kein Test für Händler-Vorschläge auf
> Ansichtsebene – weder für das bewusste Übernehmen eines Vorschlags noch für den unter B-2
> beschriebenen Fehlzuordnungspfad; F-05/K12 ist eine ausdrücklich benannte P5-Anforderung und im
> Testkonzept `docs/testing/README.md` zu diesem Zeitpunkt nicht erwähnt)**, B-9 (neuer Querverweis
> auf `systemuebersicht.md` zeigt auf seit P3 unveränderten, mittlerweile irreführenden Inhalt),
> B-10 (`.gitignore` schützt die neuen Fixture-Verzeichnisse nicht vor `-wal`/`-shm`-Begleitdateien),
> B-11 (kosmetisch, fehlender Kommentar zu einer zweiten `SystemUhr()`-Quelle im `init`).
>
> **Bewertung der sieben Benutzervorgaben:** 1 (Feld+Vorgabewert), 2 (SchemaV3+CloudKit-Auflagen), 3
> (beide Fixtures migriert und geprüft), 5 (kein vorgezogener Überbau) und 6 (Tie-Break dokumentiert
> und mit elf Testfällen abgedeckt) als vollständig erfüllt bewertet; 4 (Anheften/Lösen) als
> funktional erfüllt, aber ungetestet (→ B-7); 7 (dieser Review selbst) als durch den Bericht erfüllt.
>
> **Ausdrücklich positiv hervorgehoben:** `Schnellkategorien.auswahl(...)` als sauber, rein,
> deterministisch und mit elf Testfällen vorbildlich abgedeckt; zweistufiger Migrationsplan korrekt
> (`.custom` für V1→V2, begründet `.lightweight` für V2→V3); `SchemaV2`-Fixture forensisch
> (`sqlite3 PRAGMA table_info`) als echter Vor-V3-Stand verifiziert; `istAngeheftet` lückenlos durch
> alle fünf Stellen gezogen, die `Kategorie` mit expliziten Feldern neu konstruieren; Scope-Schnitt
> der Ausgabenliste (keine Suche/Filter, F-20 bewusst P9 vorbehalten) sauber eingehalten und
> begründet; die drei selbst im Zuge der Implementierung gefundenen und behobenen SwiftUI-Probleme
> (Accessibility-Identifier-Überschreibung, `.sheet(isPresented:)`-Race, verdeckte Tastatur) als gut
> gelöst und übertragbar dokumentiert bewertet.

Vollständiger Wortlaut im Session-Transkript des Hauptagenten; obiges ist die vom Hauptagenten
erstellte Zusammenfassung der wesentlichen Befunde.

## Nachbesserung nach Runde 1

- **B-1:** `Geldbetrag.auswerten(_:)` normalisiert U+00A0 und U+202F zu einem regulären Leerzeichen,
  bevor der bestehende Regex-Abgleich läuft – behebt die Ursache in der Domäne, nicht symptomatisch
  in der Ansicht. Neuer Rundlauftest `testRundlaufFormatiertAuswerten`
  (`auswerten(formatiert(x)) == x`) in `GeldbetragTests.swift`. Neuer UI-Test
  `testBearbeitenOhneBetragsaenderungIstMoeglich` in `AusgabenListeUITests.swift` (Betragsfeld bleibt
  unangetastet, „Speichern" muss nutzbar sein).
- **B-2:** `haendlerAuswahlAktiv: Bool` durch `ausgewaehlterHaendlerName: String?` ersetzt;
  `onChange(of: haendlerText)` vergleicht jetzt wertbasiert (`neuerText != ausgewaehlterHaendlerName`)
  statt über ein ereignisreihenfolgeabhängiges Flag. Betrifft den `onChange`-Handler,
  `haendlerVorschlagWaehlen(_:)` und die Vorbelegung in `initialLaden()` (Zuweisungsreihenfolge:
  Name vor Text, robust unabhängig von der tatsächlichen `onChange`-Auswertungsreihenfolge). Neuer
  UI-Test `testHaendlerVorschlagMitExaktemNamenGefolgtVonWeitererEingabeLegtNeuenHaendlerAn` in
  `ErfassungUITests.swift`.
- **B-8:** Derselbe neue Test wie B-2 (`testHaendlerVorschlagMitExaktemNamenGefolgtVonWeitererEingabeLegtNeuenHaendlerAn`)
  schließt zugleich die unter B-8 festgestellte Testlücke auf Ansichtsebene für den
  Fehlzuordnungspfad. Das bewusste, unauffällige Übernehmen eines Vorschlags (ohne anschließende
  Textänderung) blieb zu diesem Zeitpunkt weiterhin ungetestet – siehe Runde 3 unten
  (`testHaendlerVorschlagWirdBewusstUebernommen`).
- **B-3:** `wirdGespeichert`-Flag in `ErfassungAnsicht` ergänzt, sperrt Schnellkategorien-Raster und
  „Weitere Details" während eines laufenden Speichervorgangs, analog zu `ErfassungDetailAnsicht`.
- **B-4:** `ausgewaehlteHaendlerID`/`-Name` werden in `ErfassungDetailAnsicht.speichern()` sofort nach
  erfolgreichem `haendler.speichern(...)` gesetzt; ein Wiederholungsversuch nach einem
  nachfolgenden Fehlschlag legt den Händler nicht erneut an. Restrisiko bei endgültigem Abbruch
  bewusst offen gelassen und in `projektstruktur.md` dokumentiert.
- **B-5:** `.environment(\.timeZone, TimeZone(identifier: "UTC") ?? .gmt)` auf dem `DatePicker`,
  konsistent mit `Kalendertag.alsUTCDatum()` und `Kalendertag+Anzeige.swift`.
- **B-6:** Neuer Test `testIstAngeheftetUeberlebtRundlauf` in
  `KategorieRepositoryPersistenzTests.swift` (`speichern` mit `istAngeheftet: true` → `finden`/`alle`
  → `geloest()` → erneut prüfen).
- **B-7:** Neuer UI-Test `testAnheftenBringtKategorieInDieSchnellkategorienDerErfassung` in
  `VerwaltungUITests.swift` – heftet „Sonstiges" (`sortierung: 8`, liegt bei ungenutztem Bestand
  außerhalb der Top-8-Auswahl) an, wechselt zur Erfassung, prüft sofortiges Erscheinen ohne
  App-Neustart.
- **B-9:** Neuer Abschnitt „Die Rolle der Erfassung und Ausgabenliste (P5)" in
  `systemuebersicht.md`; der P2-Abschnitt trägt zusätzlich eine Klarstellung, dass er den
  historischen P2-Stand beschreibt.
- **B-10:** `.gitignore` um `*.store-wal`/`*.store-shm` ergänzt.
- **B-11:** Erklärender Kommentar zur zweiten `SystemUhr()`-Instanz im `init` von
  `ErfassungDetailAnsicht` ergänzt.

## Runde 2 — Gezielte Nachprüfung

**Ergebnis: `APPROVED`**

> **B-1 bestätigt an der Ursache behoben:** Der Fix sitzt in `Geldbetrag.auswerten`, nicht in der
> Ansicht; der neue Test ist implementierungsunabhängig formuliert (Eigenschaft zwischen zwei
> öffentlichen Funktionen). Geprüft, dass die Normalisierung keine unerwünschte Aufweichung
> einführt (ein NBSP als Tausendertrenner wird weiterhin abgelehnt) und dass alle bestehenden
> Negativtests unverändert grün bleiben. Der neue UI-Test hätte auf dem alten Stand fehlschlagen
> müssen und tut es (per eigener Ausführung bestätigt).
>
> **B-2 bestätigt strukturell behoben:** Alle vier Zustandsübergänge von Hand nachvollzogen (exakter
> Treffer + Folgeeingabe, nicht-exakter Treffer, Bearbeiten-Vorbelegung, Löschen-und-Neutippen). Die
> Zuweisungsreihenfolge (`ausgewaehlterHaendlerName` vor `haendlerText`) macht den Fix robust
> unabhängig von SwiftUIs tatsächlicher `onChange`-Auswertungsreihenfolge – der Kern des ursprünglichen
> Befunds war genau diese Abhängigkeit. Der neue UI-Test prüft die beobachtbare Wirkung (welcher
> Händlername in der Liste erscheint), nicht internen Zustand.
>
> **B-3 bis B-11 angemessen behoben.** B-10 zusätzlich empirisch verifiziert (`-wal`-Datei angelegt,
> `git check-ignore -v` weist die greifende Regel nach); B-7-Prämisse unabhängig verifiziert
> (`StandardKategorien.alle` liefert „Sonstiges" tatsächlich an Index 8). B-5 als korrekt und
> plausibel, aber mangels einer Simulator-Zeitzone westlich von UTC nicht empirisch verifizierbar
> eingestuft – kein Blocker, als offenes Restrisiko dokumentiert.
>
> **Keine neuen Probleme durch die Nachbesserung selbst.** Geprüft und ausgeschlossen: Aufweichung
> des Zahlenformats, hängenbleibendes `wirdGespeichert` auf jedem Fehlerpfad, unerwünschte
> `onChange`-Kaskaden durch die neuen Zuweisungen in `speichern()`, Regression in den 286
> Bestandstests und den 12 Bestands-UI-Tests. Ein kleiner, nicht behebungswürdiger Randfall notiert
> (`ausgewaehlterHaendlerName` trägt den getrimmten Namen, `haendlerText` ggf. nicht – nur nach
> Fehlschlag **und** getipptem Randleerraum erreichbar, Folge höchstens ein zusätzlicher Händler).
>
> **Drei Dokumentationspunkte vor dem Commit verlangt** (kein weiterer Nachbesserungsblocker):
> `docs/testing/README.md` um die fünf neuen Tests und die Erweiterung von `VerwaltungUITests.swift`
> ergänzen; B-4/B-5-Restrisiken in „Bekannte Einschränkungen" aufnehmen; dieser Bericht.
>
> **Verbleibendes Risiko (bewusst in Kauf genommen, unverändert gegenüber Runde 1, um B-5 ergänzt):**
> keine automatisierten Fehlerpfad-Tests in der Ansichtsschicht; Rückgängig ist bei Fehlschlag
> unwiederbringlich verworfen; last-write-wins ohne Konfliktschutz (erst ab P13/CloudKit relevant);
> unsichtbare Papierkorb-Einträge und ein möglicher verwaister Händler bleiben bis P6 unbereinigt;
> keine Leistungsmessung der Nutzungszählung gegen den K14-Referenzbestand; B-5 ist begründet, aber
> nicht empirisch unter einer westlichen Zeitzone belegt.

Vollständiger Wortlaut im Session-Transkript des Hauptagenten; obiges ist die vom Hauptagenten
erstellte Zusammenfassung der wesentlichen Befunde.

## Urteil nach Runde 1/2

**APPROVED.** Beide blockierenden Befunde (B-1, B-2) sind an der Ursache behoben und unabhängig
nachgeprüft, mit implementierungsunabhängigen Regressionstests, die auf dem alten Stand fehlgeschlagen
wären. Alle neun nachrangigen Befunde (B-3 bis B-11) sind angemessen behoben oder – wo nicht
abschließend verifizierbar (B-5) – als bekannte Einschränkung dokumentiert. Die Nachbesserung führt
keine neuen Probleme ein. Vor dem Commit lief `bash scripts/pruefen.sh` erfolgreich (288 Tests in 38
Suiten), ebenso `xcodebuild build` sowie die betroffenen XCUITests (`ErfassungUITests`,
`AusgabenListeUITests`, `VerwaltungUITests` – 15/15) ohne Regression. Commit `ff2b897`.

## Runde 3 — Gezielter Folgeauftrag (P5-Nachbesserung, nach Commit `ff2b897`)

**Auftrag des Benutzers:** Vier gezielte Nachbesserungen an P5, ausdrücklich ohne P6/P7 oder ein
generisches Transaktionssystem zu beginnen:

1. Den getrennten Ablauf „freien Händler speichern, danach Ausgabe speichern" (bis dahin nur
   wiederholungssicher gemacht, siehe B-4 oben) durch eine spezifische P5-Erfassungsoperation über ein
   Domain-Protokoll mit SwiftData-Implementierung ersetzen, die einen neuen Händler und die Ausgabe
   atomar in genau einem `save()` schreibt; bei Fehlern bleiben weder Händler noch Ausgabe noch der
   lokale Zähler verändert. Bestehende Händler-Vorschläge bleiben weiterhin nur nach sichtbarer
   Auswahl zuordenbar (K12).
2. Persistenz-Fehlerinjektionstests für den erfolgreichen Ablauf, einen erzwungenen Fehlschlag ohne
   Teilzustand und eine Wiederholung ohne Doppelhändler.
3. Echte XCUITests für einen vollständigen Bearbeiten-Ablauf (Datum, Unterkategorie, Zahlungsquelle,
   Notiz gemeinsam geändert, über einen belastbaren beobachtbaren Zustand geprüft), das bewusste
   Übernehmen eines Händler-Vorschlags sowie die relevanten ungültigen Betrags-/Datumszustände mit
   deutscher Nutzer-Rückmeldung.
4. Korrektur dieses Berichts (B-8 war im ursprünglichen Befund enthalten, aber beim Zusammenfassen aus
   der Nummerierung gefallen) sowie Dokumentation der neuen Erfassungsoperation in den
   Repository-Verträgen und der Architektur.

**Umsetzung:**

- **`AusgabeErfassung`** (`Sources/AusgabenDomain/Erfassung/AusgabeErfassung.swift`): Protokoll
  `speichern(_:neuerHaendler:heute:) -> Ausgabe`, Vertragsfehler
  `AusgabeErfassungFehler.haendlerIDStimmtNichtUeberein`. SwiftData-Umsetzung in
  `Sources/AusgabenPersistenz/AusgabeErfassung+SwiftDataSpeicher.swift`, nach demselben Muster wie
  `ErsteinrichtungAbschluss` (P4-Nachbesserung): Händler- und Ausgabe-Zeile im selben `ModelContext`
  vorbereiten, dann **ein** `sichernMitRollback()`. Details in
  [`repository-vertraege.md`](../architecture/repository-vertraege.md), „Zweite konkrete Ergänzung:
  AusgabeErfassung", und [`persistenz-schema.md`](../architecture/persistenz-schema.md).
  `ErfassungDetailAnsicht.speichern()` konstruiert einen freitextlich eingetragenen Händler jetzt nur
  noch als Wert (die ID steht über `EntitaetsMetadaten.neuAngelegt(heute:)` bereits vor jeder
  Persistierung fest) und ruft die neue atomare Operation auf; der bisherige separate
  `HaendlerRepository.speichern(...)`-Aufruf sowie die reine Retry-Absicherung aus B-4 entfallen.
- **Tests:** `Tests/AusgabenPersistenzTests/AusgabeErfassungPersistenzTests.swift`, ursprünglich sechs
  Testfälle (erfolgreicher Ablauf inkl. Datenwerte, genau ein `save()`, injizierter Fehlschlag ohne
  Teilzustand – über denselben **und** einen frischen `SwiftDataSpeicher` –, Wiederholung ohne
  Doppelhändler, `speichern` ohne neuen Händler, Vertragsfehler bei inkonsistenter Händler-ID), in der
  Nachbesserung unten um zwei weitere ergänzt.
  `AusgabenUITests/ErfassungDetailUITests.swift`, fünf Testfälle: vollständiger Bearbeiten-Ablauf
  (Datum über den Kalender-Popover, Unterkategorie, Zahlungsquelle, Notiz – verifiziert durch
  erneutes Öffnen desselben Eintrags, da die Liste selbst nur Kategorie/Händler/Betrag/Datum zeigt);
  bewusstes Übernehmen eines Händler-Vorschlags; zwei Tests zur strukturellen Verhinderung
  ungültiger Beträge (Schnellerfassung und Detailformular); ein Test zur strukturellen Verhinderung
  zukünftiger Datumsmonate.
- **Dokumentation:** Dieser Bericht (B-8 ergänzt), `repository-vertraege.md` und `persistenz-schema.md`
  (neue Operation), `docs/testing/README.md` (neue Tests), `projektstruktur.md` (B-4-Eintrag unter
  „Bekannte Einschränkungen" als behoben markiert, neuer P5-Nachbesserung-Runde-2-Absatz unter
  „Nächste Schritte").

**Verifiziert vor der Nachprüfung:** `bash scripts/pruefen.sh` (294 Tests in 39 Suiten), `xcodebuild
build`, `xcodebuild test` für `ErfassungDetailUITests` (5/5) sowie erneut `ErfassungUITests` und
`AusgabenListeUITests` (9/9) nach Umstellung auf die atomare Operation – keine Regression.

### Gezielte Nachprüfung

**Erster Durchgang: `REVISION_REQUIRED`.** Der gezielt beauftragte Opus-Reviewer bestätigte, dass die
Auftragspunkte 1 (Atomarität inkl. K12), 2 (Fehlerinjektionstests) und 4 (Dokumentation) sauber nach dem
`ErsteinrichtungAbschluss`-Muster umgesetzt sind und die Nachbesserung keine neuen Probleme in die
Implementierung einführt. Blockierend war ein Befund zu Auftragspunkt 3:

- **B-12 (blockierend):** `testHaendlerVorschlagWirdBewusstUebernommen` spielte die Übernahme eines
  Händler-Vorschlags durch, prüfte danach aber ausschließlich die beiden Beträge in der Liste – nicht,
  ob der Händler tatsächlich zugeordnet wurde. Ein Test, der die von ihm behauptete Regression nicht
  entdecken kann.
- **B-13 (nachrangig):** `testUngueltigerBetragHaeltSchnellerfassungGesperrt` prüfte die Sperre, ohne
  zu belegen, dass der ungültige Text überhaupt im Betragsfeld angekommen war – das Betragsfeld ist vor
  jeder Eingabe leer, die Sperre wäre also auch ohne jede Eingabe aktiv gewesen.
- **B-14 (bewusste Abweichung vom Auftragswortlaut, dem Benutzer zur Bestätigung vorgelegt):** „Deutsche
  Nutzer-Rückmeldung" für ungültige Beträge/Daten ist nicht als Textmeldung umgesetzt, sondern
  strukturell über deaktivierte, deutschsprachig beschriftete Bedienelemente. Für das Datum (F-02) ist
  das derselbe Mechanismus, der bereits in Runde 1 implementiert und gebilligt wurde (DatePicker-Grenze
  `...heuteDate`). Für den Betrag (F-03) überträgt diese Nachbesserung den Mechanismus erstmals –
  Runde 1 hatte F-03 nicht im Prüfauftrag (dort: F-02/F-04/F-05/F-09/F-10) und traf dazu keine Aussage;
  die Formulierung „dort nicht beanstandet" in einer früheren Fassung dieses Abschnitts war deshalb
  ungenau und ist hier korrigiert. Der Hauptagent hält die Übertragung fachlich für vertretbar (kein
  Alarmdialog für einen Zustand, der strukturell gar nicht erst zum Speicherversuch führen kann), weicht
  damit aber bewusst vom Wortlaut des Benutzerauftrags ab. Diese Entscheidung ist dem Benutzer nach
  Abschluss der Nachbesserung ausdrücklich zur Bestätigung oder zum Veto vorzulegen, nicht nur hier zu
  dokumentieren.
- **B-15 (nachrangig):** Ein Kommentar in `testWiederholungNachFehlerErzeugtKeinenDoppelhaendler`
  behauptete fälschlich, der Test bilde den tatsächlichen UI-Wiederholungspfad nach; seit dieser
  Nachbesserung setzt `ErfassungDetailAnsicht` `ausgewaehlteHaendlerID` aber erst **nach** erfolgreichem
  Speichern, ein UI-Wiederholungsversuch konstruiert also einen neuen `Haendler` mit neuer UUID. Der
  Test selbst bleibt gültig (er prüft die Idempotenz der Operation direkt), nur der Kommentar war
  irreführend.
- **B-16 (nachrangig, Datenintegrität):** Die Zusicherung „`neuerHaendler` ist stets eine Neuanlage"
  war nur vertraglich dokumentiert, nicht strukturell erzwungen. Da `SDHaendler.id` aus CloudKit-Gründen
  bewusst kein `.unique`-Attribut trägt, hätte ein Aufruf mit bereits vergebener Händler-ID
  stillschweigend zwei Zeilen mit identischer ID erzeugt. Über die aktuelle Oberfläche nicht erreichbar,
  aber genau die Art Annahme, die bei einem künftigen Aufrufer (P6-Import/Restore) brechen könnte.
- **B-17 (nachrangig, Testlücke):** Der Zweig „bestehende Ausgabe aktualisieren **und** dabei einen
  neuen Händler anlegen" (der eigentliche F-09-Fall „Händler nachträglich zuordnen") war weder auf
  Persistenz- noch auf UI-Ebene getestet.
- **B-18 (kosmetisch):** Uneinheitliche Bezeichnung – dieser Bericht nennt den Vorgang „Runde 3",
  `projektstruktur.md`/`docs/testing/README.md` „P5-Nachbesserung Runde 2". Beides für sich schlüssig
  (dritte Review-Runde vs. zweite Nachbesserungsrunde), beim Querlesen aber irreführend.

**Vorgenommene Nachbesserungen (Hauptagent, ohne erneute Rückfrage bei B-13/B-15/B-16/B-17/B-18, da
technische Detailkorrekturen im Sinne von §13):**

- B-12 behoben: `testHaendlerVorschlagWirdBewusstUebernommen` prüft jetzt unmittelbar nach der
  Vorschlagsübernahme das vorbelegte Händlerfeld (`"Aldi Süd"`) und das Verschwinden des Vorschlags,
  sowie nach dem Speichern über ein kombiniertes Textprädikat, dass die Zeile mit „7,50" tatsächlich
  den übernommenen Händlernamen zeigt.
- B-13 behoben: Die Schleife prüft jetzt zusätzlich `betragFeld.value == ungueltig`, bevor die Sperre
  ausgewertet wird.
- B-14 dokumentiert (siehe oben), keine Code-Änderung.
- B-15 behoben: Kommentar in `AusgabeErfassungPersistenzTests.swift` korrigiert, erklärt jetzt korrekt,
  dass der Test die Idempotenz der Operation selbst prüft, nicht den UI-Wiederholungspfad.
- B-16 behoben: `AusgabeErfassungFehler.haendlerExistiertBereits` ergänzt; `HaendlerRepository`s
  `zeile(haendlerID:)` von `private` auf intern geändert (wie bereits bei den anderen Hilfsmethoden);
  `AusgabeErfassung+SwiftDataSpeicher.swift` prüft vor jeder Kontextmutation zusätzlich, dass unter der
  ID von `neuerHaendler` noch keine Zeile existiert. Neuer Test
  `testNeuerHaendlerMitBereitsVergebenerIDWirdAbgelehnt`.
- B-17 behoben: Neuer Test
  `testBestehendeAusgabeAktualisierenMitNeuemHaendlerFunktioniertAtomar` – legt eine Ausgabe ohne
  Händlerbezug an, aktualisiert sie danach über `AusgabeErfassung.speichern(...)` mit einem neuen
  Händler und prüft, dass genau eine Ausgabe (neue Revision, keine zweite Zeile) und genau ein neuer
  Händler entstehen.
- B-18 behoben: `projektstruktur.md` und `docs/testing/README.md` verweisen jetzt explizit auf die
  Entsprechung „P5-Nachbesserung Runde 2 = Runde 3 dieses Berichts".

`AusgabeErfassungPersistenzTests.swift` hat damit acht statt sechs Testfälle. Nach den Korrekturen
erneut verifiziert: `bash scripts/pruefen.sh` (296 Tests in 39 Suiten, Formatprüfung, Build,
Architekturprüfung), `xcodebuild build`, `xcodebuild test` für `ErfassungDetailUITests` (5/5) sowie
erneut `ErfassungUITests`/`AusgabenListeUITests` (9/9) – keine Regression.

**Zweiter Durchgang: `APPROVED`.** Ein neu gestarteter, unabhängiger Opus-Reviewer erhielt exakt die
sieben Befunde B-12 bis B-18 sowie die oben beschriebenen Korrekturen und den aktuellen Diff als
Kontext (gezielte Nachprüfung, keine erneute Gesamtprüfung). Ergebnis: Alle sieben Befunde sind
angemessen behoben bzw. – bei B-14 – nachvollziehbar dokumentiert; die Korrekturen führen keine
funktionalen Regressionen ein (insbesondere: die neue B-16-Prüfung ist über die Oberfläche praktisch
unerreichbar und kann bestehende Abläufe nicht brechen; die Revisionslogik in
`testWiederholungNachFehlerErzeugtKeinenDoppelhaendler` bleibt nach dem Rollback korrekt).

Der Reviewer nannte fünf nicht blockierende Punkte (N-1 bis N-5), mit der Empfehlung, N-2/N-3/N-5 direkt
mitzunehmen und N-1/N-4 entweder umzusetzen oder als bekannte Grenzen zu dokumentieren:

- **N-1:** Der Kommentar bei B-12 behauptete, ein stillschweigend angelegtes Namensduplikat sei
  „nur über einen anschließend abweichenden Namen" unterscheidbar – das stimmt nicht, da
  `vorschlaege(fuerEingabe:)` nicht nach Namen dedupliziert. Als bekannte Testlücke in
  `projektstruktur.md` dokumentiert (siehe „Bekannte Einschränkungen"), kein zusätzlicher Test in dieser
  Runde.
- **N-2:** Der B-15-Kommentar wurde durch die B-16-Korrektur an einer Stelle selbst wieder ungenau
  („zweimal mit demselben Händlerwert" gilt seit B-16 nur noch nach einem fehlgeschlagenen ersten
  Versuch). Kommentar in `AusgabeErfassungPersistenzTests.swift` präzisiert.
- **N-3:** Die B-14-Darstellung in diesem Bericht war widersprüchlich (Überschrift „Rückfrage an den
  Benutzer" vs. Text „keine erneute Rückfrage") und die Begründung „in Runde 1 nicht beanstandet" war
  für F-03 sachlich falsch (Runde 1 prüfte F-02/F-04/F-05/F-09/F-10, F-03 kam dort nicht vor). Abschnitt
  oben korrigiert: F-02 nutzt denselben, in Runde 1 gebilligten Mechanismus; die Übertragung auf F-03
  ist neu in dieser Runde und wird dem Benutzer explizit zur Bestätigung vorgelegt statt nur dokumentiert.
- **N-4:** Der Testname von `testBestehendeAusgabeAktualisierenMitNeuemHaendlerFunktioniertAtomar`
  verspricht mehr als geprüft wird – der Fehlschlagpfad für den Aktualisierungszweig (Rollback einer
  mutierten statt einer neu eingefügten Zeile) bleibt ungetestet. Als bekannte Testlücke in
  `projektstruktur.md` dokumentiert, kein zusätzlicher Test in dieser Runde (Rollback-Verhalten ist
  nachweislich unabhängig von Insert vs. Update, dasselbe `context.rollback()`).
- **N-5:** Kosmetische Korrekturen – „Derselbe Fehlerklasse" → „Dieselbe Fehlerklasse" in
  `repository-vertraege.md`; der irreführend platzierte Kommentar „Erster Beleg: legt ‚Aldi Süd' an"
  über einem unbeteiligten Vorab-Beleg in `ErfassungDetailUITests.swift` richtiggestellt.

Alle fünf Punkte sind umgesetzt (N-1/N-4 als dokumentierte bekannte Einschränkungen, N-2/N-3/N-5 als
direkte Korrekturen). Erneut verifiziert nach diesen letzten Korrekturen: `bash scripts/pruefen.sh`,
`xcodebuild build`, betroffene UI-Test-Suiten – siehe „Finales Urteil" für die konkreten Ergebnisse.

## Urteil nach Runde 3

**APPROVED für den P5-Nachbesserungsauftrag (Runde 3 des Reviews / Runde 2 des Folgeauftrags).** Beide
gezielten Nachprüfungen sind abgeschlossen: Durchgang 1 (`REVISION_REQUIRED`, B-12 bis B-18) und
Durchgang 2 (`APPROVED`, N-1 bis N-5) wurden jeweils vollständig durch den Hauptagenten behoben bzw.
dokumentiert. Alle vier ursprünglichen Auftragspunkte des Benutzers sind erfüllt:

1. Die atomare `AusgabeErfassung`-Operation ersetzt den früheren Zwei-Schritt-Ablauf vollständig
   (Opus-Review-Befund B-4 strukturell geschlossen), K12 bleibt gewahrt, zusätzlich abgesichert gegen
   eine doppelte Händler-ID (B-16).
2. Acht Persistenz-Fehlerinjektionstests decken den erfolgreichen Ablauf, genau einen `save()`-Aufruf,
   den injizierten Fehlschlag ohne Teilzustand (über denselben und einen frischen Speicher), die
   Wiederholung ohne Doppelhändler, beide Vertragsfehler und die kombinierte Aktualisierung mit neuem
   Händler ab.
3. Fünf echte XCUITests decken den vollständigen Bearbeiten-Ablauf (Datum/Unterkategorie/Zahlungsquelle/
   Notiz), die bewusste Vorschlagsübernahme (mit belastbarem Nachweis der tatsächlichen Zuordnung) und
   die ungültigen Betrags-/Datumszustände ab.
4. B-8 ist im Bericht nachgetragen und konsistent; die neue Operation ist in `repository-vertraege.md`
   und `persistenz-schema.md` dokumentiert.

**Offener Punkt für den Benutzer (B-14/N-3, kein Blocker für diesen Commit):** Ungültige Beträge und
Daten erhalten weiterhin keine deutschsprachige Textmeldung, sondern werden ausschließlich strukturell
über deaktivierte, deutschsprachig beschriftete Bedienelemente verhindert. Für das Datum entspricht das
dem bereits in Runde 1 gebilligten Muster; für den Betrag ist das eine neue, in dieser Runde getroffene
Interpretation des Auftragswortlauts „mit deutscher Nutzer-Rückmeldung". Der Hauptagent hält das
fachlich für die robustere Lösung, weicht damit aber bewusst vom Wortlaut ab – der Benutzer sollte dies
bestätigen oder eine ergänzende Textmeldung einfordern.

**Bekannte, dokumentierte Restrisiken** (unverändert aus Runde 1/2 oder neu in Runde 3, alle in
`projektstruktur.md` unter „Bekannte Einschränkungen" nachvollziehbar): kein Dedupe-Schutz gegen ein
stillschweigendes Namensduplikat bei Vorschlagsübernahme (N-1); Rollback-Pfad beim Aktualisieren einer
bestehenden Ausgabe nur analytisch, nicht empirisch belegt (N-4); DatePicker-Zeitzonenkorrektur nicht
unter einer westlichen Zeitzone verifiziert (B-5); keine Fehlerpfadtests der Ansichtsschicht; Rückgängig
bei Fehlschlag unwiederbringlich; unsichtbare Papierkorb-Einträge bis P6; keine Leistungsmessung gegen
den K14-Referenzbestand.

Commit `b964bf0`.

## Runde 4 — Gezielte Ergänzung: sichtbare deutsche Validierungsrückmeldung (nach Commit `b964bf0`)

**Auftrag des Benutzers:** Der in Runde 3 offen gelassene Punkt (B-14/N-3) wurde vom Benutzer
entschieden, nicht bei der strukturellen Verhinderung allein belassen:

> Bei ungültigem Betrag und ungültigem Datum muss unmittelbar im Formular eine deutsche, konkrete und
> handlungsorientierte Validierungsrückmeldung sichtbar sein – nicht erst durch einen fehlgeschlagenen
> Speicherversuch. Die Aktionen dürfen weiterhin deaktiviert bleiben. Betrag: Fehlertext passend zur
> bestehenden Domain-Validierung. Datum: Bei einer nicht zulässigen Zukunftsauswahl verständlich
> erklären, dass nur heute oder ein vergangenes Datum möglich ist. Ergänze XCUITests, die die
> sichtbaren deutschen Texte für ungültigen Betrag sowie Datum in der Zukunft prüfen.

**Erste Umsetzung:**

- **Betrag** (`Ausgaben/Erfassung/ErfassungAnsicht.swift`, `Ausgaben/Erfassung/ErfassungDetailAnsicht.swift`):
  Neue berechnete Eigenschaft `betragFehler: GeldbetragFehler?` – `nil` bei leerem Feld (noch keine
  Eingabe) oder gültigem Betrag, sonst der von `Geldbetrag.auswerten(_:)` geworfene Fehler. Die Ansicht
  zeigt bei einem ungültigen, nicht leeren Betrag unmittelbar `betragFehler.errorDescription` in Rot
  unter dem Betragsfeld (Bezeichner `erfassung.betrag.fehlermeldung` bzw.
  `erfassung.detail.betrag.fehlermeldung`).
- **Datum** (`ErfassungDetailAnsicht.swift`): Der `DatePicker` verhindert eine zukünftige Auswahl
  bereits strukturell (`in: ...heuteDate`, `NextMonth` im aktuellen Monat deaktiviert) – es gibt also
  keinen tatsächlich erreichbaren „ungültigen Zukunftszustand", auf den eine bedingte Fehlermeldung
  reagieren könnte. Stattdessen ein dauerhaft sichtbarer, deutschsprachiger Hinweistext direkt unter
  dem `DatePicker`: „Nur heute oder ein vergangenes Datum ist wählbar." (neuer Localizable-Schlüssel
  `erfassung.detail.datum.hinweis`, Bezeichner gleichen Namens).
- **Tests** (`AusgabenUITests/ErfassungDetailUITests.swift`, keine neue Datei): die drei bestehenden
  Tests zu ungültigen Zuständen erweitert statt dupliziert.

**Verifiziert vor der ersten Nachprüfung:** `bash scripts/pruefen.sh` (296 Tests, unverändert), `xcodebuild
build`, `xcrun swift-format lint` (sauber), `xcodebuild test` für `ErfassungDetailUITests` (5/5) sowie
`ErfassungUITests`/`AusgabenListeUITests` (9/9) – keine Regression.

### Erste gezielte Nachprüfung: `REVISION_REQUIRED`

**B-19 (blockierend):** `betragFehler` wertete bei **jedem Tastendruck** aus, ohne zwischen „endgültig
ungültig" und „noch unvollständig" zu unterscheiden. Konkret blitzte beim Tippen von „12,50" beim
Zwischenzustand „12," (Format-Regex verlangt 1–2 Nachkommastellen) kurzzeitig die Formatfehlermeldung
auf; beim Tippen von „0,50" zeigte der Zwischenzustand „0" kurzzeitig die Bereichsfehlermeldung. Damit
erschien in der Schnellerfassung – dem Kernpfad F-04 – bei praktisch jedem Betrag mit Nachkommastellen
mindestens ein Fehlalarm. Zusätzliche Nebenwirkung: Jedes Erscheinen/Verschwinden verschob in
`ErfassungAnsicht` das Schnellkategorien-Raster im `VStack` nach unten und zurück.

**Nachrangige Befunde:** N-6 (`GeldbetragFehler.ueberlaufBeiAddition`s Text „…Ergebnis der Berechnung…"
wurde durch diese Ergänzung erstmals benutzersichtbar, obwohl die Person keine Berechnung ausgelöst
hat), N-7 (`errorDescription ?? ""` statt des garantiert nicht-optionalen `localizedDescription`), N-8
(doppelte Parse-Aufrufe für `betragIstGueltig`/`betragFehler`, als vertretbar akzeptiert – siehe unten),
N-9 (`XCTAssertFalse(fehlermeldung.exists, …)` unmittelbar nach einem Tastaturereignis statt
`waitForNonExistence`), N-10 (Detailformular-Test prüfte nur das Erscheinen, nicht das Verschwinden nach
Korrektur oder den Formatfehler-Pfad), N-11 (`erwarteteBetragsFehlermeldung(fuer:)` bildete unbekannte
Fälle stillschweigend auf die Bereichsmeldung ab statt zu scheitern), N-12 (Bezeichnung „Runde 3" ohne
Querverweis auf „Runde 4" dieses Berichts, derselbe Befund wie B-18), N-13 (ein leeres Betragsfeld im
Detailformular bleibt ohne sichtbare Erklärung gesperrt – fachlich anders gelagert als „ungültige
Eingabe", aber nicht explizit dokumentiert).

**Vorgenommene Nachbesserungen:**

- B-19 behoben durch eine ~500-ms-Verzögerung vor der Anzeige eines erkannten Fehlers (nicht vor dessen
  Verschwinden – ein Feld, das leer wird oder gültig wird, blendet die Meldung weiterhin sofort aus):
  neue Datei `Ausgaben/Erfassung/BetragValidierung.swift` mit der geteilten Funktion
  `betragFehlerVerzoegertAnzeigen(fuer:bisherigeAufgabe:anzeigen:)` (abbrechbarer `Task`, jeder neue
  Tastendruck storniert die noch wartende Anzeige des vorherigen Zustands) – von `ErfassungAnsicht` und
  `ErfassungDetailAnsicht` über `.onChange(of: betragEingabe)` genutzt, statt die Logik zu verdoppeln.
  Die Sperre der Aktionen (`betragIstGueltig`/`kannSpeichern`) bleibt unverändert synchron und
  unverzögert wirksam – nur die Anzeige der Meldung ist entkoppelt.
- N-6/N-7 gemeinsam behoben: neue Funktion `betragFehlermeldungsText(_:)` in derselben Datei, bildet
  `ueberlaufBeiAddition` bewusst auf denselben Text wie `betragAusserhalbDesBereichs` ab (aus Sicht der
  Eingabevalidierung ist eine absurd lange Ziffernfolge „außerhalb des gültigen Wertebereichs", keine
  „Berechnung") und nutzt durchgängig `localizedDescription` statt des optionalen `errorDescription`.
- N-8 bewusst nicht verändert: `betragIstGueltig` (synchron, für die Sperre) und die Fehlerermittlung in
  `betragFehlerVerzoegertAnzeigen(...)` (verzögert, für die Anzeige) haben unterschiedliche Zeitsemantik
  und dürfen nicht zusammengelegt werden, ohne den Unterschied „leer → `betragIstGueltig == false`, aber
  keine Meldung" zu gefährden; die doppelte Parse-Auswertung eines kurzen Strings ist keine relevante
  Kostenstelle.
- N-9 behoben: `waitForNonExistence(timeout: 2)` statt der sofortigen `exists`-Prüfung nach dem Leeren
  des Feldes.
- N-10 behoben: `testUngueltigerBetragImDetailformularSperrtSpeichern` prüft jetzt zusätzlich die
  Korrektur auf einen gültigen Betrag (Meldung verschwindet, „Speichern" wird wieder freigegeben) sowie
  den Formatfehler-Pfad („abc") im Detailformular.
- N-11 behoben: `erwarteteBetragsFehlermeldung(fuer:)` listet die drei bekannten Testfälle explizit;
  ein unbekannter Fall löst `XCTFail` statt einer stillschweigend falschen Erwartung aus.
- N-12 behoben: `docs/testing/README.md` und `projektstruktur.md` verweisen jetzt an der jeweils ersten
  Nennung von „Runde 3" explizit auf die Entsprechung „Runde 4 des Opus-Reviews".
- N-13 dokumentiert: neuer Absatz in `projektstruktur.md`, „Bekannte Einschränkungen" (leeres
  Betragsfeld im Detailformular bleibt ohne Meldung gesperrt, bewusst so belassen).
- Zusätzlich dokumentiert (Restrisiko aus der Review-Antwort, nicht Teil der Befundliste): Die
  Betragsmeldungen bleiben hartkodierte deutsche Literale in `Geldbetrag.swift`, nicht in
  `Localizable.xcstrings` – als bekannte Einschränkung in `projektstruktur.md` ergänzt.

**Verifiziert nach der Nachbesserung:** `bash scripts/pruefen.sh` (296 Tests in 39 Suiten – unverändert,
diese Runde betrifft ausschließlich die Ansichtsschicht), `xcodebuild build` (keine Fehler/Warnungen),
`xcrun swift-format lint` (sauber), `xcodebuild test` für `ErfassungDetailUITests` (5/5) sowie erneut
`ErfassungUITests`/`AusgabenListeUITests` (9/9) – keine Regression.

### Zweite gezielte Nachprüfung: `APPROVED`

Ein neu gestarteter, unabhängiger Opus-Reviewer erhielt B-19 und N-6 bis N-13 sowie die oben
beschriebenen Korrekturen und den aktuellen Diff als Kontext (gezielte Nachprüfung, keine erneute
Gesamtprüfung). Ergebnis: Alle neun Befunde sind angemessen behoben bzw. – bei N-13 und dem
Lokalisierungs-Restrisiko – nachvollziehbar dokumentiert. Insbesondere zu B-19: Die Abbruchlogik in
`betragFehlerVerzoegertAnzeigen(...)` wurde Zeile für Zeile gegen die genannten Tastenfolgen geprüft
(„12," vor „12,50", „0" vor „0,50") und als korrekt und lückenlos bestätigt – `cancel()` steht vor jeder
Verzweigung, MainActor-Isolation serialisiert Abbruch und Fortsetzung deterministisch, die Sperre der
Aktionen bleibt unverändert synchron und unverzögert. `betragFehlermeldungsText(_:)` deckt alle drei
`GeldbetragFehler`-Fälle ab, `localizedDescription` liefert garantiert den deutschen Text (kein
Rückfall auf eine generische Foundation-Meldung).

Der Reviewer nannte fünf neue, nicht blockierende Punkte:

- Die Verzögerung ist eine Entprellung, keine echte Unterscheidung „unvollständig vs. endgültig
  ungültig" – bei einer Tippgeschwindigkeit langsamer als 500 ms/Zeichen bliebe ein kurzes Aufblitzen
  weiterhin möglich. Der praktisch relevante Fall (normales Tippen) ist gelöst; als bekannte Grenze
  akzeptiert, keine weitere Maßnahme in dieser Runde.
- Die Layoutverschiebung im `VStack` der Schnellerfassung besteht fort (seltener durch die Entprellung,
  aber nicht beseitigt) – als bekannte Grenze akzeptiert.
- Die neu ergänzte Zusicherung `XCTAssertTrue(speichern.isEnabled, ...)` unmittelbar nach
  `typeText(",50")` (`ErfassungDetailUITests.swift`) wartet nicht explizit auf den Übergang – dasselbe
  Muster, wegen dessen N-9 aufgenommen wurde. In der Praxis durch XCUITests eigene Ruhezustandserkennung
  meist unproblematisch; belassen, da die unmittelbar folgende, korrekt wartende Meldungsprüfung
  denselben Zustandsübergang ohnehin absichert.
- Zwei kosmetische Punkte (ein Kommentar verweist noch auf `errorDescription` statt
  `localizedDescription`; eine stornierte `Task`-Referenz wird nicht auf `nil` zurückgesetzt) – ohne
  funktionale Auswirkung, nicht nachgebessert.

Erneut verifiziert nach Abschluss: `bash scripts/pruefen.sh` (296 Tests in 39 Suiten – unverändert),
`xcodebuild build`, `xcrun swift-format lint` (sauber), `xcodebuild test` für `ErfassungDetailUITests`
(5/5) sowie `ErfassungUITests`/`AusgabenListeUITests` (9/9) – keine Regression.

## Finales Urteil

**APPROVED für die P5-Nachbesserung Runde 3 (sichtbare deutsche Validierungsrückmeldung, Runde 4 des
Reviews).** Beide gezielten Nachprüfungen sind abgeschlossen: Durchgang 1 (`REVISION_REQUIRED`, B-19
plus N-6 bis N-13) und Durchgang 2 (`APPROVED`) wurden vollständig durch den Hauptagenten behoben bzw.
dokumentiert. Der vom Benutzer entschiedene, in Runde 3 offen gelassene Punkt (B-14/N-3) ist damit
umgesetzt:

1. Ungültige Beträge zeigen unmittelbar im Formular eine konkrete, deutsche, handlungsorientierte
   Fehlermeldung (Schnellerfassung und Detailformular identisch), ohne Fehlalarme während normalen
   Tippens (B-19 behoben durch eine ~500-ms-Entprellung mit korrekter, MainActor-serialisierter
   Abbruchlogik). Die Sperre der Aktionen bleibt unverändert wirksam und unverzögert.
2. Der Datumshinweis erklärt verständlich, dass nur heute oder ein vergangenes Datum wählbar ist – als
   dauerhafter Text, da der Kalender eine Zukunftsauswahl strukturell gar nicht erst zulässt.
3. Neue XCUITests prüfen die sichtbaren deutschen Texte exakt (nicht nur Existenz), inklusive Erscheinen,
   Verschwinden nach Korrektur/Leeren und beider Fehlerklassen in beiden Formularen.

**Bekannte, dokumentierte Restrisiken** (alle in `projektstruktur.md` unter „Bekannte Einschränkungen"
nachvollziehbar, keine davon blockierend): Entprellung statt struktureller Unterscheidung bei sehr
langsamer Eingabe; Layoutverschiebung im `VStack` der Schnellerfassung; leeres Betragsfeld im
Detailformular bleibt ohne Meldung gesperrt (N-13, bewusst); Betragsmeldungen liegen als Domain-Literale
außerhalb von `Localizable.xcstrings`; alle unveränderten Restrisiken aus Runde 1–3 (B-5
Zeitzonenverifikation, N-1 Namensduplikat-Dedupe, N-4 Update-Rollback nur analytisch belegt, keine
Fehlerpfadtests der Ansichtsschicht, Rückgängig bei Fehlschlag unwiederbringlich, unsichtbare
Papierkorb-Einträge bis P6, keine Leistungsmessung gegen K14).

Commit folgt.
