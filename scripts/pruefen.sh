#!/bin/bash

# Prüfkette für die Ausgaben-Tracking-App
# Formatprüfung, Build, Tests, Architekturprüfung
# Läuft auf dem Mac ohne Simulator

set -e

# Farben für die Ausgabe (optional, für bessere Lesbarkeit)
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Projekt-Wurzel
PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$PROJECT_ROOT"

echo "=========================================="
echo "Prüfkette für Ausgaben-Domain"
echo "=========================================="
echo ""

# 1. Formatprüfung
echo "Schritt 1: Formatprüfung..."
if ! xcrun swift-format lint --strict --recursive Sources Tests 2>&1; then
    echo -e "${RED}✗ Formatprüfung fehlgeschlagen${NC}"
    exit 1
fi
echo -e "${GREEN}✓ Formatprüfung erfolgreich${NC}"
echo ""

# 2. Build
echo "Schritt 2: Build..."
if ! swift build -Xswiftc -warnings-as-errors 2>&1; then
    echo -e "${RED}✗ Build fehlgeschlagen${NC}"
    exit 1
fi
echo -e "${GREEN}✓ Build erfolgreich${NC}"
echo ""

# 3. Tests
# --no-parallel: SwiftData erzeugt bei gleichzeitig laufenden In-Memory-ModelContainern
# (mehrere parallel ausgeführte Testfunktionen in AusgabenPersistenzTests, ab P3) vereinzelt einen
# Absturz (Signal 11) beim Anlegen mehrerer Container in rascher Folge. Sequenzielle Ausführung
# umgeht das zuverlässig und kostet bei dieser Testlaufzeit (Sekunden) nichts Spürbares.
echo "Schritt 3: Tests..."
if ! swift test -Xswiftc -warnings-as-errors --no-parallel 2>&1; then
    echo -e "${RED}✗ Tests fehlgeschlagen${NC}"
    exit 1
fi
echo -e "${GREEN}✓ Tests erfolgreich${NC}"
echo ""

# 4. Architekturprüfung: Keine direkten Zugriffe auf Date(), Date.now oder Calendar.current in
#    Sources/, mit genau einer dokumentierten Ausnahme für die Systemuhr (SystemUhr.heute() in
#    Uhr.swift, markiert mit dem Marker-Kommentar unten).
echo "Schritt 4: Architekturprüfung..."

MARKER="ARCHITEKTUR-AUSNAHME-SYSTEMUHR"

# Sammle potenzielle Violations und filtere Kommentare sowie die eine erlaubte Ausnahme aus.
# Grep gibt aus: Datei:Zeile:Inhalt
# Wir wollen nur Zeilen, die NICHT nur Kommentare sind (// oder /*) und NICHT den Marker tragen.
VIOLATIONS=$(find Sources -name "*.swift" 2>/dev/null | while read file; do
    grep -n -E '(^|[^A-Za-z0-9_.])Date\(\)|Date\.now|Calendar\.current' "$file" 2>/dev/null | while read line; do
        zeile_nr=$(echo "$line" | cut -d: -f1)
        zeile_text=$(sed -n "${zeile_nr}p" "$file")

        # Prüfe, ob die echte Zeile nur ein Kommentar ist (beginnt mit // oder /*)
        if [[ ! "$zeile_text" =~ ^[[:space:]]*(//|/\*) ]]; then
            # Prüfe, ob dieselbe Zeile die eine dokumentierte Ausnahme trägt
            if [[ "$zeile_text" != *"$MARKER"* ]]; then
                # Das ist echter, nicht ausgenommener Code
                echo "$file:$line"
            fi
        fi
    done
done)

if [ -n "$VIOLATIONS" ]; then
    echo -e "${RED}✗ Architekturverletzung: Direkter Zugriff auf Date(), Date.now oder Calendar.current in Sources/ gefunden${NC}"
    echo "  Grund: ADR-006 verlangt eine injizierte Uhr für reproduzierbare Tests"
    echo ""
    echo "$VIOLATIONS" | sed 's/^/    /'
    exit 1
fi

# Der Marker darf weder kopiert werden (um einen weiteren, tatsächlich unerwünschten
# Date.now-Zugriff zu verstecken) noch verschwinden, während SystemUhr.heute() Date.now weiter
# benutzt. Deshalb: Der Marker muss in Sources/ exakt einmal vorkommen, unabhängig davon, ob oben
# überhaupt Violations gefunden wurden.
MARKER_ANZAHL=$(grep -rho "$MARKER" Sources --include="*.swift" 2>/dev/null | wc -l | tr -d ' ')
if [ "$MARKER_ANZAHL" -ne 1 ]; then
    echo -e "${RED}✗ Architekturverletzung: Der Marker '$MARKER' kommt ${MARKER_ANZAHL}-mal statt genau einmal in Sources/ vor${NC}"
    echo "  Grund: Es darf genau eine dokumentierte Ausnahme für die Systemuhr geben – weder eine"
    echo "  kopierte Ausnahme für weitere Date.now-Zugriffe noch eine entfernte Markierung bei"
    echo "  fortbestehendem Zugriff"
    exit 1
fi

echo -e "${GREEN}✓ Architekturprüfung erfolgreich${NC}"
echo ""

# 5. Signing-Rückfallschutz (T-43, ADR-012): Xcode schreibt DEVELOPMENT_TEAM in die
#    project.pbxproj zurück, sobald das Team im Reiter "Signing & Capabilities" berührt wird.
#    Die persönliche Team-ID gehört ausschließlich in die ignorierte
#    Konfiguration/Signing.local.xcconfig (E-16), nie in eine versionierte Datei. Der Wert selbst
#    wird hier bewusst nicht ausgegeben, geprüft wird nur, ob der Schlüssel vorkommt.
echo "Schritt 5: Signing-Rückfallschutz..."
if grep -q "DEVELOPMENT_TEAM" Ausgaben.xcodeproj/project.pbxproj 2>/dev/null; then
    echo -e "${RED}✗ Signing-Rückfallschutz fehlgeschlagen: DEVELOPMENT_TEAM in project.pbxproj gefunden${NC}"
    echo "  Grund: Persönliche Signing-Daten dürfen nicht committet werden (E-16, ADR-012)"
    echo "  Abhilfe: Den Wert aus project.pbxproj entfernen und stattdessen in"
    echo "  Konfiguration/Signing.local.xcconfig eintragen"
    exit 1
fi
echo -e "${GREEN}✓ Signing-Rückfallschutz erfolgreich${NC}"
echo ""

# 6. Selbsttests des Lokalisierungs-Werkzeugs (Opus-Nachbesserung P9.1 Schritt 1, Befund 3):
#    laufen auf isolierten temporären Katalogen/Quellverzeichnissen, berühren den echten
#    Arbeitsbaum nicht.
echo "Schritt 6: Werkzeugtests (xcstrings_werkzeug)..."
if ! python3 scripts/xcstrings_werkzeug_test.py 2>&1; then
    echo -e "${RED}✗ Werkzeugtests fehlgeschlagen${NC}"
    exit 1
fi
echo -e "${GREEN}✓ Werkzeugtests erfolgreich${NC}"
echo ""

# 7. Lokalisierungsprüfung (T-31, E-17, I-14): Kein sichtbarer, unübersetzter
#    Entwicklungsschlüssel in der Oberfläche und kein im Code verwendeter, im Katalog fehlender
#    Schlüssel. Deutscher Quelltext als Schlüssel und Formatzeichenfolgen lösen bewusst keinen
#    Abbruch aus (Details: scripts/xcstrings_werkzeug.py).
echo "Schritt 7: Lokalisierungsprüfung..."
if ! python3 scripts/xcstrings_werkzeug.py pruefen; then
    echo -e "${RED}✗ Lokalisierungsprüfung fehlgeschlagen${NC}"
    exit 1
fi
echo -e "${GREEN}✓ Lokalisierungsprüfung erfolgreich${NC}"
echo ""

echo "=========================================="
echo -e "${GREEN}Alle Prüfungen erfolgreich${NC}"
echo "=========================================="
