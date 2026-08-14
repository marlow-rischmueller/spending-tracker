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
> Schnellkategorien-Reihenfolge verbindet), B-9 (neuer Querverweis auf `systemuebersicht.md` zeigt
> auf seit P3 unveränderten, mittlerweile irreführenden Inhalt), B-10 (`.gitignore` schützt die neuen
> Fixture-Verzeichnisse nicht vor `-wal`/`-shm`-Begleitdateien), B-11 (kosmetisch, fehlender Kommentar
> zu einer zweiten `SystemUhr()`-Quelle im `init`).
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

## Finales Urteil

**APPROVED.** Beide blockierenden Befunde (B-1, B-2) sind an der Ursache behoben und unabhängig
nachgeprüft, mit implementierungsunabhängigen Regressionstests, die auf dem alten Stand fehlgeschlagen
wären. Alle neun nachrangigen Befunde sind angemessen behoben oder – wo nicht abschließend
verifizierbar (B-5) – als bekannte Einschränkung dokumentiert. Die Nachbesserung führt keine neuen
Probleme ein. Vor dem Commit lief `bash scripts/pruefen.sh` erfolgreich (288 Tests in 38 Suiten),
ebenso `xcodebuild build` sowie die betroffenen XCUITests (`ErfassungUITests`, `AusgabenListeUITests`,
`VerwaltungUITests` – 15/15) ohne Regression.
