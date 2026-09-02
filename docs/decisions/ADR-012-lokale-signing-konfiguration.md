# ADR-012: Lokale Signing-Konfiguration

- Status: Angenommen
- Datum: 2. September 2026
- Bezug: P9.1-Akzeptanzmatrix (`docs/reviews/p9-1-akzeptanzmatrix.md`) Abschnitt 0.1, E-16, S-0, I-16, T-43

## 1. Kontext und Problem

`Ausgaben.xcodeproj/project.pbxproj` enthielt in den beiden `XCBuildConfiguration`-Blöcken des App-Ziels (Debug und Release) eine persönliche Apple-`DEVELOPMENT_TEAM`-ID, eingetragen von Xcode bei der Installation auf einem persönlichen Gerät. Diese Zeilen entstanden außerhalb eines Arbeitspakets als Nebenwirkung des Signierungsvorgangs.

Eine persönliche Team-ID gehört nicht in eine versionierte, öffentlich einsehbare Datei. Gleichzeitig muss ein Gerätebuild weiterhin möglich sein und muss dieselbe Signaturidentität und Bundle-ID verwenden, damit ein späterer Build als Update über eine bestehende Installation installiert werden kann, nicht als Neuinstallation (Voraussetzung für I-15).

Einzelne Zeilen einer versionierten Datei lassen sich nicht per `.gitignore` ausschließen – der Wert muss physisch aus `project.pbxproj` heraus.

## 2. Anforderungen

- Kein persönlicher Wert in einer versionierten Datei.
- Ein Checkout ohne lokale Zusatzdatei baut weiterhin für den Simulator, ohne Fehler.
- Ein Gerätebuild funktioniert nach einer einmaligen, lokalen Einrichtung unverändert.
- Ein versehentlicher Rückfall (Xcode schreibt die Team-ID erneut in `project.pbxproj`) ist maschinell erkennbar und blockiert die Prüfkette.
- `PRODUCT_BUNDLE_IDENTIFIER`, Deployment-Ziele und alle übrigen Build-Einstellungen bleiben unverändert.

## 3. Betrachtete Alternativen

1. **Team-ID committen.** Verworfen – persönlicher Wert in einer versionierten, potenziell geteilten Datei.
2. **`.xcconfig`-Paar mit optionalem Include**, dessen lokaler Teil ignoriert wird.
3. **Umgebungsvariable zur Build-Zeit** (`xcodebuild DEVELOPMENT_TEAM=…`). Verworfen – funktioniert nicht für Builds direkt aus der Xcode-Oberfläche, die im Alltag der einzige Anwendungsfall für Gerätebuilds ist.

## 4. Entscheidung

**4.1 Aufbau.**

```
Konfiguration/
├── Signing.xcconfig                    # versioniert, keine persönlichen Werte
├── Signing.local.xcconfig              # ignoriert, persönliche Team-ID
└── Signing.local.xcconfig.beispiel     # versioniert, kommentierte Vorlage
```

`Signing.xcconfig` setzt `CODE_SIGN_STYLE = Automatic` und bindet die lokale Datei über den *optionalen* Include `#include? "Signing.local.xcconfig"` ein. Das Fragezeichen macht den fehlenden lokalen Anteil unschädlich: Ohne `Signing.local.xcconfig` wird die Zeile wirkungslos übergangen, mit ihr wird `DEVELOPMENT_TEAM` gesetzt. Der Pfad im Include ist relativ zur einschließenden Datei.

**4.2 Einbindung in `project.pbxproj`.** Genau vier Änderungen: eine `PBXFileReference` für `Konfiguration/Signing.xcconfig`, ein Gruppeneintrag dafür, `baseConfigurationReference` in den beiden `XCBuildConfiguration`-Blöcken des App-Ziels (Debug und Release), und die Entfernung der beiden `DEVELOPMENT_TEAM`-Zeilen. `baseConfigurationReference` muss auf eine existierende, referenzierte Datei zeigen – deshalb bindet ausschließlich die eingecheckte `Signing.xcconfig` ein, nie direkt die lokale Datei.

**4.3 Rückfallschutz.** `scripts/pruefen.sh` bricht ab, sobald `Ausgaben.xcodeproj/project.pbxproj` das Wort `DEVELOPMENT_TEAM` enthält (T-43). Xcode schreibt diesen Schlüssel zurück, sobald das Team im Reiter „Signing & Capabilities“ berührt wird; der Prüfschritt macht einen solchen Rückfall nicht committebar. Der Prüfschritt gibt den gefundenen Wert nie aus, sondern nur, dass der Schlüssel vorkommt.

**4.4 Einmalige lokale Einrichtung.** `Konfiguration/Signing.local.xcconfig.beispiel` nach `Signing.local.xcconfig` kopieren und die eigene Team-ID eintragen (zu finden unter Xcode → Settings → Accounts, oder im Apple Developer Portal unter „Membership“).

## 5. Begründung

Ein `.xcconfig`-Include ist der einzige Mechanismus, der einen persönlichen Build-Einstellungswert aus einer versionierten `.pbxproj` heraushält, ohne den Build von einer externen Umgebungsvariable abhängig zu machen. `CODE_SIGN_STYLE = Automatic` bleibt zusätzlich weiterhin direkt in den Zielkonfigurationen gesetzt; das ist redundant zur `.xcconfig`, aber unschädlich und wurde nicht angetastet, um die Änderung auf die vier in Abschnitt 4.2 genannten Stellen zu begrenzen.

Der Rückfallschutz in der Prüfkette ist notwendig, weil Xcode die Team-ID bei jeder Berührung des Signing-Reiters erneut in `project.pbxproj` schreibt – ohne maschinelle Prüfung wäre ein versehentlicher Commit der persönlichen ID nur eine Frage der Zeit.

## 6. Konsequenzen

- Ein frischer Checkout baut ohne weitere Einrichtung für den Simulator.
- Ein Gerätebuild erfordert eine einmalige lokale Einrichtung (`Signing.local.xcconfig` anlegen).
- Nach jeder Berührung des Signing-Reiters in Xcode muss `Ausgaben.xcodeproj/project.pbxproj` erneut geprüft werden, bevor committet wird – `scripts/pruefen.sh` erzwingt das automatisch.
- `PRODUCT_BUNDLE_IDENTIFIER`, Deployment-Ziele und alle sonstigen Build-Einstellungen sind unverändert; die Update-Fähigkeit bestehender Installationen (I-15) bleibt gewahrt.

## 7. Spätere Änderungsmöglichkeiten

Ein Team-Wechsel (z. B. bei einem künftigen Apple-Developer-Programm-Mitgliedskonto) ändert nur den lokalen Wert in `Signing.local.xcconfig`, nie eine versionierte Datei. Weitere personenbezogene Build-Einstellungen ließen sich nach demselben Muster in dieselbe oder eine weitere lokale `.xcconfig` auslagern, falls künftig welche entstehen.
