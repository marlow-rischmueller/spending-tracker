# ADR-005: Modell wiederkehrender Ausgaben

- Status: Angenommen
- Datum: 12. August 2026
- Bezug: Produktspezifikation F-11 bis F-16, Kapitel 5, UC-03 bis UC-06

## 1. Kontext und Problem

Wiederkehrende Ausgaben sind die fachlich anspruchsvollste Funktion der App. Sie müssen tatsächliche Ausgaben bis heute erzeugen, dabei Vergangenheitsdaten unverändert lassen, Ausnahmen, Pausen und Kündigungen abbilden und unter allen Umständen duplikatfrei bleiben — auch wenn die App mehrfach gestartet wird oder während der Erzeugung abstürzt.

Die Spezifikation beschreibt Serien, versionierte Regeln und explizite Vorkommnisse. Die Prüfung dieses Entwurfs hat vier Lücken ergeben, die vor der Implementierung zu schließen sind.

## 2. Anforderungen

- Erzeugung bis einschließlich heute; Zukunftstermine bleiben reine Vorschau.
- Idempotenz: wiederholte Läufe erzeugen keine Duplikate.
- Änderung einer Instanz ist eine dauerhafte Ausnahme; Änderung „ab Datum" erzeugt eine Folgeregel, ohne Vergangenes zu verändern.
- Überspringen bleibt sichtbar; Pausen und Kündigungen verhindern neue Termine, ohne Historie zu verändern.
- Monats- und Jahresanker am 29., 30. oder 31. fallen in kürzeren Monaten auf den letzten Kalendertag, ohne den Anker zu verlieren.
- Beim Anlegen mit vergangenem Startdatum entscheidet die Person ausdrücklich über die Nacherzeugung.

## 3. Betrachtete Alternativen

1. **Serie, versionierte Regeln und materialisierte Vorkommnisse** wie in der Spezifikation skizziert.
2. **Regel ohne Vorkommnisse**, Erzeugung allein anhand der zuletzt erzeugten Ausgabe.
3. **Vollständig materialisierte Zukunft** — alle künftigen Termine im Voraus als Datensätze anlegen.

## 4. Entscheidung

Es bleibt bei Serie, Version und Vorkommnis, mit fünf verbindlichen Präzisierungen:

**4.1 Eindeutigkeitsschlüssel ist (Serien-ID, Fälligkeitsdatum).** Ein `Vorkommnis` referenziert zusätzlich die erzeugende Regelversion, aber ausschließlich als Nachweis, nie als Teil der Duplikatprüfung.

**4.2 Erzeugungsuntergrenze `erzeugungAb` an der Serie.** Sie hält fest, ab welchem Datum überhaupt erzeugt werden darf. Wählt die Person bei einem vergangenen Startdatum „nur ab heute erzeugen", wird `erzeugungAb` auf das heutige Datum gesetzt. Termine davor werden nie erzeugt und in der Regelansicht als „nicht nacherzeugt" ausgewiesen.

**4.3 Der Zeitplan ändert sich nur, wenn er ausdrücklich geändert wird.** Zeitplan bedeutet hier Intervall und Terminanker gemeinsam.

- Beim Anlegen der Serie wird der Anker aus dem Startdatum abgeleitet.
- Eine Version, die nur Inhalt ändert (Betrag, Kategorie, Unterkategorie, Händler, Zahlungsquelle, Notiz), **übernimmt den Zeitplan der Vorgängerversion unverändert**. Die Fälligkeitsdaten bleiben dieselben. `wirksamAb` steuert in diesem Fall ausschließlich, welche Version einen Termin inhaltlich bewertet.
- Wird Intervall oder Anker **ausdrücklich** ab einem Stichtag geändert, beschreibt die neue Version den ab diesem Stichtag geltenden Zeitplan **vollständig und aus sich heraus**. Sie leitet nichts aus der Vorgängerversion ab.

**Umfang des Terminankers je Einheit.** Damit „vollständig und aus sich heraus" einlösbar ist, muss der Anker so viel Information tragen, wie die jeweilige Einheit zur eindeutigen Bestimmung eines Termins braucht:

| Einheit | Anker |
|---|---|
| Tage | keiner — das Startdatum bzw. der Stichtag bestimmt die Kadenz |
| Wochen | Wochentag |
| Monate | Tag im Monat (1–31) |
| Jahre | **Monat und Tag im Monat** |

Ein jährlicher Zeitplan, dessen Anker nur den Tag im Monat kennt, kann „jedes Jahr am 15. Januar" nicht ausdrücken; der Monat käme dann aus dem Aufrufkontext, und die Version beschriebe ihren Zeitplan gerade nicht mehr vollständig. Die Monatsende-Regel bleibt davon unberührt: Ein Jahresanker auf dem 29. Februar fällt in Nichtschaltjahren auf den 28. Februar, ohne den Anker zu verlieren.

**4.3.1 Erste Fälligkeit nach einem Zeitplanwechsel.** Sie ist der **früheste Termin des neuen Zeitplans, der auf oder nach dem Stichtag liegt**, berechnet allein aus Intervall und Anker der neuen Version — unabhängig davon, wann der letzte Termin der Vorgängerversion lag. Es wird keine Kadenz fortgesetzt und keine Restlaufzeit verrechnet.

Der Anker der neuen Version wird standardmäßig aus dem gewählten Stichtag abgeleitet; dann ist der Stichtag selbst die erste Fälligkeit. Die Person kann ihn abweichend setzen. Die Oberfläche zeigt die daraus folgende erste Fälligkeit vor dem Bestätigen an.

**4.3.2 Abgrenzung zur Vergangenheit.** Die Vorgängerversion endet am Tag vor dem Stichtag; die Versionen überlappen nicht und lassen keine Lücke. Bereits materialisierte Vorkommnisse werden **nie neu bewertet** — auch dann nicht, wenn der neue Zeitplan für dasselbe Datum einen Termin vorsieht; der Schlüssel aus 4.1 verhindert eine zweite Anlage. Ein rückwirkender Stichtag ist zulässig, wirkt aber ausschließlich auf noch nicht erzeugte Termine ab diesem Datum. Eine gesetzte Erzeugungsuntergrenze `erzeugungAb` (4.2) bleibt in jedem Fall wirksam.

**4.4 Pause und Kündigung sind von der Versionierung getrennt.** Regelversionen beschreiben nur den *Inhalt* (Betrag, Intervall, Vorlagenfelder). Die *Aktivität* wird über eigene Einträge `Wiederholungspause` (Serie, von, optionales bis) und das Feld `beendetAm` an der Serie abgebildet. Der Generator konsultiert beide Quellen.

**4.5 Erzeugung ist ein ausdrücklicher Vorgang, kein Nebeneffekt des Lesens.** Sie läuft bei App-Start, beim Wechsel in den Vordergrund, bei einem Datumswechsel während der Laufzeit, nach einer Regeländerung und bei manueller Auslösung — serialisiert über einen einzigen Actor mit Laufsperre und in genau einem Speichervorgang. Auswertungen und Listen lesen ausschließlich.

## 5. Begründung

**Zu 4.1:** Bindet die Duplikatprüfung an die Regelversion, findet sie nach einer Änderung „ab Stichtag" die bereits erzeugte Instanz nicht mehr — die Folge wären doppelte Ausgaben genau in dem Moment, in dem die Person glaubt, nur den Betrag angepasst zu haben. Fachlich eindeutig ist ein Termin durch die Reihe und sein Fälligkeitsdatum, nicht durch die Version, die ihn zufällig erzeugt hat.

**Zu 4.2:** Ohne persistierte Untergrenze existiert für nicht erzeugte Vergangenheitstermine kein Marker; der nächste Generatorlauf würde sie nachträglich doch anlegen und den ausdrücklichen Wunsch der Person unterlaufen. Die Alternative, jeden übergangenen Termin als `uebersprungen` zu materialisieren, wurde verworfen: Bei einer täglichen Regel mit mehreren Jahren Rückstand entstünden tausende Datensätze, und die Regelhistorie würde eine bewusste Überspring-Entscheidung suggerieren, die nie getroffen wurde.

**Zu 4.3:** Würde eine neue Version ihren Anker aus dem eigenen Wirksamkeitsdatum ableiten, verschöbe eine reine Betragsänderung zum 15. eines Monats stillschweigend alle künftigen Fälligkeiten vom Monatsersten auf den Fünfzehnten. Das ist ein Datenfehler, den die Person erst Monate später bemerken würde. Die Trennung zwischen Inhalts- und Zeitplanänderung macht daraus zwei klar unterscheidbare Vorgänge.

**Zu 4.3.1:** Für die erste Fälligkeit nach einem Zeitplanwechsel gab es zwei plausible Regeln — die alte Kadenz mit neuem Intervall fortsetzen oder den neuen Zeitplan ab dem Stichtag frisch rechnen. Die Fortsetzung wurde verworfen: Sie macht das Ergebnis vom Zufall abhängig, wann der letzte Termin lag, und wäre in der Vorschau kaum erklärbar. Der frisch gerechnete Zeitplan ist dagegen vollständig aus der neuen Version ablesbar — genau das ist gemeint, wenn eine Version ihren Zeitraum „vollständig beschreibt". Dass der Stichtag standardmäßig zum Anker wird, macht den häufigsten Fall zusätzlich vorhersagbar: Was die Person als Stichtag wählt, ist auch der erste neue Termin.

**Zu 4.3.2:** Ein rückwirkender Stichtag muss zulässig sein, weil eine Änderung oft erst nach dem tatsächlichen Wirksamwerden eingetragen wird — etwa eine Beitragserhöhung, die schon zwei Monate läuft. Er darf aber nichts an bereits erzeugten Ausgaben ändern, sonst würde eine Regelbearbeitung Vergangenheitsdaten verfälschen (F-14).

**Zu 4.4:** Die Spezifikation legt Pause und Kündigung an der Version ab. Damit müsste jede Pause entweder eine neue Inhaltsversion erzeugen — was die Änderungshistorie mit Nicht-Änderungen verwässert — oder eine bestehende Version nachträglich verändern, was der Zusicherung „Vergangenes bleibt unverändert" widerspricht. Getrennte Einträge lösen beides und machen zudem mehrere Pausen im Zeitverlauf abbildbar.

**Zu 4.5:** Schreibvorgänge während des Renderns sind eine bekannte Fehlerquelle: Zwei Ansichten lösen gleichzeitig eine Erzeugung aus, die Duplikatprüfung beider Läufe sieht denselben Ausgangszustand, und beide schreiben. Ein einzelner Actor mit Laufsperre schließt diesen Fall aus, ohne dass die Datenbank eine Eindeutigkeitszusicherung leisten müsste (die laut ADR-004 nicht zur Verfügung steht).

Alternative 2 (Erzeugung allein anhand der letzten Ausgabe) wurde verworfen, weil das Löschen einer erzeugten Ausgabe die Reihe zurücksetzen und Überspringen nicht abbildbar wäre. Alternative 3 (materialisierte Zukunft) widerspricht F-12: Zukunftstermine wären dann tatsächliche Datensätze und würden früher oder später in Auswertungen einfließen.

## 6. Konsequenzen

- Der Generator benötigt drei Eingaben: die Vorkommnisse der Serie, die Pausen und `erzeugungAb`. Alle drei müssen in einem Lesevorgang geladen werden, bevor geschrieben wird.
- Die Kalenderarithmetik (Anker, Monatsende, Schaltjahr) liegt vollständig in den Basistypen aus ADR-006 und ist ohne Datenbank testbar.
- Erzeugte Ausgaben werden nie automatisch entfernt — auch dann nicht, wenn die Gerätezeit zurückgestellt wird und ein Termin dadurch in der Zukunft liegt. Die Regel „kein Zukunftsdatum" gilt für Benutzereingaben, nicht rückwirkend für Bestandsdaten.
- Die Bearbeitung einer erzeugten Instanz setzt an ihr eine ausdrückliche Ausnahmemarkierung; ein Vergleich mit der Vorlage wird nicht als Erkennungsmerkmal verwendet, weil er bei nachträglicher Vorlagenänderung falsche Ergebnisse liefert.
- Pflichttestfälle zur Erzeugung: Anker 29./30./31. über 24 Folgemonate, Februar in Schalt- und Nichtschaltjahr, doppelter Generatorlauf, Absturz während der Erzeugung, Nacherzeugung nach vorheriger Ablehnung, Einzelausnahme gefolgt von einer Regeländerung zum selben Datum, Pause und Kündigung auf einem Fälligkeitsdatum.
- Pflichttestfälle zum Zeitplan (4.3):
  - Reine Betragsänderung ab Stichtag: sämtliche künftigen Fälligkeitsdaten bleiben identisch (Regressionstest gegen die stillschweigende Ankerverschiebung).
  - Intervallwechsel monatlich auf vierteljährlich ab dem 15. März mit Anker aus dem Stichtag: erste neue Fälligkeit am 15. März, danach 15. Juni.
  - Ankerwechsel vom 1. auf den 15. mit Stichtag 20. März: erste neue Fälligkeit am 15. April.
  - Ankerwechsel auf den 31. mit Stichtag im Februar: die Monatsende-Regel greift unverändert.
  - Stichtag fällt auf ein bereits materialisiertes Vorkommnis: keine zweite Anlage, keine Neubewertung.
  - Rückwirkender Stichtag mit bereits erzeugten Terminen: Vergangenheit unverändert, nur noch nicht erzeugte Termine folgen dem neuen Zeitplan.
  - Zwei aufeinanderfolgende Zeitplanwechsel: jede Version beschreibt ihren Zeitraum vollständig, ohne Überlappung und ohne Lücke.
  - Zusammenspiel mit `erzeugungAb`: liegt die Untergrenze nach dem Stichtag, bleibt sie maßgeblich.

## 7. Spätere Änderungsmöglichkeiten

Zusätzliche Intervallformen (etwa „jeden zweiten Dienstag") lassen sich als neue Ankerart ergänzen, ohne Serie, Version oder Vorkommnis zu verändern. Geplante, noch nicht bezahlte Ausgaben sind ausdrücklich nicht Teil dieses Modells und würden eine eigene Entscheidung erfordern.
