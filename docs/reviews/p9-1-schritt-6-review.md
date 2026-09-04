# P9.1 Schritt 6 – Händlerverwaltung ohne Logo: Abschlussbericht

## Umfang und Ergebnis

Vollständig umgesetzt gemäß `docs/reviews/p9-1-schritt-6-kurzplan.md` und
`docs/reviews/p9-1-akzeptanzmatrix.md`, Zeile „6": Händlerbereich in der Verwaltung, Anlegen/Bearbeiten,
Standardkategorie setzen/ändern/entfernen, kuratierte Symbolauswahl (`StammdatenAuswahl.symbole`
wiederverwendet), Archivieren/Entarchivieren, deutsche Validierung. Kein Schema-, Domänen- oder
Persistenzvertrags-Wechsel: `Haendler`, `HaendlerRepository` und `HaendlerRepository+SwiftDataSpeicher`
existierten bereits vollständig seit Schritt 3 und wurden unverändert wiederverwendet.

Explizit ausgeschlossen und nicht angefasst: Händlerlogos, Fotomediathek, Zuschnitt, Bilddateien,
Backup-Formatänderung, Schnellzugriffs-UI, Händlerauswertung, Sortierung der Händlerliste,
Schema-/Migrationsänderungen.

## Selbstprüfung statt Opus-Review

Gemäß der im Kurzplan vorab dokumentierten Einschätzung berührte Schritt 6 keine neuen riskanten
Schreibpfade: Alle Persistenzoperationen sind bestehender, bereits in Schritt 3/4 geprüfter
Repository-Vertrag. Die einzige neue Domänenlogik (`Haendler.istSchnellzugriffsKandidat(standardKategorie:)`)
ist eine reine, zustandslose Funktion ohne Seiteneffekt. Es gab daher **keinen** unabhängigen
Opus-Review für dieses Paket – ausschließlich Sonnet-Selbstprüfung über Tests und Diff, wie im
Kurzplan festgelegt. Eine Opus-Konsultation zur Logo-Rücksicht (Punkt 4 des Kurzplans) war nicht
nötig: Die bestehende Domäneninvariante (`symbol == nil || logo == nil`) war bereits ausreichend
eindeutig für eine einfache, reversible UI-Entscheidung (Formular zeigt bei vorhandenem Logo einen
Hinweis statt des Symbolgitters, kein neuer Lösch-/Ersetzungspfad).

## Tests

**Domäne/Persistenz:** Das gezielte Protokoll
(`docs/reviews/p9-1-schritt-6-nachtrag-logs/domain-persistenz-gruen.log`, `swift test --filter`
über die vier Händler-Suiten) belegt **51 Tests in 4 Suiten, alle grün** – davon **7 tatsächlich neu**
(5 in `HaendlerTests`, 2 in `HaendlerRepositoryPersistenzTests`); die übrigen 44 sind unveränderte,
bereits seit Schritt 3/4 bestehende Tests derselben Suiten, mitgelaufen als Regressionsbeleg. Die
vollständige Prüfkette (`scripts/pruefen.sh`) belegt separat **675 Gesamttests** im gesamten Projekt.
- `HaendlerTests`: fünf neue Tests zu `istSchnellzugriffsKandidat` (I-2) – gültiger Kandidat, fehlende
  Standardkategorie, nicht auflösbare Standardkategorie-ID, archivierte Standardkategorie,
  archivierter Händler trotz gültiger Kategorie.
- `HaendlerRepositoryPersistenzTests`: **T-15** neu gegen echten `SwiftDataSpeicher` (ergänzt den
  bereits bestehenden Vertragstest gegen `SpeicherFake`). **T-16** neu: Kandidatenfilter gegen echte
  Persistenz, vier Fälle wie oben.
- `HaendlerStandardkategorieUndLogoPersistenzTests`: **T-14** existierte bereits seit Schritt 3 und
  deckt denselben Sachverhalt wie T-38 bereits mit vollem Werte-/Metadatenvergleich ab (aktive
  **und** Papierkorb-Ausgabe) – wiederverwendet, nicht dupliziert.

**UI (`HaendlerUITests`, neu, 8 Tests, isoliert 8/8 grün):** Anlegen mit/ohne Standardkategorie und
Symbol, Standardkategorie ändern/entfernen, Symbol wählen/ändern, Archivieren/Entarchivieren inkl.
Filter, Abbrechen lässt den Zustand unverändert, leerer Name sperrt Speichern, sowie **T-38**
(UI-Ergänzung zu T-14: Ausgabe mit Kategorie „Lebensmittel" und neuem Händler anlegen, dessen
Standardkategorie ändern, Ausgabe erneut öffnen – Kategorie bleibt „Lebensmittel"). Details, inkl.
eines während der Entwicklung gefundenen und behobenen echten Fehlers (verzögert geladene
Standardkategorien-Liste im Bearbeiten-Formular bei einem kurz zuvor per Erfassung angelegten
Händler) sowie der methodischen Begründung der T-38-Assertion:
`docs/testing/README.md`, Abschnitt „Testgruppen in P9.1 Schritt 6".

**Regressionsnachweis:** Batch-Lauf der von der neuen Verwaltungs-Section potenziell betroffenen
Nachbarklassen (`VerwaltungUITests`, `StandardZahlungsquelleUITests`, `SicherungImportUITests`,
`RegelnUITests`, `PapierkorbUITests`, `ErfassungDetailUITests`) grün bis auf zwei Fälle in
`RegelnUITests`, beide unabhängig voneinander geklärt (`RegelnUITests.swift` seit dem
Schritt-5-Commit `420f9f5` unverändert):

- `testVergangeneTermineNacherzeugenErstelltTatsaechlichAusgabenInDerVergangenheit` – der bereits in
  Schritt 5 diagnostizierte, vorbestehende, kalenderdatumsabhängige Fehlschlag (Filter „Aktueller
  Monat" verdeckt eine im Vormonat nacherzeugte Ausgabe, siehe `p9-1-schritt-5-nachtrag-logs/INDEX.md`).
  Im Batch-Lauf erneut reproduziert, nicht erneut isoliert nachgeprüft – die Ursache ist bereits
  belegt und schritt-unabhängig.
- `testPausierenGefolgtVonFortsetzenBleibtNachErneutemLadenLadefaehig` – im Batch-Lauf
  fehlgeschlagen, danach gezielt mit frisch gebautem Testprodukt (DerivedData vollständig gelöscht,
  `build-for-testing` neu, `test-without-building` seriell und ausschließlich für diesen einen Test)
  gegen den aktuellen Commit erneut geprüft: **grün, Exit 0**
  (`docs/reviews/p9-1-schritt-6-nachtrag-logs/regeln-pausieren-einzeltest-isoliert-gruen.log`). Der
  Fehlschlag im parallelen Regressionsbatch ist auf dem aktuellen Stand isoliert **nicht
  reproduzierbar**. Eine konkrete Ursache (z. B. Zustand aus einem vorangehenden Testfall innerhalb
  desselben Laufs, Ressourcenlage der parallelen Simulator-Klone) ist damit **nicht belegt** – nur
  die Nichtreproduzierbarkeit in Isolation. Der vorherige, gleichnamige Log
  (`regeln-suite-batch-zwei-fehlschlaege.log`, umbenannt) war fälschlich als „isoliert" bezeichnet,
  obwohl er tatsächlich den vollständigen Zwölf-Test-Lauf der Klasse zeigt.

Vollständige Rohlogs: `docs/reviews/p9-1-schritt-6-nachtrag-logs/`.

**Vollständige Prüfkette:** `scripts/pruefen.sh`, System ruhig, kein paralleler Simulator-/Build-Load
– **675/675 Tests grün**, alle Checks erfolgreich
(`docs/reviews/p9-1-schritt-6-nachtrag-logs/pruefen-lauf-vor-abschluss-gruen.log`).

## Geprüfte Invarianten

- E-1/I-1: Standardkategorie ist reine Vorbelegung, ändert nie eine bestehende Ausgabe (T-14, T-38).
- I-2: Schnellzugriffs-Kandidat nur bei aktivem Händler mit gesetzter, vorhandener, nicht archivierter
  Standardkategorie (neue Domänentests, T-16) – ausschließlich die Regel, keine Schnellzugriffs-UI.
- I-4: Symbol und Logo schließen sich aus – bereits Domänenvertrag seit Schritt 3, hier nur UI-seitig
  respektiert (Formular zeigt bei vorhandenem Logo kein Symbolgitter).
- Referenzielle Absicherung der `standardKategorieID` (T-15, jetzt zusätzlich mit echtem Store belegt).
- Bestehende Logo-Deskriptoren aus Bestand/Import bleiben beim gewöhnlichen Bearbeiten erhalten
  (`HaendlerDetailAnsicht.bearbeiten(...)` führt `haendler.logo` unverändert mit).
- Händlerauswahl bleibt explizit – keine automatische Zuordnung oder Zusammenführung (unverändert,
  Schritt 6 fügt keinen entsprechenden Codepfad hinzu).

## Verbleibende Grenzen

- Keine Geräteprüfung (unverändert außerhalb dieses Auftrags, Stopp B/G-Prüfungen bleiben offen).
- `testVergangeneTermineNacherzeugenErstelltTatsaechlichAusgabenInDerVergangenheit` bleibt als
  Folgearbeit für einen künftigen, P8-fokussierten Schritt offen (belegt kalenderdatumsabhängig,
  außerhalb des Schritt-6-Scopes).
- `testPausierenGefolgtVonFortsetzenBleibtNachErneutemLadenLadefaehig` ist gegen den aktuellen Stand
  isoliert grün (siehe Regressionsnachweis oben) und damit **kein offener Befund**. Im parallelen
  Regressionsbatch trat ein Fehlschlag auf, dessen Ursache nicht belegt ist – weder eine
  Schritt-6-Regression noch eine bestimmte Plattform-/Kontentionsursache. Sollte er im
  Batch-/Volllauf erneut auftreten, ist das gesondert zu beobachten, nicht als bekannter, bereits
  geklärter Fall zu behandeln.
- Symbol-Auswahl bleibt bei vorhandenem Logo gesperrt, bis eine spätere Logo-Verwaltungs-Iteration
  einen Entfernungspfad bietet (bewusste, dokumentierte Zwischenlösung, kein offener Bug).

## Finales Urteil

**Abgeschlossen.** Alle Pflichttests (T-15, T-16, T-38) erfüllt, Matrix-Zeile 6 vollständig umgesetzt,
`scripts/pruefen.sh` vollständig grün, keine offenen Blocker.
