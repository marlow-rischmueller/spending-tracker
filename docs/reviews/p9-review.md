# Opus-Review: P9 – Übersicht, Suche und Auswertungen

Pflicht-Review nach `CLAUDE.md` §8 (F-17 bis F-20, UC-09, K11/K14 – Persistenz-/Performance-Fragen und
ein bereits vorausgegangener `REPLAN_REQUIRED` zur K14-Messung; riskantes, schwer reversibles Paket).
Vom Hauptagenten dokumentiert; Opus selbst legt keine Dateien an und schreibt keinen Produktivcode.

## Auftrag und geprüfter Stand

**Auftrag:** Unabhängige, rein lesende Prüfung der vollständigen P9-Implementierung gegen
`docs/reviews/p9-akzeptanzmatrix.md` Version 1.2 (16 Entscheidungen, 14 Pflicht-Invarianten,
Fehlerfälle §6, Performance-Nachweis §7, Pflicht-Tests §8), die Produktspezifikation (F-17 bis F-20,
UC-09, K11/K14), die K14-Replan-Dokumente (`p9-k14-replan.md`, `p9-k14-variante-b-befund.md`,
`p9-k14-variante-e-befund.md`), Repository-Verträge, Persistenzschema und `docs/testing/README.md`.
Besonderer Schwerpunkt: der gemeinsame Filterkontext (UC-09/K11), die drei tatsächlich in P9
umgesetzten K14-Optimierungen (Zeitraum-SQL-Prädikat, JSON-freies Mapping, Sortier-Vorextraktion) sowie
die Frage, ob die vorhandenen Tests reale Implementierungsfehler tatsächlich entdecken würden.

**Geprüfter Stand:** `git diff 6d53cd2..d3e4ea4` (Basis-Commit `6d53cd2` = P8 abgeschlossen, APPROVED;
Ziel-Commit `d3e4ea4` = aktueller `main`-HEAD, Arbeitsbaum sauber). Geprüfte Commits: `3637f0c`,
`eaf38c5`, `8206d30`, `438fc6a`, `44be275`, `4fffb8e`, `21f0b03` (K14-Fundament/Persistenz), `b2e12cf`
(F-20-Filterleiste), `77c0645` (F-17-Übersicht), `d3e4ea4` (F-18/F-19-Auswertungen). Der Reviewer hat
`scripts/pruefen.sh` selbst ausgeführt (537 Tests in 78 Suiten grün, Architekturprüfung grün) und die
K14-Performance-Messungen unabhängig mit einem eigenen, außerhalb des Repositories liegenden
Messprogramm gegen denselben Fixture-Store nachvollzogen.

## Runde 1 — Erstprüfung

**Ergebnis: `REVISION_REQUIRED`**

> Das Fundament ist tragfähig und die REPLAN-kritischen Punkte sind sauber umgesetzt:
> `AuswertungsFilterkontext` erzwingt UC-09 strukturell, die Sortier-Vorextraktion ist nachweislich
> äquivalent und durch echte, unabhängig hergeleitete Regressionstests abgesichert, das
> Zeitraum-Prädikat ist mathematisch exakt und gut getestet, die Volltext-Normalisierung ist an beiden
> Implementierungen zentralisiert. Kein Architekturbruch, keine Scope-Ausweitung, keine
> Vertragsänderung. Ein `REPLAN_REQUIRED` ist nicht gerechtfertigt – die Befunde sind lokal behebbar.
>
> Die Befunde I-1 bis I-4 / T-1 bis T-2 sind jedoch je für sich Abschlusshindernisse: eine sachlich
> falsche Aussage über den Datenbestand des Nutzers, ein real um Faktor 2,6 verfehltes K14-Ziel, ein
> strukturell erreichbarer inkonsistenter Filterzustand und zwei Pflicht-Nachweise, die entweder fehlen
> oder vakuos bestehen können.

> **Hinweis (siehe Korrekturabschnitt unten):** Der oben wörtlich übernommene Satz zum „real um
> Faktor 2,6 verfehlten K14-Ziel" wurde nach einer gezielten Nachprüfung von Befund I-2 vom Reviewer
> selbst zurückgenommen. Dieser Absatz bleibt als historischer Erstbefund unverändert stehen; maßgeblich
> für den aktuellen Stand ist Abschnitt „Korrektur zu Befund I-2" weiter unten.

Die folgende Auflistung ist eine vom Hauptagenten erstellte, inhaltsgetreue Zusammenfassung des
vollständigen Reviewer-Berichts (CLAUDE.md §8); der obige Absatz ist wörtlich übernommen. Jede
Zusammenfassung wird vor der Nachbesserung erneut gegen den tatsächlichen Code verifiziert.

### Anforderungsabdeckung

F-17 (Übersicht), F-19-Kreisdiagramm/Drill-down, Monatsverlauf, Tagesansicht, wiederkehrend/
unregelmäßig, größte Einzel-Ausgaben und F-20-Filter/Volltext sind vollständig umgesetzt.
UC-09 („derselbe Filterkontext") ist strukturell vollständig erfüllt – alle Repository-Aufrufe der drei
Ansichten leiten aus je einem `AuswertungsFilterkontext` ab, manuell an den Aufrufstellen verifiziert.
K11 ist vollständig korrekt (`vorperiodeFilter(heute:)` ist die einzige Quelle des Vergleichszeitraums).
**Teilweise/strittig:** F-18 (Zeitraum-Picker nach einmaliger Wahl von „anderer Monat"/„benutzerdefiniert"
nicht mehr erreichbar, siehe I-6), F-20 (neuer Standard-Zeitraum führt zu irreführendem Leerzustand,
siehe I-1). **K14 nach Korrektur: vollständig erfüllt** – alle drei Pflichtmessungen aus Matrix §7
sind eingehalten und vom Reviewer selbst nachgemessen (12,9 ms / 14,9 ms / 234–246 ms); die
ursprüngliche Einstufung als „teilweise/strittig" wegen einer angeblichen Messgrenzen-Verletzung ist
zurückgenommen (siehe I-2 und Abschnitt „Korrektur zu Befund I-2" unten). Einzige verbleibende
Einschränkung: enge Marge beim Jahres-Aggregat (T-3, nicht blockierend) und der dokumentationspflichtige
Bildschirmaufbau bei Mehrmonatszeiträumen (~620 ms, ebenfalls nicht blockierend).

### Verifizierte REPLAN-kritische Punkte (positiv, einzeln gegen den Code geprüft)

- Kein Repository-Aufruf der drei Ansichten konstruiert einen `AusgabenFilter` unabhängig vom
  `AuswertungsFilterkontext` (Entscheidung 2/3, Invariante 1/2).
- `sortiereMitTieBreak` ist exakt äquivalent zur vorherigen Direktsortierung; die fünf
  Pflicht-Regressionstests laufen gegen den echten `repo.suchen(...)`-Aufruf und vergleichen gegen
  manuell aus festen UUIDs vorausberechnete Reihenfolgen (Entscheidung 16, Invariante 14).
- Das Zeitraum-`#Predicate` ist mathematisch exakt äquivalent zur früheren Swift-Filterung
  (Entscheidung 13), gut gegen eine unabhängige Referenzmenge inkl. Papierkorb-Zweig getestet.
- Beide Repository-Implementierungen nutzen ausschließlich `AusgabenSuche.normalisierterVolltext`
  (Entscheidung 14, Invariante 12).
- `mitKategorie(...)` ist in allen geprüften Randfällen korrekt (Entscheidung 15) – Kernlogik selbst
  ohne Befund.
- Kein P9-Codepfad setzt `nurPapierkorb: true` (Invariante 5); `Vergleichswert.berechnen` prüft
  `vorperiodeCent != 0` vor der Division (Invariante 11); ADR-006 eingehalten
  (`ReferenzbestandGenerator`/`Auswertung.swift` zeitfrei).

### Implementierungsbefunde – Blockierend

- **I-1 – Irreführender Leerzustand in der Ausgabenliste.** `filterIstAktiv`
  (`AusgabenListeAnsicht.swift:88–92`) vergleicht gegen den neuen Standardfilter `.aktuellerMonat` und
  liefert `false`, obwohl dieser Filter aktiv wirkt. Ein Nutzer mit Ausgaben ausschließlich in früheren
  Monaten sieht „Noch keine Ausgaben erfasst." statt „Keine Ausgaben für diese Filterauswahl." – eine
  sachlich falsche Aussage über den eigenen Datenbestand. Zusätzlich ist der Wechsel „alle aktiven
  Ausgaben (P5/F-09) → nur aktueller Monat" nicht als Entscheidung in der Akzeptanzmatrix dokumentiert,
  nur im Testdokument nachgereicht.
- **I-3 – Invariante 13 wird in der Filterleiste durch direkte Feldmutation umgangen; kein
  Ladekoordinator-Schutz beim Unterkategorie-Nachladen.** `AusgabenListeFilterleiste.swift:127` bindet
  den Unterkategorie-`Picker` direkt an `$filterkontext.unterkategorieID`. Kombiniert mit ungeschütztem
  asynchronem Nachladen (`unterkategorienLaden(fuer:)` ohne Generationsprüfung) kann bei schnellem
  Kategoriewechsel A→B→C ein `AusgabenFilter` mit `kategorieID`/`unterkategorieID` aus verschiedenen
  Elternkategorien entstehen – exakt der von Entscheidung 15 ausgeschlossene Fall.
- **I-4 – Pflicht-Regressionstest zu Invariante 6 fehlt vollständig.** Kein Test belegt, dass
  Vorschau-Termine (F-12) strukturell nie in Kennzahlen/Diagramme gelangen; die Aussage ist plausibel,
  aber unbelegt.

### Implementierungsbefunde – Nachrangig

- **I-2 (vollständig aus „Blockierend" hierher verschoben; korrigierte Fassung nach gezielter
  Nachprüfung, siehe Abschnitt „Korrektur zu Befund I-2" unten für den vollen Verlauf des
  Widerspruchs):** Bildschirmaufbau bei mehrmonatigem Zeitraum und Inkonsistenz im Matrixtext, kein
  K14-Vertragsbruch. *(Ursprünglicher Erstbefund, historisch, nicht mehr gültig als Blocker:*
  „K14-Messgrenze bildet den echten Bildschirmaufbau nicht ab; Ziel real um Faktor ~2,6 verfehlt" –
  `AuswertungenInhaltAnsicht.laden()` setzt bei `.kalenderjahr` vier serialisierte Repository-Aufrufe ab
  (Haupt-, Vorperioden-, Top-N- und Kategorien-Fetch); `AuswertungsPerformanceTests` misst nur einen.*)*
  Die vier `async let`-Aufrufe in `AuswertungenAnsicht.swift:443–447` laufen auf dem gemeinsamen
  `SwiftDataSpeicher`-Actor **seriell** ab, weil weder `suchen(...)` noch `alle(...)` einen inneren
  `await`-Suspensionspunkt besitzen (Swifts Default-Actor-Executor ist seriell, nicht präemptiv) – vom
  Reviewer empirisch belegt (Variante „echter `async let`-Block" ≈ Variante „strikt sequentielles
  `await`", Abweichung 0,2–1,7 % über drei Läufe). **Diese Serialisierung ist damit bestätigt**, aber
  **kein K14-Vertragsbruch:** Matrix §7 stellt weder den Vorperioden- noch den Top-N-Fetch in das
  250-ms-Budget der dritten Pflichtmessung; alle drei Pflichtmessungen sind erfüllt. Der Bildschirmaufbau
  dauert dadurch bei `.kalenderjahr` ~620 ms, im Standardfall `.aktuellerMonat` dagegen nur ~62 ms.
  Verbleibt: (i) eine Textinkonsistenz in Matrix §7, die „größte Einzel-Ausgaben" im Aggregat aufzählt,
  obwohl Entscheidung 6 dafür ein eigenes Budget vorsieht; (ii) eine zu dokumentierende Einschränkung,
  dass Mehrmonatszeiträume ~620 ms statt ~62 ms benötigen.
- **I-5:** Zeitraumwechsel setzt den Kreisdiagramm-Drill-down nur bei fünf von sieben Zeitraumarten
  zurück (`.gewaehlterMonat`/`.benutzerdefiniert` fehlen) – widerspricht dem eigenen Code-Kommentar.
- **I-6:** Ein einmal gewählter Monat/benutzerdefinierter Zeitraum lässt sich über den Picker nicht
  erneut öffnen (SwiftUI ruft den Binding-Setter bei erneutem Tap auf den bereits gewählten Tag nicht
  auf); Sheets initialisieren zudem immer auf „heute" statt auf den aktuell gesetzten Wert. Nicht
  empirisch am Simulator verifiziert, folgt aus dem `Picker`-Kontrakt.
- **I-7:** `verteilungNachKategorie`/`verteilungNachUnterkategorie` sortieren bei Summengleichstand
  nicht deterministisch (`Dictionary`-Iterationsreihenfolge + instabiler `sort`) – Reihenfolge und
  Kreisdiagramm-Farbzuordnung können zwischen App-Starts wechseln, im Widerspruch zur in
  `repository-vertraege.md` selbst begründeten Tie-Break-Notwendigkeit.
- **I-8:** Totes `alleKategorien`-State in `AuswertungenAnsicht.swift` (deklariert, nirgends gelesen).
- **I-9:** `docs/architecture/persistenz-schema.md` Zeilen 49–54 widersprechen dem neuen P9-Abschnitt
  desselben Dokuments (behaupten weiterhin den seit `44be275` entfernten JSON-Rundlauf).
- **I-10:** `normalisierterVolltext(_:)` fehlt als dokumentierter Vertrag in `repository-vertraege.md`.
- **I-11:** `ReferenzbestandGenerator` liegt entgegen Matrix-Entscheidung 10 in
  `Sources/AusgabenDomain/Auswertung/` statt in einem Testunterstützungs-Modul und wird damit ins
  Auslieferungsbinary gelinkt.
- **I-12:** `Ausgabe.ausBestandsdaten(...)` öffnet einen validierungsfreien Konstruktionsweg für jeden
  Aufrufer, nur durch Doc-Kommentar geschützt (kein aktueller Fehlaufruf gefunden).
- **I-13:** `AuswertungenAnsicht.swift` übergibt `mitKategorie(..., gueltigeUnterkategorienIDs: [])`
  entgegen Entscheidung 15 stets ein leeres Set (heute folgenlos, da dort nie `unterkategorieID`
  gesetzt wird).

### Testbefunde

- **T-1 (blockierend):** Die drei K14-Tests können vakuos bestehen – keiner prüft die
  erwartete Trefferzahl gegen den eingecheckten Fixture-Store. Ein Regressionsfehler im
  Zeitraum-Prädikat (0 Treffer) würde die Suite schneller und grün machen statt sie fehlschlagen zu
  lassen.
- **T-2 (blockierend, = I-4):** Kein Test für Invariante 6 (Vorschau-Termine).
- **T-3:** Die dokumentierte K14-Marge (235,6–243,0 ms, „3–6 %") ist optimistischer als die vom
  Reviewer unabhängig gemessene Streuung (235,9–245,9 ms, engster Median nur 1,6 % unter dem
  250-ms-Ziel) – CI-Flakiness-Risiko nicht benannt.
- **T-4 (korrigierte Fassung, ersetzt den ursprünglichen Erstbefund vollständig):** Der ursprüngliche
  Vorwurf, das gemessene Aggregat sei unvollständig, weil Vorperioden- und Top-N-Fetch fehlten, entfällt
  – Matrix §7 verlangt sie in der dritten Pflichtmessung nicht (siehe Abschnitt „Korrektur zu Befund
  I-2"). Nicht blockierend bestehen bleibt: `verteilungNachUnterkategorie` wird nicht mitgemessen (O(n),
  vernachlässigbar); die gemessene Kombination Jahres-Monatsverlauf + Juni-Tagesansicht tritt in der
  echten Ansicht nie gemeinsam auf, was aber konservativ (nicht zulasten der Aussagekraft der Messung)
  ist. Kein Handlungsbedarf.
- **T-5:** Der schwierige Fall von I-3 (Wechsel zwischen zwei Kategorien, die beide Unterkategorien
  besitzen) ist nicht getestet; `AuswertungsFilterkontextTests.swift:131` mutiert im Testaufbau selbst
  `unterkategorieID` direkt – modelliert also das durch Invariante 13 verbotene Muster.
- **T-6:** Kein Test für Determinismus bei Summengleichstand (= I-7).
- **T-7:** Teilmonate an Zeitraumrändern (`yearToDate`, `letzte365Tage`, mehrmonatig benutzerdefiniert)
  bei `monatsverlauf`/`tagesansicht` ungetestet – möglicher Off-by-one-Ort.
- **T-8:** Leerzustand von `verteilungNachKategorie([])`/`verteilungNachUnterkategorie([], …)` nicht
  direkt getestet.
- **T-9:** `ReferenzbestandGeneratorTests.testDeterminismus` prüft nur `id`/`betrag`/`datum`, nicht
  Kategorie-/Unterkategorie-/Händler-/Herkunft-Zuordnung – eine Verschiebung nur dieser Felder bliebe
  unentdeckt und würde den Fixture-Store still entkoppeln (verstärkt T-1).
- **T-10:** `testVergleichszeitraumBeiJahreswechselIstKorrekt` verlässt sich unausgesprochen auf
  `DatePicker`-Verhalten bei Ausführung im Januar; potenziell mehrdeutige Textselektion im Picker.

**Positiv hervorzuheben** (Einordnung der Kritik): Tie-Break/`limit`-Grenzfälle,
Zeitraum-Prädikat-Äquivalenz inkl. Papierkorb-Zweig, dreistufige Whitespace-Volltext-Abdeckung, alle
sieben K11-Zeitraumarten, Vorperiode-== 0-Fall, Monats-/Tageslücken als Nullwerte, echter
Jahreswechsel-K11-Test über die Oberfläche, ungültiger benutzerdefinierter Zeitraum, Leerzustände in
den Auswertungen inkl. dokumentiertem Lazy-List-Fallstrick sind alle solide abgedeckt.

### Scope-Prüfung

**Keine unzulässige Scope-Ausweitung.** Keine P10/CloudKit/P8-Wiederholungslogik-Änderungen, kein
app-weit geteilter Filterzustand, keine neuen Diagrammtypen/Budgets/CSV-Export, keine
Zahlungsquelle-als-Diagramm, keine SQL-Vorfilterung über Papierkorb+Zeitraum hinaus, keine
Vertrags-/Signaturänderungen. **Grenzfall zur Meldung:** Der neue Standard-Zeitraum der Ausgabenliste
(I-1) ist eine im Code, aber nicht in der Akzeptanzmatrix beschlossene Produktverhaltensänderung.

### Persistenz-/Performance-Bewertung *(korrigiert, siehe Abschnitt „Korrektur zu Befund I-2")*

**Messmethodentreue zu Matrix §7 vollständig gegeben** (Warm-up, Container-Öffnen außerhalb der
Messung, fünf Läufe, Median/Min/Max, harter Fehlschlag) – **und die gemessene Aggregat-Zusammensetzung
entspricht ebenfalls dem Vertragstext von §7** (vgl. I-2/T-4, korrigiert): Die dritte Pflichtmessung
verlangt wörtlich nur `suchen(...)` plus `Auswertung`-Berechnung, nicht Vorperioden- oder Top-N-Fetch.
Alle drei Pflichtmessungen sind erfüllt und vom Reviewer selbst nachgemessen. Beide K14-Optimierungen
(JSON-freies Mapping, Sortier-Vorextraktion) sind semantisch verlustfrei verifiziert. Verbleibender
Kostentreiber außerhalb des Vertragsumfangs: `monatsverlauf`/`tagesansicht` sind O(Monate/Tage × n)
statt eines einzelnen Gruppierungsdurchlaufs – bei der knappen Marge des Jahres-Aggregats (T-3) sowie
für den ~620-ms-Bildschirmaufbau bei Mehrmonatszeiträumen (I-2) relevant, aber kein Vertragsbruch.

### Verbleibendes Risiko (auch nach Behebung der obigen Punkte)

- Boundary-Semantik des Zeitraum-Prädikats bei einem `datum` abseits exakter UTC-Mitternacht (über
  bekannte Schreibpfade unerreichbar, aber nicht durch eine Zusicherung erzwungen).
- K14-Nachweis bleibt Mac-Debug-Build-basiert, kein Gerätemesswert (K14 selbst ordnet Kaltstart P11 zu).
- UI-Befunde (I-1, I-3, I-5, I-6) beruhen auf Codeanalyse/SwiftUI-Kontrakt, nicht auf einem
  Simulatorlauf des Reviewers (Prüfkette/537 Tests wurden dagegen selbst ausgeführt).
- `gesamtsummeCent` addiert `Int64` ohne Überlaufprüfung (praktisch unerreichbar bei 25.000 Ausgaben,
  formal aber abweichend von der eigenen Präzisierung).
- Swift Charts ist neu im Projekt und nur auf Identifier-/Legendentext-Ebene getestet, nicht auf
  inhaltliche Diagrammkorrektheit.

## Korrektur zu Befund I-2 (vor jeder Nachbesserung, keine neue Gesamtprüfung)

Nach Vorlage von Runde 1 hat der Hauptagent den Code selbst gegen Befund I-2 geprüft und dem
Reviewer einen konkreten Tatsachenwiderspruch vorgelegt: `AuswertungenAnsicht.swift:443–447` startet
vier `async let`-Aufrufe (nicht drei), und `SwiftDataSpeicher` ist ein `actor`
(`SwiftDataSpeicher.swift:17`) – ob daraus tatsächlich serielle Ausführung folgt, hängt davon ab, ob
`suchen(...)` innere Suspensionspunkte besitzt, nicht von der bloßen Existenz von `async let`. Der
Reviewer wurde gebeten, dies gezielt am Code zu klären, seine externe Messung neu zu bewerten, den
K14-Vertragsumfang aus Matrix §7 explizit von einer möglichen UX-Empfehlung zu trennen, und – falls
nötig – neu zu messen. Scope dieser Nachprüfung: ausschließlich I-2 und der davon abhängige Teil von
T-4; alle übrigen Befunde wurden ausdrücklich nicht erneut aufgerollt.

**Ergebnis, geteilt:**

- **Technisch bestätigt:** Die vier `async let`-Aufrufe werden auf dem gemeinsamen
  `SwiftDataSpeicher`-Actor tatsächlich **seriell** abgearbeitet. `suchen(...)`
  (`AusgabeRepository+SwiftDataSpeicher.swift:101–184`) und `alle(einschliesslichArchivierter:)`
  (`SwiftDataSpeicher.swift:211–220`) enthalten keinen einzigen inneren `await`-Suspensionspunkt;
  Swifts Default-Actor-Executor ist seriell und nicht präemptiv, also läuft jeder Aufruf ungeteilt bis
  zum Ende, bevor der nächste an die Reihe kommt. Empirisch belegt durch ein eigenes Messprogramm des
  Reviewers (Container/Fixture-Store, Warm-up + 5 Läufe wie Matrix §7): eine Variante mit echtem
  `async let`-Block (V1, Median 612–636 ms über drei Läufe) und eine Variante mit strikt
  sequentiellem `await` (V2, Median 609–647 ms) liegen innerhalb der Messstreuung (0,2–1,7 %
  Abweichung) – bei echter Nebenläufigkeit müsste V1 deutlich unter V2 liegen. Der ursprüngliche
  Einwand des Nutzers, die Aufrufe liefen nebenläufig, trifft nach dieser Messung nicht zu.
- **Vertraglich zurückgenommen:** Die Einstufung von I-2 als **K14-Blocker**. Matrix §7 definiert genau
  drei Pflichtmessungen; die dritte („volles Auswertungsaggregat eines Kalenderjahres") umfasst wörtlich
  „`suchen(...)` ohne `limit` inklusive Mapping plus vollständige `Auswertung`-Berechnung" – weder
  Vorperioden- noch Top-N-Fetch sind dort genannt, Letzterer hat mit der zweiten Pflichtmessung ein
  eigenes, getrenntes Budget. Der vom Reviewer ursprünglich zitierte Satz aus der §7-Präambel („…das
  für die Person tatsächlich spürbare Ergebnis…") definiert die Grenze einer **einzelnen** Messung
  (Mapping/Aggregation dürfen nicht ausgeklammert werden), kein Budget für den gesamten
  Bildschirmaufbau. Diese Lesart war eine Überdehnung des Matrixtextes. **Alle drei Pflichtmessungen
  sind nach dem geschriebenen Vertrag erfüllt** (vom Reviewer selbst nachgemessen: 12,9 ms / 14,9 ms /
  234–246 ms). Kein K14-Vertragsbruch, kein `REPLAN`-Anlass.
- Zusätzlicher Messwert des Reviewers, der die Dringlichkeit weiter relativiert: Im **Standardzeitraum**
  `.aktuellerMonat` (der Default beim Öffnen der Auswertungen) ist der vollständige Bildschirmaufbau in
  ~62 ms fertig; die ~620 ms treten nur bei bewusster Wahl eines mehrmonatigen Zeitraums auf.
- Der Reviewer hat außerdem eine eigene Unschärfe im Erstbefund eingeräumt: Seine erste Messung hatte
  bereits korrekt um den `async let`/`await`-Block selbst gemessen (nicht durch Addition serieller
  Einzelaufrufe, wie in der Nachprüfungsanfrage unterstellt) – der Bericht hatte diese Methodik jedoch
  nicht offengelegt und die Serialisierung nur behauptet statt belegt. Das war der berechtigte
  Angriffspunkt; er ist mit der Nachmessung (V1 ≈ V2) geschlossen.

**Unverändert blockierend bleiben:** I-1, I-3, I-4/T-2, T-1 – von dieser Nachprüfung nicht berührt.

## Disposition je Befund (CLAUDE.md §8)

CLAUDE.md §8 („Akzeptanzmatrix und gebündelte Nachbesserung") legt fest: „Nach einem vollständigen
Opus-Review werden alle Befunde zuerst in einem einzigen Fix-Commit gebündelt." Der dort anschließend
genannte Maßstab für eine Zurückstellung als Folgearbeit („Datenverlust, Sicherheitsrisiko,
Architekturbruch, Scope-Bruch oder eine unerfüllte explizite Anforderung" als Gegenausnahme) gilt
seinem Wortlaut nach für **neue Befunde einer Nachprüfung**, nicht für Befunde des Erstbefunds selbst.
Für die 23 Befunde dieses Erstbefunds (I-1 bis I-13, T-1 bis T-10) gilt daher als Ausgangspunkt: alle
werden gebündelt, sofern kein konkreter Grund dagegensteht. Ein Grund wird hier nur akzeptiert, wenn er
sich entweder auf eine bereits bestehende Projektregel stützt oder die Entscheidung ausdrücklich dem
Benutzer zugewiesen wird – nicht durch ein unkommentiertes „Mindestumfang".

Ergebnis dieser Prüfung: Für **keinen** der 23 Befunde ergibt sich ein tragfähiger Grund, ihn als
Erstbefund-Folgearbeit zurückzustellen oder die Entscheidung dem Benutzer zuzuweisen. 22 der 23 Punkte
sind kleine, lokal begrenzte Code-/Test-Fixes oder reine Dokumentationsergänzungen, jeweils reversibel
und ohne neue produktseitige Architektur- oder UX-Entscheidung (CLAUDE.md §13 erlaubt hier
eigenständige Umsetzung durch den Hauptagenten). Einzige Ausnahme ist **I-11**: Der technisch
wirksame Fix erfordert ein zusätzliches, internes SwiftPM-Target (siehe Verifikation unten) – eine
Änderung an der Paketstruktur nach ADR-010. Da sie jedoch weder die beiden öffentlichen
Bibliotheksprodukte noch deren Abhängigkeiten verändert, rein intern und ohne Weiteres reversibel ist,
bleibt sie ebenfalls im Rahmen einer „kleinen technischen Implementierungsdetails"-Entscheidung nach
CLAUDE.md §13; sie wird zusätzlich kurz in `docs/architecture/projektstruktur.md` vermerkt. Einzige
tatsächliche Folgearbeit betrifft keinen der 23 nummerierten Befunde, sondern eine in I-2 nur
miterwähnte, darüberhinausgehende Leistungsoptimierung (siehe unten).

| Befund | Art | Disposition |
|---|---|---|
| I-1 | Code-Fix | **Fix-Commit** – `filterIstAktiv`/Leerzustandstext korrigieren; Matrix-Nachtrag für den Standardzeitraum-Entscheid |
| I-2 (Blocker-Einstufung, Runde 1) | – | **Entfällt nach Korrektur** – siehe Abschnitt „Korrektur zu Befund I-2" |
| I-2(i) Matrix-§7-Textinkonsistenz | Doku-Korrektur | **Fix-Commit** – „größte Einzel-Ausgaben" aus Messung 3 entfernen, Matrix-Versionsbump v1.2→v1.3 |
| I-2(ii) ~620-ms-Bildschirmaufbau | Doku | **Nur zu dokumentieren** – bekannte Einschränkung in `persistenz-schema.md` |
| I-3 | Code-Fix | **Fix-Commit** – `mitUnterkategorie(...)`-Methode statt Direktbindung; Ladekoordinator für `unterkategorienLaden(fuer:)` |
| I-4 / T-2 | Test-Ergänzung | **Fix-Commit** – Regressionstest zu Invariante 6 (Vorschau-Termine) |
| I-5 | Code-Fix | **Fix-Commit** – `mitKategorie(nil, …)` in `.gewaehlterMonat`/`.benutzerdefiniert` ergänzen |
| I-6 | Code-Fix | **Fix-Commit** – vorbehaltlich eigener Simulator-Verifikation durch den Hauptagenten vor dem Fix; kleine, reversible UI-Entscheidung (CLAUDE.md §13). Bestätigt sich der Verdacht nicht, entfällt der Punkt ersatzlos – dies wird im Fix-Commit-Bericht vermerkt, keine gesonderte Rückfrage nötig |
| I-7 | Code-Fix | **Fix-Commit** – Tie-Break über `kategorieID.uuidString`/`unterkategorieID?.uuidString` |
| I-8 | Code-Fix | **Fix-Commit** – totes `alleKategorien`-State entfernen |
| I-9 | Doku-Korrektur | **Nur zu dokumentieren** – `persistenz-schema.md` Zeilen 49–54 an `ausBestandsdaten(...)` anpassen |
| I-10 | Doku-Korrektur | **Nur zu dokumentieren** – `normalisierterVolltext(_:)` in `repository-vertraege.md` ergänzen |
| I-11 | Code-Fix (Package-Struktur) | **Fix-Commit – korrigierter Wirkmechanismus, siehe Prüfung unten.** Ein bloßer Ordner-Move nach `Sources/AusgabenDomain/Testunterstuetzung/` bliebe wirkungslos, da SwiftPM-Targetgrenzen durch das Top-Level-Verzeichnis unter `Sources/`, nicht durch Unterordner, bestimmt werden – die Datei bliebe Teil des Targets `AusgabenDomain` und damit des gleichnamigen Library-Produkts, das die App linkt. Tatsächlicher Fix: neues, in `products:` **nicht** aufgeführtes SwiftPM-Target (z. B. `AusgabenTestunterstuetzung`), das von `AusgabenDomain` abhängt; `AusgabenDomainTests` und `AusgabenPersistenzTests` hängen von diesem neuen Target ab statt den Generator aus `AusgabenDomain` zu beziehen. Da weder `AusgabenDomain` noch `AusgabenPersistenz` (die beiden von der App gelinkten Produkte) von diesem neuen Target abhängen, wird es nicht mehr in die App gelinkt. Kurze Ergänzung in `docs/architecture/projektstruktur.md` (neues internes Target, keine Änderung an den beiden öffentlichen Produkten oder an ADR-010 selbst) |
| I-12 | Doku | **Nur zu dokumentieren** – Eintrag „Verbleibendes Risiko" ergänzen; kein aktueller Fehlaufruf, kein Code-Fix erforderlich |
| I-13 | Code-Fix | **Fix-Commit** – echte `gueltigeUnterkategorienIDs` aus geladenen Stammdaten übergeben (Entscheidung 15) |
| T-1 | Test-Ergänzung | **Fix-Commit** – Trefferzahl-Assertions in allen drei K14-Tests |
| T-3 | Doku | **Nur zu dokumentieren** – Marge und CI-Flakiness-Risiko in `persistenz-schema.md` explizit benennen |
| T-4 (korrigierte Fassung) | – | **Entfällt / kein Handlungsbedarf** – verbleibende Restpunkte sind laut Reviewer vernachlässigbar bzw. konservativ |
| T-5 | Test-Ergänzung | **Fix-Commit** – Test für Wechsel zwischen zwei unterkategorienhaltigen Kategorien; direkte Mutation in `AuswertungsFilterkontextTests.swift:131` bereinigen |
| T-6 | Test-Ergänzung | **Fix-Commit** – Determinismus-Test zu I-7 |
| T-7 | Test-Ergänzung | **Fix-Commit** – Randmonate/Teilmonate bei `monatsverlauf`/`tagesansicht` |
| T-8 | Test-Ergänzung | **Fix-Commit** – Leerzustand von `verteilungNachKategorie([])`/`verteilungNachUnterkategorie([], …)` |
| T-9 | Test-Ergänzung | **Fix-Commit** – `testDeterminismus` auf alle Felder erweitern (zusammen mit T-1) |
| T-10 | Test-Fix | **Fix-Commit** – Datumsabhängigkeit/mehrdeutige Picker-Selektion beheben |
| *(aus I-2 abgeleitet, kein eigener Befundcode)* `monatsverlauf`/`tagesansicht` von O(Monate/Tage × n) auf einen Gruppierungsdurchlauf umstellen | Optimierung | **Ausdrücklich als Folgearbeit zurückgestellt.** Begründung (kein Matrix-§9-Bezug – dieser Punkt betrifft die Swift-seitige Aggregationslogik, nicht die dort behandelte SQL-Vorfilterung einzelner Felder): (1) kein eigener, nummerierter Erstbefund, sondern nur eine im Fließtext von I-2 genannte mögliche Verbesserung; (2) K14 ist laut Korrektur zu I-2 bereits ohne diese Optimierung erfüllt; (3) keine Stelle der Akzeptanzmatrix verlangt diese konkrete algorithmische Umsetzung – es handelt sich um eine über die geschriebene P9-Anforderung hinausgehende Verbesserung, nicht um die Behebung eines unerfüllten Vertragspunkts |

**Verifikation zu I-11 (Hauptagent, gegen den aktuellen Repository-Stand):** `Package.swift` führt genau
zwei Bibliotheksprodukte, `AusgabenDomain` und `AusgabenPersistenz`; `Ausgaben.xcodeproj/project.pbxproj`
zeigt, dass das App-Target ausschließlich diese beiden `productRef`-Paketprodukte linkt. Ein neues,
nicht als Produkt exportiertes Target, das nur von den beiden Test-Targets abhängt, wird dadurch
nachweislich nicht in die App gelinkt – ein reiner Ordner-Move dagegen bliebe wirkungslos, da SwiftPM
keine Unterordner-basierte Feingranularität innerhalb eines Targets kennt. I-11 bleibt damit ein
valider Befund; die „oder gleichwertig"-Klausel aus Matrix-Entscheidung 10 deckt den jetzigen Zustand
nicht, weil deren einziges genanntes Kriterium („damit … beide Testziele ihn nutzen können") zwar
erfüllt ist, das eigentliche Ziel der Fundstelle „Testunterstuetzung" – Ausschluss aus dem
Auslieferungsprodukt – aber nicht.

## Entscheidung

Status nach Runde 1 (inklusive der Korrektur zu I-2): **`REVISION_REQUIRED`**.

## Abschließender Fixumfang und Nachprüfumfang

**Fix-Commit-Umfang (gebündelt, CLAUDE.md §8):**

- **Code-/Test-Änderungen (16 Befunde):** I-1, I-3, I-4/T-2, I-5, I-6, I-7, I-8, I-11 (neues,
  produktfernes SwiftPM-Target statt Ordner-Move – siehe Verifikation oben), I-13, T-1, T-5, T-6, T-7,
  T-8, T-9, T-10.
- **Reine Dokumentationsänderungen, im selben Commit (6 Befunde):** I-2(i) (Matrix-§7-Bereinigung,
  Versionsbump), I-2(ii), I-9, I-10, I-12, T-3.

I-2(i) ist eine Matrixtext-Korrektur ohne Code- oder Testauswirkung und zählt daher zu den
Dokumentationsänderungen, nicht zu den Code-/Test-Änderungen.

**Zurückgestellt:** ausschließlich die aus I-2 abgeleitete, über den K14-Vertrag hinausgehende
`monatsverlauf`/`tagesansicht`-Leistungsoptimierung – kein eigener nummerierter Erstbefund, K14 bereits
erfüllt, keine explizite P9-Anforderung (Begründung siehe Tabelle oben, ohne Matrix-§9-Bezug).

**Entfallen:** die ursprüngliche Blocker-Einstufung von I-2 (Runde 1) sowie die ursprüngliche,
unvollständige Fassung von T-4 – beide durch die Korrektur ersetzt.

**Anschließender, gezielter Nachprüfungsumfang (Runde 2, nach Abschluss des Fix-Commits):**
ausschließlich die im Fix-Commit tatsächlich behobenen, oben als „Fix-Commit" disponierten Befunde
sowie Regressionen, die dieser Fix-Commit selbst verursacht – keine erneute Gesamtprüfung.

## Durchgeführte Nachbesserung (Fix-Commit)

Alle 22 disponierten Befunde wurden wie oben festgelegt in einem einzigen, gebündelten Fix-Commit
umgesetzt. Nachfolgend die tatsächlich vorgenommenen Änderungen je Befund; **dies ist noch kein
Runde-2-Endurteil** – die gezielte Nachprüfung dieser Änderungen bleibt Aufgabe des ursprünglichen
Opus-Reviewers (siehe „Anschließender, gezielter Nachprüfungsumfang" oben).

### I-6 – Simulatorbefund

Der Verdacht bestand aus zwei Teilen; beide wurden **tatsächlich am Simulator** (nicht nur aus dem
Code geschlossen) geprüft, mit einem eigenen, danach wieder entfernten Probe-UI-Test:

- **Nicht bestätigt:** Ein einmal gewählter Monat/benutzerdefinierter Zeitraum lässt sich über den
  Picker erneut öffnen. SwiftUI löst den `Picker`-Setter beim erneuten Tap auf dieselbe
  `ZeitraumOption` entgegen der ursprünglichen Vermutung doch erneut aus.
- **Bestätigt:** Die Sheets (`GewaehlterMonatAuswahl`/`BenutzerdefinierterZeitraumAuswahl` und ihre
  `Auswertungen`-Pendants) initialisieren beim erneuten Öffnen tatsächlich immer mit „heute" statt mit
  dem zuvor übernommenen Wert – reproduziert mit einem gezielten Probe-Test (Zeitraum auf März stellen,
  über einen Umweg über „Kalenderjahr" erneut auf „Anderer Monat" wechseln, Auswahlzustand der
  Monat-Liste prüfen: Der aktuelle Kalendermonat war ausgewählt, nicht März).

Behoben durch einen zusätzlichen `bestehenderWert: Auswertungszeitraumart`-Parameter an allen vier
betroffenen Sheet-Initialisierern (je zwei in `AusgabenListeFilterleiste.swift` und
`AuswertungenAnsicht.swift` – bewusst dupliziert statt geteilt, Entscheidung 3), der bei bereits
passender Zeitraumart deren Jahr/Monat bzw. Start-/Enddatum übernimmt, sonst weiterhin auf „heute"
zurückfällt. Beide Zeitraumarten sind in `AuswertungenAnsicht.swift` durch neue, am Simulator grün
laufende UI-Tests abgedeckt (erneute Auswahl **und** Initialisierung mit dem bestehenden Wert).

### Nachbesserung Runde 2: Sheet-Defekt in `AusgabenListeFilterleiste` behoben (unerfüllte F-20/P9-Anforderung)

In Runde 1 wurde ein zunächst als „außerhalb des Scopes" eingestufter Befund gemeldet: Das „Anderer
Monat"/„Benutzerdefiniert"-Sheet präsentierte sich in der Ausgabenliste (`AusgabenListeFilterleiste`)
über mehrere isolierte Testläufe hinweg reproduzierbar **nie** – der Picker-Tap wurde nachweislich
zugestellt, die Zeitraumanzeige blieb aber auf „Aktueller Monat". Da dies eine unerfüllte, explizite
F-20/P9-Anforderung ist (Zeitraum-Picker mit „Anderer Monat"/„Benutzerdefiniert"), wurde die Rückstufung
als Folgearbeit zurückgenommen und der Defekt in Runde 2 tatsächlich behoben.

**Ursache:** Zustand (`@State zeigeMonatsauswahl`/`zeigeBenutzerdefiniertenZeitraum`) und die beiden
`.sheet(isPresented:)`-Modifier lagen auf dem `Group`, das den gesamten Inhalt von
`AusgabenListeFilterleiste` bildet – einer Kindview, die als Inhalt einer `Section` innerhalb der
`List` von `AusgabenListeAnsicht` eingebettet ist. Genau diese Kombination (Sheet-Präsentation auf
einem als `List`/`Section`-Inhalt verschachtelten Kindview-`Group`) präsentierte in der Praxis nie ein
Sheet. Das strukturell identische `AuswertungenAnsicht` funktionierte dagegen zuverlässig, weil dort
Zustand und `.sheet(isPresented:)` direkt auf der äußeren `List` liegen, nicht auf einem verschachtelten
Kindview.

**Fix:** Zustand und Präsentation wurden aus `AusgabenListeFilterleiste` in den Aufrufer
(`AusgabenListeAnsicht`) ausgelagert – `zeigeMonatsauswahl`/`zeigeBenutzerdefiniertenZeitraum` sind jetzt
`@Binding`-Parameter der Filterleiste, die beiden Sheets werden direkt auf der `List` von
`AusgabenListeAnsicht` präsentiert, exakt wie im bereits funktionierenden `AuswertungenAnsicht`.
`GewaehlterMonatAuswahl`/`BenutzerdefinierterZeitraumAuswahl` (weiterhin in
`AusgabenListeFilterleiste.swift` definiert) sind dafür von `private` auf intern sichtbar gesetzt.

**Dauerhafte Tests** in `AusgabenListeFilterUITests.swift`:
`testAndererMonatSheetPraesentiertUebernimmtUndFiltertKorrekt` und
`testBenutzerdefiniertSheetPraesentiertUebernimmtUndFiltertKorrekt` decken je vollständig ab:
erstmaliges Öffnen (Sheet erscheint tatsächlich), Übernehmen eines Werts, die dadurch tatsächlich
veränderte Zeitraumanzeige **und** Filterwirkung (eine zuvor unsichtbare Ausgabe wird sichtbar, eine
zuvor sichtbare verschwindet), erneutes Öffnen und Initialisierung mit dem bestehenden Wert. Beide Tests
liefen am Simulator wiederholt grün.

### Nachbesserung Runde 2: I-13-Drill-down gegen veraltete asynchrone Ergebnisse abgesichert

Der in Runde 1 neu eingeführte `drillDown(in:)` (I-13, echte `gueltigeUnterkategorienIDs` statt `[]`)
lädt die Unterkategorien der Zielkategorie asynchron, bevor er den Filterkontext setzt – ohne
Generationsschutz konnte ein für eine ältere Kategorie gestarteter, aber erst danach abgeschlossener
Aufruf einen inzwischen durch einen neueren Kategorie-Tap, einen Zeitraumwechsel oder den Rücksprung
„alle Kategorien" gesetzten Zustand wieder überschreiben.

**Fix:** Ein eigener `drillDownLadekoordinator` (`Ladekoordinator`, dasselbe bereits unabhängig
getestete Muster wie an anderer Stelle der App) wird sowohl von `drillDown(in:)` selbst als auch von der
neuen Methode `kategorieZuruecksetzen()` verwendet. `kategorieZuruecksetzen()` bündelt
`filterkontext.mitKategorie(nil, …)` mit einem `neuerDurchlauf()`-Aufruf und ersetzt damit **alle**
bisherigen direkten `mitKategorie(nil, gueltigeUnterkategorienIDs: [])`-Aufrufe: den „Zurück"-Button,
alle fünf direkten Zeitraumarten und beide Zeitraum-Sheet-Callbacks. Jede dieser konkurrierenden
Zustandsänderungen invalidiert dadurch einen eventuell noch laufenden Kategorie-Ladevorgang; `drillDown`
selbst verwirft sein Ergebnis, sobald `istAktuell()` nach dem `await` `false` liefert.

**Dauerhafte Tests** in `AuswertungenUITests.swift`:
`testSchnellerKategorienwechselZeigtNurZuletztGewaehlteKategorie` (schneller Wechsel Lebensmittel→Wohnen,
adaptiv für beide Zeitpunkte des zweiten Taps – Drill-down bereits angewendet oder nicht),
`testZeitraumwechselDirektNachKategorieTapSetztDrillDownZurueck` (Zeitraumwechsel unmittelbar nach dem
Kategorie-Tap) und `testRuecksprungGefolgtVonSofortigemErneutenDrillDown` (Rücksprung, unmittelbar
gefolgt von einem erneuten Drill-down in dieselbe Kategorie). Der `auswertungen.kategorien.zurueck`-
Button existiert erst nach angewendetem Drill-down; „vor Abschluss auf alle Kategorien zurück" ist für
die Rücksprung-Aktion selbst deshalb UI-strukturell nicht erreichbar – der dritte Test deckt stattdessen
die nächstliegende, tatsächlich reproduzierbare Variante ab. Alle drei Tests liefen am Simulator
wiederholt grün (nach einer Korrektur wegen des bereits bekannten Fallstricks „Lists sind lazy": eine
zweite Kategorie-Zeile mit kleinerer Summe kann außerhalb des sichtbaren Bereichs liegen, und ein
bereits angewendeter Drill-down verschiebt den `List`-Scrollversatz).

### Zuordnung Befund → Änderung

| Befund | Änderung |
|---|---|
| I-1 | `AusgabenListeAnsicht.swift`: Leerzustandstext hängt jetzt von einer unabhängig vom `filterkontext` ermittelten Existenzprüfung (`gibtEsUeberhauptAusgaben`) ab, nicht mehr vom Vergleich mit dem Standardfilter. Matrix-Nachtrag (Entscheidung 4a). Neuer UI-Test. |
| I-3/T-5 | `AuswertungsFilterkontext.mitUnterkategorie(_:)` ersetzt die direkte Feldbindung in `AusgabenListeFilterleiste`; `unterkategorienLaden(fuer:)` erhält einen `Ladekoordinator`-Generationsschutz. Domain-Test für `mitUnterkategorie`, bereinigte Direktmutation in `AuswertungsFilterkontextTests.swift:131`, neuer UI-Test für schnellen Kategoriewechsel zwischen zwei Kategorien mit eigenen Unterkategorien. |
| I-4/T-2 | Neuer Regressionstest `AuswertungVorschauInvarianteTests` (Invariante 6). |
| I-5 | Beide Zeitraum-Sheet-Callbacks in `AuswertungenAnsicht.swift` setzen jetzt ebenfalls `mitKategorie(nil, …)`. Neuer UI-Test. |
| I-6 | Siehe Abschnitt oben. |
| I-7/T-6 | Deterministischer Tie-Break (`kategorieID`/`unterkategorieID?.uuidString`) in `Auswertung.verteilungNachKategorie`/`verteilungNachUnterkategorie`. Zwei neue Domain-Tests (Einfügereihenfolge vorwärts/rückwärts). |
| I-8 | Totes `alleKategorien`-State in `AuswertungenAnsicht.swift` entfernt. |
| I-11 | Neues SwiftPM-Target `AusgabenTestunterstuetzung` (nicht in `products:`), `ReferenzbestandGenerator.swift` dorthin verschoben; nur `AusgabenDomainTests`/`AusgabenPersistenzTests` hängen davon ab. `docs/architecture/projektstruktur.md` ergänzt. |
| I-13 | `AuswertungenAnsicht.drillDown(in:)` lädt die echten Unterkategorien der Zielkategorie, statt `[]` zu übergeben. Runde 2: zusätzlich gegen veraltete asynchrone Ergebnisse abgesichert – siehe Abschnitt oben. |
| T-1 | Alle drei `AuswertungsPerformanceTests` prüfen zusätzlich eine unabhängig aus dem Referenzbestand per reiner Swift-`filter` vorausberechnete Trefferzahl. |
| T-5 | Siehe I-3. |
| T-6 | Siehe I-7. |
| T-7 | Zwei neue `AuswertungTests`-Fälle: Teilmonate an Zeitraumrändern bei `monatsverlauf`/`tagesansicht`. |
| T-8 | Zwei neue `AuswertungTests`-Fälle: Leerzustand von `verteilungNachKategorie([])`/`verteilungNachUnterkategorie([], …)`. |
| T-9 | `ReferenzbestandGeneratorTests.testDeterminismus` erweitert um Kategorie-/Unterkategorie-/Händler-/Herkunft-/Notiz-Zuordnung. |
| T-10 | `testVergleichszeitraumBeiJahreswechselIstKorrekt`: Datumsarithmetik für den Januar-Grenzfall dokumentiert, Monatsauswahl über eine auf Eindeutigkeit geprüfte Textselektion statt eines ungeprüften ersten Treffers. |
| I-2(i) | `p9-akzeptanzmatrix.md` §7: „größte Einzel-Ausgaben" aus der dritten Pflichtmessung entfernt; Versionsbump 1.2 → 1.3. |
| I-2(ii) | `persistenz-schema.md`: ~620-ms-Mehrmonats-Bildschirmaufbau als bekannte Einschränkung dokumentiert. |
| I-9 | `persistenz-schema.md` Zeilen 49–54 korrigiert (`ausBestandsdaten(...)` statt des seit `44be275` entfernten JSON-Rundlaufs). |
| I-10 | `repository-vertraege.md`: `normalisierterVolltext(_:)`-Vertrag ergänzt. |
| I-12 | `persistenz-schema.md`: „Verbleibendes Risiko"-Eintrag zu `Ausgabe.ausBestandsdaten(...)`. |
| T-3 | `persistenz-schema.md`: nachgemessene Marge (235,9–245,9 ms, engster Median 1,6 % unter Zielwert) und CI-Flakiness-Risiko explizit benannt. |

### Ausgeführte Tests

- Gezielte Domain-/Persistenztests der betroffenen Suiten (`swift test --filter ...`): grün.
- Vollständige lokale Prüfkette `scripts/pruefen.sh` (Formatprüfung, Build, `swift test --no-parallel`,
  Architekturprüfung): grün, **545 Tests in 79 Suiten** (Erstbefund-Basislinie: 537 Tests/78 Suiten;
  +8 Testfälle durch diese Nachbesserung, siehe Zuordnungstabelle oben).
- Gezielte UI-Tests (neue/geänderte Fälle zu I-1, I-3/T-5, I-5, I-6, I-13, T-10) gegen den
  iOS-26.5-Simulator (`iPhone 17`), einzeln und gebündelt seriell (`-parallel-testing-enabled NO`)
  mehrfach grün, u. a.: `testAusgabenlisteZeigtGefiltertenLeerzustandBeiAusgabeAusserhalbDesStandardzeitraums`,
  `testSchnellerKategoriewechselZwischenZweiKategorienMitEigenenUnterkategorienZeigtNurPassendeUnterkategorien`,
  `testZeitraumwechselAufAnderenMonatUndBenutzerdefiniertSetztDrillDownZurueck`,
  `testAndererMonatErneuteAuswahlUndInitialisierungMitBestehendemWert`,
  `testBenutzerdefiniertErneuteAuswahlUndInitialisierungMitBestehendemWert`,
  `testVergleichszeitraumBeiJahreswechselIstKorrekt` (überarbeitet). Runde 2 zusätzlich:
  `testAndererMonatSheetPraesentiertUebernimmtUndFiltertKorrekt`,
  `testBenutzerdefiniertSheetPraesentiertUebernimmtUndFiltertKorrekt` (Sheet-Defekt),
  `testSchnellerKategorienwechselZeigtNurZuletztGewaehlteKategorie`,
  `testZeitraumwechselDirektNachKategorieTapSetztDrillDownZurueck`,
  `testRuecksprungGefolgtVonSofortigemErneutenDrillDown` (I-13-Wettlaufsicherheit). Zur
  Regressionsabsicherung weiterhin grün: `testKreisdiagrammDrillDownZeigtUnterkategorienDerGewaehltenHauptkategorie`
  und `testAusgabenlisteFilterNachKategorieUndZeitraumSchraenktErgebnisEin` (beide unverändert).
- K14-Werte aus dem lokalen `swift test`-Lauf dieser Nachbesserung (Mac-Host, macOS 26.6, Xcode 26.6,
  Apple M1 Pro – nicht die im Abschnitt „P9: K14-Leistungsnachweis" von `persistenz-schema.md`
  dokumentierten vier Referenzläufe, aber dieselbe Messmethode): gefilterte Listenabfrage Median
  13,2 ms, limit-begrenzte Abfrage Median 15,2 ms, Auswertungsaggregat (Kalenderjahr) Median 239,7 ms
  (Min 234,0/Max 248,7 ms) – alle drei Pflichtmessungen weiterhin unter ihrem jeweiligen Zielwert.

**Stand dieses Dokuments:** Fix-Commit abgeschlossen und in `docs/reviews/p9-review.md` dokumentiert.
Eine erste Verifikation des Fix-Commits ergab zwei zusätzliche, hier bereits behobene Punkte: den
Sheet-Defekt in `AusgabenListeFilterleiste` (unerfüllte F-20/P9-Anforderung, siehe Abschnitt
„Nachbesserung Runde 2: Sheet-Defekt…" oben) und die fehlende Wettlaufsicherheit des I-13-Drill-downs
(siehe Abschnitt „Nachbesserung Runde 2: I-13-Drill-down…" oben) – beide durch dieselbe, einzige
gebündelte Commit-Historie abgedeckt (Amend, kein zweiter Commit). Die anschließende gezielte
Opus-Nachprüfung dieses Fixstands ist im folgenden Abschnitt dokumentiert.

## Runde 2 – gezielte Opus-Nachprüfung

Dieser Abschnitt ist von den obigen „Nachbesserung Runde 2: …"-Unterabschnitten (die nur die
*Fixkorrekturen* des Hauptagenten beschreiben) klar zu unterscheiden: Er dokumentiert die
eigenständige, rein lesende Prüfung eines unabhängig gestarteten Opus-Reviewers gegen den fertigen
Fix-Commit.

### Reviewer-Auftrag

Die ursprüngliche Opus-Review-Sitzung aus Runde 1 war technisch nicht fortsetzbar. Gemäß CLAUDE.md §8
(„Nachbesserung und Nachprüfung") wurde daher ein neu gestarteter, rein lesender Opus-Reviewer
beauftragt – ausdrücklich als **gezielte Nachprüfung derselben Runde-1-Befunde**, nicht als neuer,
unabhängig von vorn beginnender Gesamtreview. Übergebener Kontext: der vollständige Erstbericht
(dieses Dokument bis zu diesem Abschnitt), Basis-Commit, Fix-Commit, der vollständige Diff zwischen
beiden sowie die vom Hauptagenten dokumentierten Testläufe. Der Reviewer wurde angewiesen, selbst
Shell-Befehle im Worktree auszuführen (Tests, `git diff`, `git show`, Dateien lesen), keine Dateien zu
ändern und keine Subagents zu starten.

**Geprüfter Stand:** Basis `d3e4ea4` (P9 Schritt 3, main-HEAD vor jedem Review-Fix), Fix-Commit
`cfe4693101abaf7f085cfb6de26d3d7fc9a395a3` (einziger Commit auf Branch `p9-nachbesserung-bundle`,
`d3e4ea4..HEAD`), geprüft im Worktree `.claude/worktrees/p9-fix-bundle`.

**Prüfumfang (wie beauftragt):** alle 22 im Fix-Commit disponierten Runde-1-Befunde (I-1, I-3/T-5,
I-4/T-2, I-5, I-6, I-7/T-6, I-8, I-11, I-13, T-1, T-7, T-8, T-9, T-10 sowie die reinen
Doku-Korrekturen I-2(i), I-2(ii), I-9, I-10, I-12, T-3), der zusätzlich behobene F-20-Sheet-Defekt in
`AusgabenListeFilterleiste`, die I-13-Wettlaufsicherheit (`drillDownLadekoordinator`) sowie
ausschließlich durch diesen Fix-Commit selbst verursachte Regressionen. Ausdrücklich nicht im Scope:
P10/P11, CloudKit, die bereits in Runde 1 zurückgestellte
`monatsverlauf`/`tagesansicht`-Aggregationsoptimierung, jede neue, vom Fix-Commit unabhängige
Gesamtprüfung des restlichen P9-Codes.

### Vom Reviewer selbst ausgeführte Prüfungen

- `bash scripts/pruefen.sh` selbst ausgeführt: Exit 0, 545 Tests/79 Suiten grün, Architekturprüfung
  grün – deckt sich mit der Angabe des Hauptagenten.
- Alle sieben genannten UI-Tests einzeln und seriell am Simulator „iPhone 17" (Xcode 26.6/Build
  17F113) selbst ausgeführt, alle sieben grün: die fünf neuen Runde-2-Tests
  (`testAndererMonatSheetPraesentiertUebernimmtUndFiltertKorrekt`,
  `testBenutzerdefiniertSheetPraesentiertUebernimmtUndFiltertKorrekt`,
  `testSchnellerKategorienwechselZeigtNurZuletztGewaehlteKategorie`,
  `testZeitraumwechselDirektNachKategorieTapSetztDrillDownZurueck`,
  `testRuecksprungGefolgtVonSofortigemErneutenDrillDown`) sowie zwei Regressionstests
  (`testKreisdiagrammDrillDownZeigtUnterkategorienDerGewaehltenHauptkategorie`,
  `testAusgabenlisteFilterNachKategorieUndZeitraumSchraenktErgebnisEin`).
- `git log --oneline d3e4ea4..HEAD` (genau ein Commit), `git status --porcelain` (sauber),
  `git diff d3e4ea4..cfe4693` Datei für Datei gelesen (21 Dateien).
- Eine eigene, außerhalb des Repositories liegende Leistungsmessung (eigenes SwiftPM-Paket, Kopie des
  eingecheckten 25.000-Ausgaben-Fixture-Stores, Warm-up + 5 Läufe wie Matrix §7) zum unten
  beschriebenen Befund N-1.
- Vollständige Aufrufstellen-Audits per `grep`/`awk` (u. a. alle `mitKategorie`-/`mitUnterkategorie`-/
  `kategorieID =`-Aufrufe im gesamten `Ausgaben/`-Baum, `kategorieZuruecksetzen()`-Aufrufstellen,
  `AusgabenTestunterstuetzung` im Xcode-Projekt).

### Geprüfte Befunde – Ergebnis je Fix

Der Reviewer hat **jeden** der 22 disponierten Runde-1-Befunde sowie beide zusätzlichen
Runde-2-Fixes einzeln gegen den tatsächlichen Diff geprüft (nicht nur die Beschreibung des
Hauptagenten übernommen) und für **alle** als tatsächlich und korrekt behoben bestätigt:

- **I-3/T-5, I-4/T-2, I-5, I-6, I-7/T-6, I-8, I-11, T-1, T-7, T-8, T-9, T-10** sowie die reinen
  Doku-Korrekturen **I-2(i), I-2(ii), I-9, I-10, I-12, T-3**: korrekt umgesetzt, Testaussagekraft
  bestätigt (u. a. T-1 nicht mehr vakuös bestehbar, I-4/T-2 kein Tautologie-Test).
- **I-13 + Runde-2-Wettlaufsicherheit:** als „lückenlos verdrahtet" bestätigt. Eigene
  Aufrufstellen-Prüfung: `kategorieZuruecksetzen()` an genau acht Stellen (Zurück-Button, fünf direkte
  Zeitraumarten, zwei Zeitraum-Sheets); im gesamten `Ausgaben/`-Baum existieren nur zwei
  `mitKategorie`-Aufrufe, kein direktes `kategorieID =`. Kein Pfad umgeht die Invalidierung.
- **F-20-Sheet-Defekt (Runde 2):** als behoben und durch eigene Simulatorläufe unabhängig bestätigt.
  Kein Doppel-Trigger; Picker-Setter setzt nur das Präsentationsflag, `dismiss()` setzt die Bindung
  zurück.
- **I-1 (fachliche Logik):** als korrekt bestätigt (Leerzustandstext hängt nicht mehr vom Vergleich
  mit dem Standardfilter ab, Papierkorb-Einträge zählen weiterhin nicht als vorhandene Ausgabe). **Die
  konkrete Umsetzung ist jedoch blockierend – siehe Befund N-1.**

### Blockierender neuer Befund

**N-1 – Der I-1-Fix führt bei jedem Ladevorgang der Ausgabenliste eine unbegrenzte
Volltabellen-Abfrage aus (~800 ms auf dem Referenzbestand).**
Fundstelle: `Ausgaben/AusgabenListe/AusgabenListeAnsicht.swift:254-255`:

```swift
async let existiertUeberhauptEineAusgabe = repositories.ausgaben.suchen(
    AusgabenFilter(), sortierung: .datumAbsteigend, limit: 1)
```

`limit` wird in `AusgabeRepository+SwiftDataSpeicher.swift` nicht in den `FetchDescriptor` gereicht,
sondern erst nach vollständigem Fetch und vollständiger Sortierung in Swift angewendet
(`:141-146`/`:178-181`). Ein `AusgabenFilter()` ohne Zeitraum trifft damit exakt den
Volltabellen-Pfad, den Entscheidung 13/K14 beseitigen sollte. Eigene Messung des Reviewers
(Warm-up + 5 Läufe, M1 Pro, gegen den eingecheckten Fixture-Store): Existenz-Fetch Median **790 ms**
(Release, 770–822 ms) bzw. **874 ms** (Debug, 809–1268 ms), gegenüber Median **20,1 ms** für die
eigentliche gefilterte Listenabfrage – deckt sich mit der im Repository selbst dokumentierten
Vor-K14-Zahl für dieselbe Volltabellen-Materialisierung.

Wirkung: `laden()` awaited dieses Ergebnis vor jedem `@State`-Schreibvorgang – die Liste erscheint
also erst nach ~810 ms statt ~20 ms (Faktor ~40) im Standardfall. `.onChange(of: filterkontext)`
feuert ohne Debounce bei jedem Tastendruck im Volltextfeld; da `SwiftDataSpeicher` ein serieller Actor
ohne innere Suspensionspunkte ist (Runde-1-Korrektur zu I-2), reiht sich pro Tastendruck ein weiterer
Volltabellen-Fetch seriell ein. Die Kosten skalieren mit dem Gesamtbestand, nicht mit dem gewählten
Zeitraum – genau die Eigenschaft, die K14/Entscheidung 13 beseitigen sollte. Kein bestehender Test
deckt den Ladepfad der Ausgabenliste ab; die UI-Tests laufen gegen eine praktisch leere Datenbank.

Einordnung nach CLAUDE.md §8: Der Reviewer stuft dies als neuen, im Fix-Commit selbst verursachten
Blocker ein (unerfüllte explizite K14-Anforderung an genau der Kostenstelle, die dieses Paket bereits
einmal zu einem `REPLAN_REQUIRED` geführt hatte) – ausdrücklich ohne Überdehnung des Matrixtextes
(keine Pflichtmessung aus §7 selbst ist verletzt; blockierend ist der unbeabsichtigte, unbelegte
Regress im Ladepfad).

Vom Reviewer vorgeschlagene Lösungswege: (a) eine eigene, SQL-eingegrenzte Existenzabfrage
(`fetchLimit`/`fetchCount` statt `suchen(...)` mit nachträglichem Swift-`limit`), mit Vertrags- und
Matrix-Nachtrag; (b) minimal die Existenzfrage nur bei tatsächlich leerem gefiltertem Ergebnis stellen
– als alleinige Maßnahme laut Reviewer unzureichend, da bei leerem Filter weiterhin ~800 ms pro
Tastendruck anfielen.

### Nachrangige neue Befunde (nicht blockierend, als Folgearbeit einzuplanen)

- **N-2:** Invariante 1 gilt durch den Existenz-Fetch nicht mehr wörtlich (bewusste, sachlich richtige
  Ausnahme, aber nicht in `p9-akzeptanzmatrix.md` §5 Punkt 1 vermerkt).
- **N-3:** `AusgabenListeFilterleiste.swift:21` `let heute: Kalendertag` ist seit der Sheet-Auslagerung
  eine tote, aber weiterhin übergebene Property.
- **N-4:** `docs/testing/README.md` nennt „sechs" Rücksetzstellen für den Kategorie-Filter; es sind
  tatsächlich acht (Code korrekt, Doku-Zahl falsch).
- **N-5:** Die drei neuen I-13-Wettlauf-UI-Tests belegen laut Reviewer den Wettlaufschutz selbst nicht
  (der `fuerKategorie`-Fetch ist zu schnell für einen UI-Test-Wettlauf) – sie sind wertvolle
  Drill-down-Regressionstests, kein Nachweis der Generationsprüfung. Die Verdrahtung selbst gilt laut
  eigener Aufrufstellen-Prüfung als vollständig belegt.
- **N-6:** `testVerteilungNachKategorieDeterministischBeiGleichstand` kann bei frischen `UUID()`s mit
  p ≈ 1/6 pro Lauf fälschlich bestehen, auch wenn der Tie-Break entfernt würde.
- **N-7:** Die Validierung ungültiger benutzerdefinierter Zeiträume in der Ausgabenliste ist durch den
  Sheet-Fix neu erreichbar geworden, aber nur im Auswertungen-Duplikat getestet.
- **N-8:** Drei `.sheet`-Modifier auf derselben `List` in `AusgabenListeAnsicht`; Abbrechen/Wischen zum
  Schließen der beiden neuen Sheets ist ungetestet.
- **N-9:** `gibtEsUeberhauptAusgaben` startet auf `true`; ein Neunutzer sieht bis Ladeabschluss kurz den
  falschen Leerzustandstext (kosmetisch).
- **N-10:** `anzeige.label.contains("15.")` in vier Benutzerdefiniert-Tests besteht am 15. eines Monats
  vakuös – dieselbe Fehlerklasse, die T-10 im selben Commit an anderer Stelle beseitigt hat.

### Antwort auf die Pflichtfrage „welche Fehler entdecken die aktuellen Tests nicht"

Für den Sheet-Fix: ein nicht zurückgesetztes Präsentationsflag beim Abbrechen, eine Kollision
konkurrierender `.sheet`-Modifier bei einem OS-Update, ein Divergieren des duplizierten
Validierungspfads (N-7). Für den I-13-Ladekoordinator-Fix: eine entfernte oder umgekehrte
`istAktuell()`-Prüfung selbst, ein fehlender `neuerDurchlauf()`-Aufruf in `kategorieZuruecksetzen()`,
eine künftige neue Rücksetzstelle unter Umgehung von `kategorieZuruecksetzen()` – keiner dieser Fälle
wird durch die drei neuen UI-Tests tatsächlich erreicht (N-5), da die reale Nebenläufigkeit auf
UI-Ebene nicht auslösbar ist.

### Finales Urteil dieser Nachprüfung

**`REVISION_REQUIRED`.**

Alle 22 disponierten Runde-1-Befunde sowie beide zusätzlichen Runde-2-Fixes (Sheet-Defekt,
I-13-Wettlaufsicherheit) sind laut unabhängiger Prüfung tatsächlich und korrekt behoben; ein
`REPLAN_REQUIRED` ist laut Reviewer nicht gerechtfertigt, da die gewählten Lösungen architektonisch
richtig sind. Blockierend ist ausschließlich **N-1**: ein durch den Fix-Commit selbst verursachter,
unbelegter und ungetesteter Leistungsregress im Ladepfad der Ausgabenliste (~800 ms
Volltabellen-Fetch statt ~20 ms, ausgelöst bei jedem Bildschirmaufbau und jedem Tastendruck in der
Volltextsuche). Nachbesserungsauftrag des Reviewers: N-1 beheben und mit einer
Leistungszusicherung für den Ladepfad der Ausgabenliste absichern; N-2 bis N-4 im selben Commit
mitlaufen lassen; N-5 bis N-10 dokumentieren und als Folgearbeit einplanen. Die anschließende
Nachprüfung soll sich ausdrücklich auf N-1 bis N-4 und dadurch verursachte Regressionen beschränken.

**Damit ist das P9-Gesamturteil nach dieser Nachprüfung weiterhin `REVISION_REQUIRED`** – noch keine
Freigabe. Die Behebung von N-1 bis N-4 sowie eine erneute gezielte Nachprüfung stehen noch aus.

### Disposition der neuen Befunde N-1 bis N-10 (Hauptagent, nach CLAUDE.md §8)

**Korrektur einer eigenen, zu weit gefassten Aussage weiter oben:** Der Satz „N-2 bis N-4 im selben
Commit mitlaufen lassen" im Absatz „Finales Urteil dieser Nachprüfung" oben gibt den wörtlichen
Vorschlag des Reviewers unverändert wieder und bleibt als historischer Bestandteil seiner Antwort
stehen. Die tatsächliche Disposition, welche der neuen Befunde in diesem Paket zwingend zu beheben
sind, ist jedoch keine Reviewer-Entscheidung, sondern eine Anwendung von CLAUDE.md §8 durch den
Hauptagenten (bzw. hier: durch den Benutzer in der Nachbesserungsanweisung) auf den geschriebenen
Maßstab „Datenverlust, Sicherheitsrisiko, Architekturbruch, Scope-Bruch oder eine unerfüllte explizite
Anforderung" – und dieser Maßstab trägt nur **N-1** und den dafür notwendigen Vertragsanteil von
**N-2**:

- **N-1** ist ein Blocker: unerfüllte explizite K14-Anforderung (Entscheidung 13), durch den Fix-Commit
  selbst verursacht.
- **N-2** ist streng genommen keine eigenständige Regression, sondern eine direkte, unausweichliche
  Konsequenz der Behebung von N-1: Sobald die Existenzfrage nicht mehr über einen (der Form nach)
  gefilterten `suchen(...)`-Aufruf, sondern über einen eigenen, absichtlich filterunabhängigen Vertrag
  gestellt wird, weicht Invariante 1 wörtlich ab – ohne eine dokumentierte, eng gefasste Ausnahme wäre
  der Fix von N-1 selbst ein neuer Invariantenbruch. Nur dieser **notwendige Vertragsanteil** von N-2
  (Repository-Vertrag + eng gefasste Invariante-1-Ausnahme) gehört damit zwingend zu N-1, nicht jede
  denkbare Ausweitung von N-2.
- **N-3** (tote `heute`-Property) und **N-4** (Zähler-Fehler „sechs" statt „acht" in der Dokumentation)
  sind beide für sich genommen weder Datenverlust noch Sicherheitsrisiko noch Architekturbruch noch
  Scope-Bruch noch eine unerfüllte explizite Anforderung – sie sind vom Reviewer selbst als
  „nachrangig" eingestuft und stehen in keinem notwendigen Abhängigkeitsverhältnis zur Behebung von
  N-1. Der Reviewer-Vorschlag, sie „im selben Commit mitlaufen" zu lassen, war eine Zweckmäßigkeits-
  empfehlung (klein, lokal, ließe sich günstig mitnehmen), keine Anwendung des in CLAUDE.md §8
  festgelegten Blockermaßstabs. Sie bleiben damit – wie N-5 bis N-10 – dokumentierte Folgearbeit.
- **N-5 bis N-10** bleiben unverändert Folgearbeit, wie vom Reviewer selbst disponiert.

Tabelle:

| Befund | Disposition |
|---|---|
| N-1 | **In diesem Paket behoben** (Blocker: unerfüllte K14-Anforderung) |
| N-2 (nur der notwendige Vertragsanteil: Repository-Vertrag + eng gefasste Invariante-1-Ausnahme) | **In diesem Paket behoben** (notwendige Konsequenz des N-1-Fixes) |
| N-3 | **Folgearbeit** – tote Property, kein Blockerkriterium |
| N-4 | **Folgearbeit** – reiner Doku-Zählerfehler, kein Blockerkriterium |
| N-5 bis N-10 | **Folgearbeit**, wie vom Reviewer selbst disponiert |

Siehe Abschnitt „Nachbesserung nach Runde 2: N-1/N-2 behoben" unten für die tatsächlich vorgenommenen
Änderungen.

## Nachbesserung nach Runde 2: N-1/N-2 behoben

Dieser Abschnitt ist von den weiter oben stehenden Abschnitten „Nachbesserung Runde 2: …" (die den
*vor* der Opus-Nachprüfung erstellten Fix-Commit beschreiben) und vom Abschnitt „Runde 2 – gezielte
Opus-Nachprüfung" (die Nachprüfung selbst) klar zu unterscheiden: Er dokumentiert die Behebung der aus
dieser Nachprüfung hervorgegangenen Befunde N-1 und des notwendigen Vertragsanteils von N-2 – noch
**keine** erneute Opus-Nachprüfung dieser Änderung.

### Ursache (N-1)

`AusgabenListeAnsicht.laden()` rief zur Behebung von I-1 (Runde 1) den Existenz-Fetch
`repositories.ausgaben.suchen(AusgabenFilter(), sortierung: .datumAbsteigend, limit: 1)` auf. In
`AusgabeRepository+SwiftDataSpeicher.swift` wird `limit` jedoch erst **nach** vollständigem
`context.fetch(...)` und vollständiger Sortierung (`sortiereMitTieBreak`) per Swift-`prefix(1)`
angewendet – der Aufruf materialisierte deshalb bei jedem Bildschirmaufbau der Ausgabenliste und bei
jedem Tastendruck in der Volltextsuche (`.onChange(of: filterkontext)` ohne Debounce) den **gesamten**
nicht gelöschten Bestand, bevor er auf eine Zeile gekürzt wurde. Auf dem 25.000-Ausgaben-Referenzbestand
vom Opus-Reviewer mit einem Median von ~790 ms gemessen – genau die Kostenstelle, die
K14/Entscheidung 13 (Zeitraum-Vorfilterung im SQL-`#Predicate`) eigentlich beseitigen sollte.

### Ursache (N-2, notwendiger Vertragsanteil)

Eine reine, absichtlich filterunabhängige Existenzfrage weicht wörtlich von Invariante 1
(„jeder Repository-Aufruf leitet seinen `AusgabenFilter` aus dem `AuswertungsFilterkontext` ab") ab.
Vor dieser Nachbesserung war das durch den (der Form nach) über `AusgabenFilter()` gestellten
Existenz-Fetch verdeckt – ein `AusgabenFilter`-Wert wurde übergeben, auch wenn er bewusst nicht aus dem
Filterkontext der Ansicht abgeleitet war. Der N-1-Fix macht diese Abweichung durch einen eigenen,
gar keinen `AusgabenFilter` mehr tragenden Vertrag explizit; ohne eine dokumentierte, eng gefasste
Ausnahme wäre das selbst ein neuer Invariantenbruch.

### Fix

- **Neuer Repository-Vertrag** `AusgabeRepository.gibtEsAktiveAusgabe() async throws -> Bool`
  (`Sources/AusgabenDomain/Repositories/AusgabeRepository.swift`): liefert `true`, sobald irgendeine
  nicht im Papierkorb befindliche Ausgabe existiert, unabhängig von jedem Filter.
- **`SwiftDataSpeicher`-Implementierung** (`Sources/AusgabenPersistenz/AusgabeRepository+SwiftDataSpeicher.swift`):
  `FetchDescriptor<SDAusgabe>(predicate: #Predicate { $0.geloeschtAm == nil })` mit `fetchLimit = 1`,
  ohne `SortDescriptor` – SwiftData übersetzt das in ein echtes SQL `LIMIT 1` statt eines nachträglichen
  Swift-`prefix(1)`; höchstens eine Zeile wird materialisiert, es wird nicht sortiert und nicht auf
  `Ausgabe` gemappt.
- **`SpeicherFake`-Implementierung** (`Tests/AusgabenDomainTests/Repositories/Testhilfen/SpeicherFake.swift`):
  `ausgaben.values.contains { $0.geloeschtAm == nil }`.
- **`AusgabenListeAnsicht.laden()`** (`Ausgaben/AusgabenListe/AusgabenListeAnsicht.swift`): ruft
  `gibtEsAktiveAusgabe()` jetzt **nur noch auf, wenn das gefilterte Hauptergebnis leer ist**
  (`if ausgabenErgebnis.isEmpty { … } else { existiertAktiveAusgabe = true }`) – bei einem nichtleeren
  Ergebnis ist bereits bewiesen, dass mindestens eine aktive Ausgabe existiert. Der bestehende
  `guard istAktuell()`-Ladekoordinator-Schutz steht weiterhin **nach** beiden möglichen Zweigen, deckt
  also auch einen veralteten `gibtEsAktiveAusgabe()`-Aufruf ab.
- **Semantik unverändert erhalten:** aktive Ausgabe außerhalb des Filters → gefilterter Leerzustand
  (`existiertAktiveAusgabe == true`, `ausgabenErgebnis` leer); keine aktive Ausgabe (nur Papierkorb
  oder vollständig leerer Bestand) → echter Leerzustand (`existiertAktiveAusgabe == false`); ein
  Ladefehler bricht weiterhin über den bestehenden `catch`-Zweig ab, ohne die bisherige Anzeige zu
  überschreiben; ein veralteter Durchlauf setzt weiterhin keinen Zustand mehr (Guard nach beiden
  Zweigen).
- **Akzeptanzmatrix v1.3 → v1.4:** Invariante 1 um eine eng gefasste, geprüfte Ausnahme für genau diese
  eine filterunabhängige Existenzfrage ergänzt (`docs/reviews/p9-akzeptanzmatrix.md`) – ausdrücklich
  ohne Ausweitung auf Kennzahlen, Diagramme oder Listen, UC-09 bleibt für alle übrigen Repository-Aufrufe
  uneingeschränkt in Kraft.
- **Dokumentation:** neuer Vertragsabschnitt in `docs/architecture/repository-vertraege.md` (Abschnitt
  „Abfragen für `Ausgabe`") und neue Testtabelle in `docs/testing/README.md` (Abschnitt „P9-Nachbesserung
  nach gezielter Opus-Nachprüfung Runde 2").

### Neue/erweiterte Tests

- `AusgabeRepositoryPersistenzTests.swift` (gegen echten `SwiftDataSpeicher`):
  `testGibtEsAktiveAusgabeBeiLeeremBestand`, `testGibtEsAktiveAusgabeBeiAktiverAusgabe`,
  `testGibtEsAktiveAusgabeIgnoriertPapierkorb`, `testGibtEsAktiveAusgabeBeiGemischtemBestand`.
- `AusgabeRepositoryVertragsTests.swift` (gegen `SpeicherFake`): dieselben drei Grundfälle
  (`testGibtEsAktiveAusgabeBeiLeeremBestand`, `testGibtEsAktiveAusgabeBeiAktiverAusgabe`,
  `testGibtEsAktiveAusgabeIgnoriertPapierkorb`).
- `AusgabenListeExistenzpruefungPerformanceTests.swift` (neu): `testGibtEsAktiveAusgabePerformance` –
  Warm-up + fünf Läufe gegen den 25.000-Ausgaben-Referenzbestand, Median < 100 ms, plus
  Treffer-/Semantikzusicherung (`bestand.ausgaben.contains { $0.geloeschtAm == nil }` und
  `tatsaechlichesErgebnis == true`), damit der Test nicht vakuös bestehen kann. Verwendet dieselbe
  Messmethode wie die drei K14-Pflichtmessungen (Warm-up, fünf gestoppte Durchläufe, Median), jetzt in
  `Tests/AusgabenPersistenzTests/Testhilfen/LeistungsMessung.swift` extrahiert, damit
  `AuswertungsPerformanceTests.swift` sie nicht mehr dupliziert.
- `AusgabenListeFilterUITests.swift`: keine neuen Tests nötig – beide Leerzustände waren bereits durch
  `testAusgabenlisteZeigtGefiltertenLeerzustandBeiAusgabeAusserhalbDesStandardzeitraums` (gefiltert) und
  `testAusgabenlisteVolltextsucheMitNurLeerzeichenAufLeererDatenbasisZeigtEchtenLeerzustand` (echt)
  end-to-end abgedeckt; beide durchlaufen jetzt automatisch den neuen Existenzpfad und liefen nach der
  Nachbesserung am Simulator erneut grün.
- **Nachweis „keine zusätzliche Existenzabfrage bei nichtleerem gefiltertem Ergebnis":** ein
  automatisierter Aufruf-Zähler-Test auf View-Ebene ist mit der bestehenden Testarchitektur (keine
  ViewModel-Schicht, kein Spy-Injektionspunkt für `@Environment`-Repositories, XCUITest bewusst
  Black-Box) nicht ohne unverhältnismäßigen Zusatzaufwand möglich – näher ausgeführt in
  `docs/testing/README.md`. Belegt stattdessen durch die Struktur des Quelltexts selbst (der `else`-Zweig
  kann strukturell keine zweite Abfrage auslösen) und durch die unveränderte, spürbar schnelle Laufzeit
  der UI-Tests mit nichtleerem Ergebnis nach der Nachbesserung.

### Gemessene Werte

Existenzpfad (`gibtEsAktiveAusgabe()`, 25.000-Ausgaben-Referenzbestand, Mac-Host, macOS 26.6, Xcode
26.6, Apple M1 Pro, Warm-up + fünf Läufe): **Median 0,129 ms, Minimum 0,124 ms, Maximum 0,149 ms** –
gegenüber dem vom Opus-Reviewer gemessenen ~790 ms (Release) / ~874 ms (Debug) des zuvor verwendeten
`suchen(...)`-Umwegs. Die drei K14-Pflichtmessungen aus Matrix §7 bleiben von dieser Nachbesserung
unberührt und weiterhin unter ihrem jeweiligen Zielwert (erneut gemessen im selben Lauf: gefilterte
Listenabfrage Median 13,7 ms, Auswertungsaggregat Median 231,2 ms).

### Ausgeführte Prüfungen

- Gezielte Domain-/Persistenztests (`swift test --filter "AusgabeRepository"`): 44 Tests in 2 Suiten
  grün, davon 8 neu (4 Persistenz, 3 Vertrag – ein Testname existiert bewusst in beiden Suiten gegen
  je eine der beiden `AusgabeRepository`-Implementierungen; die vierte Persistenztestvariante
  „gemischter Bestand" hat keine Vertrags-Entsprechung).
- Gezielte Leistungstests (`swift test --filter "Existenzpruefung|Auswertungsaggregat|Listenabfrage"`):
  3 Tests in 2 Suiten grün, Werte siehe oben.
- Vollständige lokale Prüfkette `scripts/pruefen.sh` (Formatprüfung, Build `-warnings-as-errors`,
  `swift test --no-parallel`, Architekturprüfung): grün, **553 Tests in 80 Suiten** (vorherige
  Baseline: 545 Tests/79 Suiten; +8 Testfälle, +1 Suite durch diese Nachbesserung).
- App-Build (`xcodebuild build`, iOS-Simulator „iPhone 17"): grün.
- Gezielte UI-Tests am iOS-26.5-Simulator „iPhone 17", seriell (`-parallel-testing-enabled NO`):
  `testAusgabenlisteZeigtGefiltertenLeerzustandBeiAusgabeAusserhalbDesStandardzeitraums`,
  `testAusgabenlisteVolltextsucheMitNurLeerzeichenAufLeererDatenbasisZeigtEchtenLeerzustand`,
  `testAusgabenlisteVolltextsucheMitNurLeerzeichenZeigtVollstaendigeListe`,
  `testAndererMonatSheetPraesentiertUebernimmtUndFiltertKorrekt`,
  `testBenutzerdefiniertSheetPraesentiertUebernimmtUndFiltertKorrekt` – alle grün.
  `testAusgabenlisteFilterNachKategorieUndZeitraumSchraenktErgebnisEin` schlug im ersten gebündelten
  Lauf mit einem simulatorseitigen Hit-Testing-Fehler fehl („Failed to compute hit point … Activation
  point invalid"), isoliert erneut ausgeführt lief er reproduzierbar grün – bekannte
  Simulator-Flakiness, keine Regression durch diese Nachbesserung.
- `git diff --check`: sauber, keine Whitespace-Fehler.

**Stand dieses Dokuments:** N-1 und der notwendige Vertragsanteil von N-2 sind behoben und oben
dokumentiert; N-3 bis N-10 bleiben dokumentierte Folgearbeit (siehe Disposition oben). Noch **keine**
erneute Opus-Nachprüfung dieser Änderung – das ist der nächste, hier ausdrücklich nicht mehr ausgeführte
Schritt. Kein Push, keine Integration nach `main`.

## Runde 3 – abschließende gezielte Opus-Nachprüfung (N-1 und notwendiger Vertragsanteil N-2)

Dieser Abschnitt dokumentiert die gezielte Nachprüfung genau der beiden aus Runde 2 disponierten
Befunde N-1 und des notwendigen Vertragsanteils von N-2 (siehe „Disposition der neuen Befunde N-1 bis
N-10" und „Nachbesserung nach Runde 2: N-1/N-2 behoben" oben) – ausdrücklich **kein** neuer
Gesamt-Review. N-3 bis N-10 sowie P10/P11, CloudKit und die bereits zurückgestellte
Aggregationsoptimierung sind nicht Teil dieser Nachprüfung.

### Auftrag und geprüfter Stand

- Basis vor allen P9-Nachbesserungen: `d3e4ea4`.
- Vorheriger geprüfter Fixstand (Runde 2, dort wurde N-1 gefunden): `cfe4693101abaf7f085cfb6de26d3d7fc9a395a3`.
- Aktueller, amendierter Fix-Commit / `HEAD`: `1c83d5019fac1f692146514d65bd6ed9257b096f` (weiterhin der
  einzige Commit auf `d3e4ea4..HEAD`, Branch `p9-nachbesserung-bundle`, Worktree
  `.claude/worktrees/p9-fix-bundle`, Arbeitsbaum sauber).
- Für diese Nachprüfung maßgeblicher Diff: `git diff cfe4693 1c83d50` (13 Dateien, 642 Zeilen) – nicht
  der gesamte P9-Diff.

Die ursprüngliche Runde-2-Reviewer-Sitzung (die N-1 gefunden hat) war technisch nicht fortsetzbar. Gemäß
CLAUDE.md §8 wurde daher ein neu gestarteter, rein lesender Opus-Reviewer beauftragt – mit dem
vollständigen bisherigen Bericht (dieses Dokument bis einschließlich Runde 2) als Kontext, ausdrücklich
als gezielte Nachprüfung derselben Befunde, keine neue unabhängige Gesamtprüfung. Prüfumfang wie
beauftragt: (1) `AusgabeRepository.gibtEsAktiveAusgabe()` – Vertrag, beide Implementierungen, echtes
`fetchLimit = 1`, kein Sortieren, kein Domain-Mapping, ausschließlich aktive/nicht-Papierkorb-Ausgaben,
bedingter Aufruf nur bei leerem gefiltertem Ergebnis, Ladefehler-/Ladekoordinator-Semantik, keine neue
Volltabellenmaterialisierung im Listenpfad; (2) die eng gefasste Matrixausnahme (N-2) und ihre
Übereinstimmung über Repositoryvertrag, Akzeptanzmatrix v1.4, Architektur- und Testdokumentation, ohne
Aufweichung von UC-09 für Listen, Kennzahlen oder Diagramme; (3) Test-Existenz und -Aussagekraft
(Fake-/Persistenztests für leeren/aktiven/Papierkorb-/gemischten Bestand, Nicht-Vakuosität des neuen
Leistungstests, eigene Leistungsmessung gegen den 25.000er-Fixture-Store mit Warm-up und fünf Läufen,
Kontrolle aller drei K14-Pflichtmessungen, relevante Leerzustands-UI-Regressionstests, eigene
Ausführung der vollständigen Prüfkette); (4) ausschließlich durch `cfe4693..1c83d50` verursachte
Regressionen. Der Reviewer wurde angewiesen, selbst Shell-Befehle im Worktree auszuführen, keine
Dateien zu ändern und keine Subagents zu starten.

### Ergebnis der Nachprüfung (Opus-Reviewer, wörtlich übernommen)

**`APPROVED`.**

> Die gezielte Nachprüfung betrifft ausschließlich N-1 und den notwendigen Vertragsanteil von N-2 im
> Diff `cfe4693..1c83d5019fac1f692146514d65bd6ed9257b096f` (13 Dateien, alle gelesen). Beide Befunde
> sind tatsächlich behoben; die Nachbesserung führt keine neuen Regressionen ein. Kein neuer
> blockierender Befund.

**N-1 – Kernbefund: behoben und unabhängig belegt.**
`AusgabeRepository.gibtEsAktiveAusgabe()` ist eine echte Protokollanforderung
(`Sources/AusgabenDomain/Repositories/AusgabeRepository.swift:56–70`, keine Default-Implementierung),
mit genau zwei Konformitäten (`SwiftDataSpeicher`, `SpeicherFake`), per `grep` über den gesamten
Quellbaum verifiziert. Die SwiftData-Implementierung
(`Sources/AusgabenPersistenz/AusgabeRepository+SwiftDataSpeicher.swift:186–201`) setzt `fetchLimit = 1`
direkt auf dem `FetchDescriptor` (kein nachträgliches Swift-`prefix`/`limit`), verwendet keinen
`SortDescriptor` und kein Domain-Mapping (Rückgabetyp `Bool`), und das Prädikat `$0.geloeschtAm == nil`
erfasst ausschließlich aktive, nicht im Papierkorb befindliche Ausgaben. Der Reviewer hat dies nicht nur
gelesen, sondern selbst mit einem eigenen, außerhalb des Repositories liegenden SwiftPM-Messprogramm
(Release-Build, Warm-up + 5 Läufe, drei Wiederholungen) belegt:

| Messung | Median | Min | Max |
|---|---|---|---|
| `gibtEsAktiveAusgabe()` gegen 25.000-Fixture | 0,156 ms | 0,144 ms | 0,190 ms |
| `gibtEsAktiveAusgabe()` gegen Store mit 1 Ausgabe | 0,145 ms | 0,128 ms | 0,191 ms |
| alter Pfad `suchen(AusgabenFilter(), .datumAbsteigend, limit: 1)` gegen 25.000-Fixture | 754–757–760 ms | 744 ms | 781 ms |
| `suchen(AusgabenFilter(), limit: nil)` gegen 25.000-Fixture | 1039 ms | 1038 ms | 1052 ms |

Der entscheidende Nachweis ist der Vergleich der ersten beiden Zeilen: gegen 25.000 Zeilen nicht messbar
teurer als gegen eine einzige Zeile – O(1) bezüglich Bestandsgröße, der empirische Beleg, dass
`fetchLimit = 1` tatsächlich als SQL-`LIMIT 1` durchschlägt und keine Volltabellenmaterialisierung mehr
stattfindet. Die Aufrufstelle (`Ausgaben/AusgabenListe/AusgabenListeAnsicht.swift:263–268`) ruft
`gibtEsAktiveAusgabe()` ausschließlich im `if ausgabenErgebnis.isEmpty`-Zweig auf; der `else`-Zweig weist
`existiertAktiveAusgabe = true` als Konstante zu. Diese Schlussfolgerung ist für die Ausgabenliste
korrekt, weil `laden()` seinen Filter ausschließlich aus `AuswertungsFilterkontext.filter(fuer:)`
bezieht, das `nurPapierkorb` nie setzt – per `grep` verifiziert, dass `nurPapierkorb: true` im gesamten
Baum nur in Papierkorb-/Bereinigungs-/Export-/Import-Pfaden gesetzt wird. Ladekoordinator- und
Fehlersemantik sind unverändert: `guard istAktuell()` steht weiterhin nach beiden Zweigen ohne
zwischenliegenden `await`, ein Fehler landet im bestehenden `catch`-Zweig ohne die bisherige Anzeige zu
überschreiben.

**N-2 – Vertragsanteil eng gefasst, Dokumente konsistent.** Die Ausnahme in
`docs/reviews/p9-akzeptanzmatrix.md` (v1.4, §5 Invariante 1) benennt namentlich
`gibtEsAktiveAusgabe()` in `AusgabenListeAnsicht.laden()` und schließt eine Ausweitung ausdrücklich aus
(„keiner Kennzahl, keinem Diagramm und keiner Liste … UC-09 bleibt dafür uneingeschränkt in Kraft").
Repository-Vertrag, `repository-vertraege.md`, Akzeptanzmatrix v1.4 und `docs/testing/README.md` stimmen
in allen vier genannten Zusicherungen überein und widersprechen sich nicht.

**Tests – Existenz und Aussagekraft geprüft, nicht nur Grün-Status.** Alle vier Semantikfälle (leer,
nur Papierkorb, eine aktive, gemischter 25.000er-Bestand) hat der Reviewer selbst gegen echte
SwiftData-Container nachgestellt und für beide Implementierungen bestätigt. Der neue Leistungstest
(`AusgabenListeExistenzpruefungPerformanceTests.swift:31–54`) gilt als nicht vakuos: Die
Semantikzusicherung `#expect(tatsaechlichesErgebnis == true)` fängt einen leeren Prädikat-Treffer ab,
und die 100-ms-Schwelle wäre bei einem hypothetisch entfernten `fetchLimit` mit sehr großem Abstand
gerissen (aus den obigen Messungen extrapoliert). Alle drei K14-Pflichtmessungen sind unverändert und
nicht regressiert (12,79–12,90 ms / 14,60–14,78 ms / 230,1–235,2 ms gegen die Ziele 100/100/250 ms). Die
Extraktion der Messhilfsfunktionen nach `Tests/AusgabenPersistenzTests/Testhilfen/LeistungsMessung.swift`
ist verhaltensgleich (nur `private func` → `func`, keine Methoden-/Schwellenänderung). Die relevanten
Leerzustands-UI-Regressionstests (`AusgabenListeFilterUITests.swift:203–218` und `:296–315`) decken
beide Zweige des neuen `if/else` end-to-end und wechselseitig-negativ ab. Die vollständige Prüfkette
(`bash scripts/pruefen.sh`) hat der Reviewer selbst ausgeführt: Exit-Code 0, 553 Tests in 80 Suiten
grün, Architekturprüfung grün.

**Regressionen durch `cfe4693..1c83d50` selbst:** keine gefunden. Alle 13 geänderten Dateien einzeln
gelesen; `suchen(...)` und `sortiereMitTieBreak` unverändert; kein bestehender Test entfernt oder
abgeschwächt (nur zwei private Helfer nach `LeistungsMessung.swift` verschoben);
`git status --porcelain` sauber, `git diff --check` sauber.

**Vom Reviewer benanntes verbleibendes Risiko (kein Blocker):** Der `fetchLimit`-Nachweis ist ein
Verhaltensnachweis (O(1) über zwei Bestandsgrößen), keine Inspektion des von SwiftData erzeugten SQL;
ein künftiger SwiftData-Wechsel würde nur über den bestehenden 100-ms-Leistungstest auffallen. Die
Marge des Auswertungsaggregats bleibt eng (unverändert T-3, weder verbessert noch verschlechtert). Kein
automatisierter Zähler-Nachweis, dass bei nichtleerem gefiltertem Ergebnis keine Existenzabfrage
erfolgt (strukturell durch Codeanalyse belegt, mangels ViewModel-Schicht nicht per Test erzwingbar).
Kein Test für den Fehlerpfad von `gibtEsAktiveAusgabe()` selbst, echte Nebenläufigkeit auf UI-Ebene
nicht auslösbar (dieselbe bereits unter N-5 dokumentierte Fehlerklasse). Die beiden
Leerzustands-UI-Tests hat der Reviewer selbst nicht am Simulator ausgeführt, sondern nur ihren Quelltext
gelesen und beurteilt; die Simulatorläufe bleiben Angabe des Hauptagenten. N-3 bis N-10 wurden
auftragsgemäß nicht erneut geprüft und bleiben offene Folgearbeit; ihre Disposition als Nicht-Blocker
wurde nicht neu bewertet.

### Selbst durch den Hauptagenten ausgeführte Tests und Messwerte (unabhängige Zweitkontrolle)

Zusätzlich zur Prüfung des Reviewers hat der Hauptagent im selben Worktree (`HEAD` =
`1c83d5019fac1f692146514d65bd6ed9257b096f`) eigenständig:

- `bash scripts/pruefen.sh` erneut ausgeführt: Exit 0, Formatprüfung/Build/Architekturprüfung grün,
  `swift test --no-parallel` **553 Tests in 80 Suiten** grün – deckt sich mit der Angabe des Reviewers.
- `swift test --no-parallel --filter "Existenzpruefung|AuswertungsPerformanceTests"` gezielt erneut
  ausgeführt und die vier Pflichtmessungen selbst mitgeschrieben:

  | Messung | Median | Minimum | Maximum | Ziel |
  |---|---|---|---|---|
  | `gibtEsAktiveAusgabe()` (N-1) | 0,128 ms | 0,119 ms | 0,154 ms | – |
  | Gefilterte Listenabfrage | 13,11 ms | 12,99 ms | 13,19 ms | < 100 ms |
  | Limit-begrenzte Abfrage | 14,91 ms | 14,78 ms | 15,23 ms | < 100 ms |
  | Auswertungsaggregat (Kalenderjahr) | 237,44 ms | 233,73 ms | 250,49 ms | < 250 ms |

  Alle vier Tests bestanden (die Schwellenprüfung des Tests selbst greift auf den Median, nicht auf
  den Einzel-Maximalwert). Der Maximalwert des Auswertungsaggregats (250,49 ms) liegt in diesem Lauf
  minimal über dem 250-ms-Zielwert, der Median (237,44 ms) deutlich darunter – das ist exakt die
  bereits als T-3 dokumentierte, unveränderte CI-Flakiness-Marge (Runde 1), keine durch N-1/N-2
  verursachte neue Verschlechterung.
- `git status --porcelain` und `git diff --check cfe4693 1c83d50`: beide sauber, Arbeitsbaum
  unverändert gegenüber dem geprüften `HEAD`.

### Fixbedingte Regressionen

Keine – weder vom Reviewer noch bei der Zweitkontrolle des Hauptagenten gefunden. `cfe4693..1c83d50`
ändert ausschließlich die drei in „Nachbesserung nach Runde 2" beschriebenen Produktionsdateien plus
Tests/Dokumentation; keine bestehende Testaussage wurde geschwächt oder entfernt.

### Finales P9-Urteil

**`APPROVED`.**

Alle 22 in Runde 1 disponierten Befunde (I-1 bis I-13, T-1 bis T-10), die beiden zusätzlich in Runde 2
gefundenen und im selben Fix-Commit behobenen Defekte (F-20-Sheet-Defekt, I-13-Wettlaufsicherheit) sowie
der in dieser Runde 3 nachgeprüfte Blocker N-1 und der notwendige Vertragsanteil von N-2 sind laut
unabhängiger Opus-Prüfung tatsächlich, korrekt und ohne neue Regression behoben. Kein `REPLAN_REQUIRED`
zu irgendeinem Zeitpunkt dieses Pakets gerechtfertigt. Damit ist P9 (F-17 bis F-20, UC-09, K11/K14)
freigegeben.

**Offene, ausdrücklich nicht blockierende Folgearbeit** (unverändert gegenüber der Disposition in Runde
2, hier nicht erneut geprüft): N-3 (tote `heute`-Property in `AusgabenListeFilterleiste`), N-4
(Doku-Zählerfehler „sechs" statt „acht" Rücksetzstellen), N-5 (I-13-Wettlauf-UI-Tests belegen die
Generationsprüfung selbst nicht, nur die Verdrahtung), N-6 (Tie-Break-Test kann bei frischen UUIDs mit
p≈1/6 vakuos bestehen), N-7 (Zeitraum-Validierung der Ausgabenliste nur im Auswertungen-Duplikat
getestet), N-8 (Abbrechen/Wischen der beiden neuen Sheets ungetestet), N-9 (`gibtEsUeberhauptAusgaben`
startet auf `true`, kurzer falscher Leerzustandstext bei Neunutzern), N-10 (datumsabhängige
`contains("15.")`-Assertions in vier Benutzerdefiniert-Tests).

### Stopp-Punkt dieser Nachprüfung

Berichtsdiff bewusst uncommittet gelassen. Keine Codeänderung, kein Amend, kein neuer Commit, kein
Push, keine Integration nach `main` im Rahmen dieser Nachprüfung.
