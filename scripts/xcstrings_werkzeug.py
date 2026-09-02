#!/usr/bin/env python3
"""Werkzeug für Ausgaben/Localizable.xcstrings (P9.1, E-17).

Hintergrund: Xcode schreibt die Datei bei jedem Öffnen/Build in einer anderen
Formatierung (Leerzeichen vor dem Doppelpunkt, lokalisierte Schlüsselreihenfolge)
und in einer für Diffs untauglichen Zeilenzahl zurück. Dieses Werkzeug macht den
Formatierungsunterschied maschinell umkehrbar und trennt ihn von echten
inhaltlichen Änderungen.

Unterbefehle:
    normalisieren   Schreibt die Datei verlustfrei in die kanonische, im
                     Repository eingecheckte Form zurück (jeder Schlüssel und
                     jeder Wert bleibt unverändert).
    pruefen         Erkennt sichtbare unübersetzte Entwicklungsschlüssel und im
                     Code verwendete, im Katalog fehlende Entwicklungsschlüssel,
                     ohne legitime deutsche Quelltexte oder Formatzeichenfolgen
                     pauschal abzulehnen (siehe Akzeptanzmatrix P9.1, E-17).

Getestet über `scripts/xcstrings_werkzeug_test.py` (isolierte temporäre Kataloge und
Swift-Quellverzeichnisse, Teil von `scripts/pruefen.sh`).

Version: 2
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
XCSTRINGS_PFAD = REPO_ROOT / "Ausgaben" / "Localizable.xcstrings"
QUELLCODE_VERZEICHNIS = REPO_ROOT / "Ausgaben"

# Entwicklungsschlüssel: durch Punkte gegliederte, ausschließlich klein geschriebene
# Bezeichner (z. B. "ausgabenliste.filter.zeitraum.titel"). SwiftUI zeigt bei
# fehlender Übersetzung genau diesen Schlüssel an – sichtbar falsch ist das nur,
# wenn der Schlüssel selbst kein deutscher Fließtext ist.
ENTWICKLUNGSSCHLUESSEL_MUSTER = re.compile(r"^[a-z][a-z0-9_]*(\.[a-z0-9_]+)+$")

# Nur Zeichenkettenliterale, die tatsächlich als `LocalizedStringKey` verwendet werden –
# also das unbenannte erste Argument eines bekannten textbasierten SwiftUI-Initialisierers/
# -Modifiers, oder `String(localized:)`. Ausdrücklich NICHT erfasst: `accessibilityIdentifier(...)`,
# SF-Symbol-Namen (`systemImage:`), Bundle-/Subsystem-Bezeichner und andere technische Literale –
# diese passen zwar auf dasselbe Punktschreibweise-Muster, sind aber keine Übersetzungsschlüssel
# und würden pauschal als „fehlend" fehlklassifiziert.
SWIFT_LITERAL_MUSTER = re.compile(
    r"""
    \b(?:Text|Picker|Button|Label|LabeledContent|TextField|SecureField|DatePicker|Toggle|Section)
    \(\s*"([a-z][a-z0-9_]*(?:\.[a-z0-9_]+)+)"
    |
    \.(?:navigationTitle|alert|confirmationDialog)\(\s*"([a-z][a-z0-9_]*(?:\.[a-z0-9_]+)+)"
    |
    String\(localized:\s*"([a-z][a-z0-9_]*(?:\.[a-z0-9_]+)+)"
    """,
    re.VERBOSE,
)


def _kanonischer_text(daten: dict) -> str:
    return json.dumps(daten, ensure_ascii=False, indent=2, sort_keys=True) + "\n"


def normalisieren(pfad: Path) -> None:
    with pfad.open("r", encoding="utf-8") as f:
        daten = json.load(f)
    pfad.write_text(_kanonischer_text(daten), encoding="utf-8")


def _deutsche_uebersetzung(eintrag: dict) -> tuple[str | None, str | None]:
    """Liefert (Wert, Status) der deutschen `stringUnit`, falls vorhanden."""
    stringUnit = eintrag.get("localizations", {}).get("de", {}).get("stringUnit")
    if not stringUnit:
        return None, None
    return stringUnit.get("value"), stringUnit.get("state")


def _swift_dateien(quellverzeichnis: Path) -> list[Path]:
    return sorted(quellverzeichnis.rglob("*.swift"))


def _im_code_verwendete_schluesselartige_literale(quellverzeichnis: Path) -> set[str]:
    gefunden: set[str] = set()
    for datei in _swift_dateien(quellverzeichnis):
        text = datei.read_text(encoding="utf-8")
        for treffer in SWIFT_LITERAL_MUSTER.finditer(text):
            schluessel = next(g for g in treffer.groups() if g is not None)
            gefunden.add(schluessel)
    return gefunden


def pruefen(pfad: Path, quellverzeichnis: Path = QUELLCODE_VERZEICHNIS) -> int:
    """Prüft `pfad` (eine `.xcstrings`-Datei) gegen die Swift-Quellen unter `quellverzeichnis`.

    Beide Pfade sind bewusst injizierbar (nicht auf die Repository-Konstanten fest verdrahtet),
    damit `xcstrings_werkzeug_test.py` isolierte temporäre Kataloge und Quellverzeichnisse
    verwenden kann, ohne den echten Arbeitsbaum zu berühren.
    """
    with pfad.open("r", encoding="utf-8") as f:
        daten = json.load(f)

    if daten.get("sourceLanguage") != "de":
        print(f"FEHLER: sourceLanguage ist nicht 'de' (ist: {daten.get('sourceLanguage')!r}).")
        return 1

    katalogSchluessel = set(daten["strings"].keys())
    codeLiterale = _im_code_verwendete_schluesselartige_literale(quellverzeichnis)

    fehler: list[str] = []
    hinweise: list[str] = []

    # Klasse 1: Entwicklungsschlüssel im Katalog ohne gültige deutsche Übersetzung.
    for schluessel, eintrag in sorted(daten["strings"].items()):
        if not ENTWICKLUNGSSCHLUESSEL_MUSTER.match(schluessel):
            continue
        wert, status = _deutsche_uebersetzung(eintrag)
        if not wert or status != "translated":
            fehler.append(
                f"Entwicklungsschlüssel ohne übersetzten deutschen Text: {schluessel!r} "
                f"(state={status!r})"
            )

    # Klasse 2: im Code verwendete Entwicklungsschlüssel, die im Katalog fehlen.
    for literal in sorted(codeLiterale):
        if not ENTWICKLUNGSSCHLUESSEL_MUSTER.match(literal):
            continue
        if literal not in katalogSchluessel:
            fehler.append(f"Im Code verwendeter Schlüssel fehlt im Katalog: {literal!r}")

    # Hinweise (kein Abbruch): deutscher Quelltext als Schlüssel, Formatzeichenfolgen.
    for schluessel, eintrag in sorted(daten["strings"].items()):
        if ENTWICKLUNGSSCHLUESSEL_MUSTER.match(schluessel):
            continue
        if "%" in schluessel:
            wert, status = _deutsche_uebersetzung(eintrag)
            if status != "translated":
                hinweise.append(f"Formatzeichenfolge noch nicht als übersetzt markiert: {schluessel!r}")
            continue
        # Deutscher Quelltext als Schlüssel (Fallback ist korrektes Deutsch) – nur Hinweis.
        wert, status = _deutsche_uebersetzung(eintrag)
        if not wert:
            hinweise.append(f"Deutscher Quelltext-Schlüssel ohne eigenen Katalogeintrag (Fallback greift): {schluessel!r}")

    for hinweis in hinweise:
        print(f"Hinweis: {hinweis}")

    if fehler:
        print(f"\n{len(fehler)} Fehler:")
        for f_ in fehler:
            print(f"  - {f_}")
        return 1

    print(f"OK: {len(katalogSchluessel)} Katalogschlüssel geprüft, keine Entwicklungsschlüssel-Fehler.")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    unterbefehle = parser.add_subparsers(dest="befehl", required=True)

    normalisieren_parser = unterbefehle.add_parser("normalisieren", help="Kanonische Formatierung herstellen")
    normalisieren_parser.add_argument("--datei", type=Path, default=XCSTRINGS_PFAD)

    pruefen_parser = unterbefehle.add_parser("pruefen", help="Entwicklungsschlüssel-Prüfung ausführen")
    pruefen_parser.add_argument("--datei", type=Path, default=XCSTRINGS_PFAD)
    pruefen_parser.add_argument("--quellverzeichnis", type=Path, default=QUELLCODE_VERZEICHNIS)

    argumente = parser.parse_args()

    if argumente.befehl == "normalisieren":
        normalisieren(argumente.datei)
        print(f"Normalisiert: {argumente.datei}")
        return 0
    elif argumente.befehl == "pruefen":
        return pruefen(argumente.datei, argumente.quellverzeichnis)

    return 1


if __name__ == "__main__":
    sys.exit(main())
