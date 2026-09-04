# ADR-011: Händlerlogos – Ablage, Grenzen und Fallbackkette

- Status: Angenommen
- Datum: 4. September 2026
- Bezug: Produktspezifikation F-05, UC-07; P9.1-Akzeptanzmatrix E-3, E-5, E-6, E-7, E-9, I-4, I-7,
  I-10, Abschnitt 7; ADR-003 (Persistenz), ADR-004 §4 (CloudKit-Auflagen), ADR-007 §4.3 (Ablage
  außerhalb des Datenbestands), ADR-008 §4.3 (Dateischutzklasse)

## 1. Kontext und Problem

Ein Händler soll neben einem kuratierten Systemsymbol auch ein eigenes Logo aus der Fotomediathek
tragen können. Damit entsteht erstmals in diesem Projekt eine **Nutzlast außerhalb der Datenbank mit
eigener Lebensdauer**: Bilddaten, die nicht Teil einer SwiftData-Transaktion sind, aber zu einer
Datenbankzeile gehören.

Zu entscheiden ist, wo die Bytes liegen, wie groß sie werden dürfen, wie die Zugehörigkeit zwischen
Zeile und Datei überprüfbar bleibt und was gilt, wenn beides auseinanderläuft.

## 2. Anforderungen

- Kein Netzwerkzugriff, keine automatische Logo-Suche, kein Download.
- Kein `PHPhotoLibrary`-Berechtigungsdialog.
- Das unbearbeitete Originalfoto wird nie gespeichert.
- `HaendlerRepository.alle(...)` bleibt frei von Bilddaten – es wird von Filterleiste, Auswertung und
  Export aufgerufen, und die K14-Marge des Auswertungsaggregats ist bereits knapp.
- Eine fehlende oder beschädigte Datei darf nie zu einem Absturz und nie zu einer stillen
  Datenänderung führen.
- Die Bytes müssen in die JSON-Sicherung aufgenommen werden können (ADR-007 §4.1: „Ein Import in
  eine leere Installation muss den Zustand exakt rekonstruieren").
- Dateischutzklasse `.complete` (ADR-008 §4.3).

## 3. Betrachtete Alternativen

1. **`Data` im `@Model`** – automatisch im Backup, aber jede `alle(...)`-Abfrage materialisiert
   sämtliche Bilder, und CloudKit fasst große `Data` als `CKAsset`, das bei jeder Fassungsänderung
   überträgt.
2. **App-lokale Datei mit stabiler Referenz im Modell.**
3. **Separater Asset-Speicher als eigene `@Model`-Tabelle** – zusätzliche Tabelle, dieselben
   Leseprobleme wie (1).

## 4. Entscheidung

**4.1 Ablage.** Gewählt ist Alternative 2. Die Bilddatei liegt unter
`Application Support/Haendlerlogos/<haendlerUUID>.jpg`; die Datenbankzeile trägt ausschließlich den
Deskriptor `HaendlerLogo` mit `format`, `kantenlaenge`, `byteGroesse` und `pruefsumme`. **Der Pfad
wird nicht gespeichert**, sondern aus `Haendler.metadaten.id` abgeleitet – ein persistierter
absoluter Pfad liefe nach einer App-Neuinstallation (neuer Container-Pfad) ins Leere.

**4.2 Ein einziger Zugriffsweg.** Sämtliche Dateioperationen laufen über den Vertrag
`HaendlerLogoSpeicher` (Domäne) und seine dateibasierte Umsetzung
`DateibasierterHaendlerLogoSpeicher`. Kein anderer Codepfad öffnet, schreibt oder löscht eine
Logodatei. Der Speicher berechnet **jede** Prüfsumme selbst und liefert den Deskriptor als
Rückgabewert von `schreiben(...)`; kein Aufrufer konstruiert einen Deskriptor eigenhändig. Ohne
diese Bündelung wären Prüfsumme, Atomarität und Schutzklasse je Aufrufstelle erneut zu garantieren.

**4.3 Drei Verzeichnisse.** `Haendlerlogos/` ist der Live-Bestand; `Haendlerlogos.eingehend/` und
`Haendlerlogos.vorherig/` sind die Arbeits- und Rückstellverzeichnisse des Vier-Phasen-Imports
(E-9). Sie sind **Geschwisterverzeichnisse**, nicht Unterverzeichnisse des Live-Bestands: Damit kann
kein Lesevorgang über den Live-Bestand versehentlich Arbeitsdateien erfassen.

**4.4 Grenzen.** 512 × 512 Pixel, JPEG, Qualität 0,8; überschreitet das Ergebnis 256 KB, folgt
**genau ein** zweiter Versuch mit Qualität 0,6, danach eine Ablehnung mit deutscher Meldung. Die
Grenze ist als „mehr als" zu lesen – exakt 256 KB sind zulässig.

**4.5 Integrität über SHA-256.** Die Prüfsumme des Deskriptors ist der einzige Nachweis der
Zusammengehörigkeit von Zeile und Datei. Sie wird beim Anzeigen (Fallbackkette), beim Reparieren
nach einem Import und beim Zusammenführen verwendet. Es gibt **keinen ungeprüften Lesepfad**: Auch
`schreiben(...)` liest die Datei nach dem Schreiben erneut und bestätigt sie, bevor der Deskriptor
zurückgegeben wird.

**4.6 Atomarer Austausch.** Neue Bytes werden mit `.atomic` geschrieben (Nachbardatei plus
Umbenennen), bereitgestellte Dateien mit `FileManager.replaceItemAt(_:withItemAt:)` übernommen.
Schlägt ein Austausch fehl, bleibt die vorherige Datei unverändert erhalten.

**4.7 Fallbackkette (E-7), an genau einer Stelle.** `HaendlerAnzeige.ermitteln(haendler:logoBefund:)`
entscheidet: gültige Logodatei → Logo; sonst gesetztes Systemsymbol → Symbol; sonst das feste
Ersatzsymbol `storefront`. **Die Anzeige verändert den Datensatz nie.** Insbesondere wird ein
Logo-Deskriptor ohne passende Datei nicht auf `nil` gesetzt – er ist der Anker, an dem ein erneuter
Import die Datei wiederherstellt (E-9). Die Händlerverwaltung zeigt an dieser Stelle „Logo nicht
lesbar" mit den Aktionen „Logo neu wählen" und „Logo entfernen".

**4.8 Zwei gegenläufige Schreibreihenfolgen.**

- **Setzen/Ersetzen:** erst die Datei schreiben und prüfsummenrichtig bestätigen lassen, dann den
  Deskriptor speichern. Ein Deskriptor wird nie wirksam, bevor seine Datei bereitsteht. Schlägt das
  Speichern fehl, werden die zuvor gelesenen alten Bytes zurückgeschrieben bzw. – gab es kein
  vorheriges Logo – die soeben geschriebene Datei entfernt.
- **Entfernen:** erst den Deskriptor löschen, dann die Datei. „Kein Logo" ist hier die Absicht; eine
  übrig gebliebene Datei ohne Deskriptor wird nie angezeigt und nie exportiert, während ein
  Deskriptor ohne Datei sichtbar bliebe.

**4.9 Symbol und Logo schließen sich aus** (I-4, durchgesetzt im `Haendler`-Initialisierer). Das
Setzen eines Logos löscht ein vorhandenes Symbol sichtbar; das Entfernen des Logos gibt die
Symbolauswahl wieder frei.

**4.10 Bildquelle.** `PhotosUI.PhotosPicker` **ohne** `photoLibrary:`-Parameter. Nur diese Form
läuft außerhalb des App-Prozesses und kommt ohne `NSPhotoLibraryUsageDescription` und ohne
Berechtigungsdialog aus. Ein direkter `PHPhotoLibrary`-Zugriff wird nicht implementiert. Der
quadratische Zuschnitt ist eine eigene Ansicht, weil es hinter `PhotosPicker` keine Systemkomponente
dafür gibt; die **Zuschnittsmathematik** liegt als reine Funktion in `LogoZuschnitt`, getrennt von
der Gestenansicht.

**4.11 Verwaiste Dateien.** Eine Best-Effort-Bereinigung beim App-Start entfernt ausschließlich
Live-Dateien, zu deren UUID **keine** Händlerzeile existiert. Sie läuft nie unmittelbar nach einem
Import – strukturell, weil ihr einziger Aufruf im App-Start liegt, und zusätzlich abgesichert
dadurch, dass sie aussetzt, solange ein zurückgestellter Bestand existiert.

## 5. Begründung

**Zu 4.1:** Der ausschlaggebende Punkt ist der heiße Lesepfad. `HaendlerRepository.alle(...)` wird
von der Filterleiste, der Auswertung und dem Export aufgerufen; das Auswertungsaggregat liegt bereits
bei Median 236–243 ms gegen einen 250-ms-Zielwert (K14). Lägen die Bytes in der Zeile, würde jeder
dieser Aufrufe sämtliche Bilder materialisieren. Zusätzlich legt das Projekt nicht-relationale
Nutzlast bereits bewusst ins Dateisystem (ADR-007 §4.3), und die Schutzklasse `.complete` ist bei
einer eigenen Datei explizit steuerbar.

**Zu 4.5 und 4.6:** Ohne Prüfsumme wäre „Datei vorhanden" die einzige Aussage, die die App treffen
könnte – eine abgeschnittene oder fremde Datei gleicher Länge bliebe unentdeckt. Der erneute
Lesevorgang nach dem Schreiben ist nötig, weil eine im Arbeitsspeicher berechnete Prüfsumme nicht
belegt, dass die Bytes auch tatsächlich auf dem Datenträger stehen.

**Zu 4.7:** Eine automatische Bereinigung „ungültiger" Deskriptoren wäre der bequeme Weg und genau
der falsche: Sie würde die einzige Information vernichten, aus der die Wiederherstellung nach einem
Teilfehler überhaupt möglich ist, und der Verlust wäre still. Ein sichtbarer, reparierbarer Zustand
ist einem sauberen, aber unwiederbringlichen vorzuziehen.

**Zu 4.8:** Die beiden Reihenfolgen sind nicht willkürlich verschieden, sondern folgen demselben
Grundsatz: Der Datenbestand bestimmt, was gilt, und der jeweils **sichtbare** Fehlerzustand ist dem
unsichtbaren vorzuziehen. Ein Deskriptor ohne Datei fällt auf („Logo nicht lesbar"), eine Datei ohne
Deskriptor nicht – deshalb entsteht beim Setzen nie das erste und beim Entfernen bewusst das zweite.

**Zu 4.10:** Die `photoLibrary: .shared()`-Variante von `PhotosPicker` läuft im App-Prozess und löst
genau den Berechtigungsdialog aus, den die Anforderung ausschließt. Der Unterschied ist ein einzelner
Parameter und deshalb hier ausdrücklich festgehalten.

## 6. Konsequenzen

- Der Logo-Speicher ist ohne SwiftData, ohne UIKit und ohne Simulator prüfbar. Die
  Bildaufbereitung (UIKit) enthält bewusst keine eigene Regel, sondern ruft `LogoZuschnitt` und
  `LogoKompression`.
- Die Schutzklasse `.complete` ist eine iOS-Eigenschaft. Auf macOS – wo die SwiftPM-Tests laufen –
  lehnt Foundation sowohl die Schreiboption als auch das Verzeichnisattribut ab; beide werden dort
  weggelassen. Die Schutzklasse selbst ist damit **nicht** durch einen automatisierten Test belegt,
  sondern nur der Produktivpfad iOS. Die Atomarität gilt auf beiden Plattformen und wird auf beiden
  geprüft.
- **Löschen der App löscht auch alle Logodateien.** Der einzige Rückweg ist die JSON-Sicherung der
  Formatversion 2 (P9.1 Schritt 8). Ein Update über eine bestehende Installation lässt sie
  unangetastet (I-15).
- Pflichttestfälle: schreiben, lesen, ersetzen, entfernen; korrekte SHA-256-Prüfung; fehlende Datei;
  prüfsummenfalsche Datei; atomarer Erhalt der alten Datei bei fehlgeschlagenem Ersatz; feste
  512er-JPEG-Ausgabe; Qualitätsstufen 0,8 und einmalig 0,6; harte 256-KB-Grenze; kein gespeichertes
  Original; Zuschnittsmathematik an allen Rändern und Zoomgrenzen; Fallbackkette vollständig;
  Verwaisten-Bereinigung inklusive Arbeitsverzeichnissen.
- **Offene Geräteprüfungen:** G-1 (kein Berechtigungsdialog, kein Eintrag unter Einstellungen →
  Datenschutz → Fotos) und G-2 (Gestenbedienung des Zuschnitts). Beide sind am Simulator nicht
  aussagekräftig prüfbar und bleiben ausdrücklich offen.

## 7. Spätere Änderungsmöglichkeiten

Eine Bildvorschau im Import-Konfliktdialog bei abweichender Logo-Prüfsumme ist als Folgearbeit
vermerkt (E-8). Für CloudKit (ADR-004, P13) bleiben beide Wege offen: ein `CKAsset` je Händler oder
lokale Bytes, die über die im synchronisierten Record liegende Prüfsumme nachgeladen werden – die
Entscheidung wird hier bewusst nicht vorweggenommen. Die Kantenlänge von 512 px ist so gewählt, dass
ein späteres, größeres Layout (P9.2) keine Neuerfassung der Bilder erzwingt.
