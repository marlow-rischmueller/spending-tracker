# ADR-008: Datenschutz und Gerätesicherheit

- Status: Angenommen
- Datum: 12. August 2026
- Bezug: Produktspezifikation F-23, Kapitel 7 und nicht-funktionale Anforderungen „Fehlerbehandlung" und „Logging"

## 1. Kontext und Problem

Die App enthält ein vollständiges Bild der privaten Ausgaben einer Person — nach Händler, Datum und Betrag. Das ist ein sehr aussagekräftiger Datenbestand, obwohl er weder Kontonummern noch Zahlungsdaten enthält. Er verlässt das Gerät nur, wenn die Person es ausdrücklich veranlasst.

Zu entscheiden ist, wie der Zugriff am Gerät abgesichert wird, wie streng die Sperre greift und was protokolliert werden darf.

## 2. Anforderungen

- Aktivierbare App-Sperre über Face ID/Touch ID mit dem Gerätecode als Rückfallweg.
- Schutz nach App-Start und bei Rückkehr aus dem Hintergrund; die App-Umschaltansicht zeigt keine sensiblen Beträge.
- Keine Analyse-, Werbe-, Crash- oder Tracking-Dienste, keine externen Produktdienste.
- Lokale Diagnoseprotokolle ohne Beträge, Namen, Notizen oder Händler; keine automatische Übertragung.
- Fehlermeldungen deutsch, verständlich, handlungsorientiert und ohne private Daten.

## 3. Betrachtete Alternativen

Für die Sperre: **sofortige erneute Sperre bei jeder Rückkehr** · **einstellbare Karenzzeit** · **Sperre nur beim App-Start**.
Für die Dateien: Standard-Dateischutz · **`.complete`** · zusätzliche eigene Verschlüsselung.

## 4. Entscheidung

**4.1 Sperre.** Die App-Sperre ist optional und standardmäßig aus. Ist sie aktiv, wird die App über `LAPolicy.deviceOwnerAuthentication` entsperrt — damit ist der Gerätecode automatisch der Rückfallweg, wenn Biometrie fehlschlägt oder nicht eingerichtet ist. Die Einstellung „Erneut sperren nach" bietet **sofort** (Voreinstellung), 30 Sekunden, 1 Minute und 5 Minuten.

**4.2 Sichtschutz.** Der Sichtschutz für die App-Umschaltansicht ist von der Karenzzeit unabhängig und greift **immer sofort**, sobald die App inaktiv wird — auch bei aktiver Karenzzeit und auch, wenn die Sperre ganz ausgeschaltet ist.

**4.3 Dateischutz.** Die Datenbank und die Sicherungsdateien werden mit der Schutzklasse `.complete` abgelegt: Sie sind nur lesbar, solange das Gerät entsperrt ist.

**4.4 Keine eigene Verschlüsselung im MVP.** Über den Dateischutz des Systems hinaus wird nichts zusätzlich verschlüsselt. JSON-Exporte sind unverschlüsselt; beim Export weist die App auf den sensiblen Inhalt und eine sichere Ablage hin.

**4.5 Protokolle.** Diagnoseprotokolle nutzen `OSLog` und enthalten ausschließlich technische Vorgänge — Ereignistyp, Ergebnis, Dauer, Anzahl betroffener Datensätze. Beträge, Händler, Notizen, Kategorienamen und Dateipfade aus dem Nutzerbereich werden nicht protokolliert. Dynamische Werte werden als `private` gekennzeichnet. Es gibt keine automatische Übertragung und keinen Crash-Reporting-Dienst.

## 5. Begründung

**Zu 4.1:** Eine unbedingt sofortige Sperre steht in direktem Konflikt mit dem wichtigsten Produktziel — eine spontane Ausgabe in zwei Schritten zu erfassen. Wer im Laden kurz in eine andere App wechselt, müsste sich jedes Mal erneut authentifizieren. Die Voreinstellung bleibt deshalb bei der strengen Auslegung der Anforderung, aber die Person kann sie bewusst lockern. Der Unterschied zur Anforderung ist damit eine sichtbare Entscheidung, keine stillschweigende Abschwächung.

`deviceOwnerAuthentication` statt `deviceOwnerAuthenticationWithBiometrics` wurde gewählt, weil der Gerätecode-Rückfallweg sonst selbst implementiert werden müsste — mit dem Risiko, die Person nach mehreren fehlgeschlagenen Face-ID-Versuchen vollständig aus ihren eigenen Daten auszusperren.

**Zu 4.2:** Der Sichtschutz kostet nichts und schützt genau den Fall, in dem jemand über die Schulter auf die Umschaltansicht sieht. Ihn an die Karenzzeit zu koppeln, würde die Lockerung aus 4.1 unnötig teuer erkaufen.

**Zu 4.3:** `.complete` ist möglich, weil die App im MVP keinerlei Hintergrundarbeit verrichtet — die Erzeugung wiederkehrender Ausgaben läuft ausschließlich im Vordergrund (ADR-005). Käme später ein Widget, eine Benachrichtigung oder eine Hintergrundaktualisierung hinzu, müsste diese Wahl neu bewertet werden; das ist hier ausdrücklich festgehalten, damit es später nicht als unerklärlicher Fehler auftaucht.

**Zu 4.4:** Eine eigene Verschlüsselungsschicht über dem Dateischutz brächte im MVP kaum zusätzlichen Schutz, aber erhebliches Risiko: Ein Fehler in der Schlüsselverwaltung macht die Daten unwiederbringlich unlesbar. Beim Export ist die Lage anders — dort verlässt die Datei den geschützten Bereich —, weshalb passwortgeschützte Exporte als spätere Option vorgemerkt sind.

**Zu 4.5:** Ein Protokoll, das Beträge oder Händler enthält, verlagert genau die Daten in einen Bereich, der leichter ausgelesen und versehentlich geteilt wird als die Datenbank selbst.

## 6. Konsequenzen

- Die Sperre schützt den Zugriff über die App-Oberfläche. Sie ersetzt nicht den Geräteschutz: Wer das entsperrte Gerät in der Hand hält und die App-Sperre nicht aktiviert hat, sieht die Daten.
- Fehlermeldungen werden zentral erzeugt und enthalten keine Nutzerdaten; technische Details gehen ausschließlich ins lokale Protokoll.
- Pflichttestfälle: Sperre aktiv und Authentifizierung abgebrochen, Biometrie nicht verfügbar, Wechsel in den Hintergrund innerhalb und außerhalb der Karenzzeit, Sichtschutz bei ausgeschalteter Sperre, Zugriff bei gesperrtem Gerät (Dateischutz).
- Für die Bedienhilfen gilt: Der Sperrbildschirm muss mit VoiceOver bedienbar sein und einen sichtbaren Weg zur erneuten Authentifizierung bieten.

## 7. Spätere Änderungsmöglichkeiten

Passwortgeschützte Exporte, ein Protokoll-Export für Diagnosezwecke und die erneute Bewertung der Dateischutzklasse bei Einführung von Widgets oder Hintergrundaktualisierung sind vorgemerkt. Die Einführung von CloudKit (ADR-004) erfordert eine erneute Datenschutzprüfung.
