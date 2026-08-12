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
echo "Schritt 3: Tests..."
if ! swift test -Xswiftc -warnings-as-errors 2>&1; then
    echo -e "${RED}✗ Tests fehlgeschlagen${NC}"
    exit 1
fi
echo -e "${GREEN}✓ Tests erfolgreich${NC}"
echo ""

# 4. Architekturprüfung: Keine direkten Zugriffe auf Date() oder Calendar.current in Sources/
echo "Schritt 4: Architekturprüfung..."

# Sammle potenzielle Violations und filtere Kommentare aus
# Grep gibt aus: Datei:Zeile:Inhalt
# Wir wollen nur Zeilen, die NICHT nur Kommentare sind (// oder ///)
VIOLATIONS=$(find Sources -name "*.swift" 2>/dev/null | while read file; do
    grep -n -E '(^|[^A-Za-z0-9_.])Date\(\)|Calendar\.current' "$file" 2>/dev/null | while read line; do
        zeile_nr=$(echo "$line" | cut -d: -f1)
        zeile_text=$(sed -n "${zeile_nr}p" "$file")

        # Prüfe, ob die echte Zeile nur ein Kommentar ist (beginnt mit // oder ///)
        if [[ ! "$zeile_text" =~ ^[[:space:]]*(//|/\*) ]]; then
            # Das ist echter Code, keine Dokumentation
            echo "$file:$line"
        fi
    done
done)

if [ -n "$VIOLATIONS" ]; then
    echo -e "${RED}✗ Architekturverletzung: Direkter Zugriff auf Date() oder Calendar.current in Sources/ gefunden${NC}"
    echo "  Grund: ADR-006 verlangt eine injizierte Uhr für reproduzierbare Tests"
    echo ""
    echo "$VIOLATIONS" | sed 's/^/    /'
    exit 1
fi

echo -e "${GREEN}✓ Architekturprüfung erfolgreich${NC}"
echo ""

echo "=========================================="
echo -e "${GREEN}Alle Prüfungen erfolgreich${NC}"
echo "=========================================="
