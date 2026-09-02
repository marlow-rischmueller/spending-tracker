#!/usr/bin/env python3
"""Tests für `scripts/xcstrings_werkzeug.py` (P9.1, Opus-Nachbesserung Schritt 1, Befund 3).

Jeder Testfall arbeitet auf einem isolierten temporären Katalog und/oder Quellverzeichnis
(`tempfile.TemporaryDirectory`) und ruft `normalisieren`/`pruefen` mit injizierten Pfaden auf –
der echte Arbeitsbaum (`Ausgaben/Localizable.xcstrings`, `Ausgaben/**/*.swift`) wird dabei nie
gelesen oder geschrieben.

Ausführung: `python3 scripts/xcstrings_werkzeug_test.py` (Teil von `scripts/pruefen.sh`).
"""

from __future__ import annotations

import json
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import xcstrings_werkzeug as werkzeug  # noqa: E402


def _uebersetzt(wert: str, *, state: str = "translated") -> dict:
    return {
        "extractionState": "manual",
        "localizations": {"de": {"stringUnit": {"state": state, "value": wert}}},
    }


def _katalog(strings: dict, *, sourceLanguage: str = "de") -> dict:
    return {"sourceLanguage": sourceLanguage, "strings": strings, "version": "1.0"}


class XcstringsWerkzeugTest(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self._tmp.cleanup)
        self.wurzel = Path(self._tmp.name)
        self.katalogPfad = self.wurzel / "Localizable.xcstrings"
        self.quellverzeichnis = self.wurzel / "Quellen"
        self.quellverzeichnis.mkdir()

    def _schreibeKatalog(self, daten: dict) -> None:
        self.katalogPfad.write_text(json.dumps(daten, ensure_ascii=False), encoding="utf-8")

    def _schreibeSwiftDatei(self, name: str, inhalt: str) -> None:
        (self.quellverzeichnis / name).write_text(inhalt, encoding="utf-8")

    def _pruefen(self) -> int:
        return werkzeug.pruefen(self.katalogPfad, self.quellverzeichnis)

    # 1. Gültiger übersetzter Entwicklungsschlüssel → Erfolg.
    def test_gueltiger_uebersetzter_entwicklungsschluessel_ist_erfolgreich(self) -> None:
        self._schreibeKatalog(_katalog({"allgemein.abbrechen": _uebersetzt("Abbrechen")}))
        self._schreibeSwiftDatei("Ansicht.swift", 'Button("allgemein.abbrechen") { dismiss() }')
        self.assertEqual(self._pruefen(), 0)

    # 2. Entwicklungsschlüssel im Katalog ohne deutsche Übersetzung → Fehler.
    def test_entwicklungsschluessel_ohne_uebersetzung_ist_fehler(self) -> None:
        self._schreibeKatalog(_katalog({"ausgabenliste.filter.zeitraum.titel": {}}))
        self.assertEqual(self._pruefen(), 1)

    def test_entwicklungsschluessel_mit_state_new_ist_fehler(self) -> None:
        self._schreibeKatalog(
            _katalog({"ausgabenliste.filter.zeitraum.titel": _uebersetzt("Zeitraum", state="new")})
        )
        self.assertEqual(self._pruefen(), 1)

    # 3. Im Swift-Code verwendeter Entwicklungsschlüssel fehlt im Katalog → Fehler.
    def test_im_code_verwendeter_schluessel_fehlt_im_katalog_ist_fehler(self) -> None:
        self._schreibeKatalog(_katalog({}))
        self._schreibeSwiftDatei("Ansicht.swift", 'Picker("regeln.formular.betrag", selection: $x) { }')
        self.assertEqual(self._pruefen(), 1)

    # 4. Lokalisierter Chart-Schlüssel (über String(localized:), D-3-Muster) wird erkannt.
    def test_lokalisierter_chart_schluessel_wird_erkannt(self) -> None:
        self._schreibeKatalog(_katalog({"auswertungen.chart.summe": _uebersetzt("Summe")}))
        self._schreibeSwiftDatei(
            "AuswertungenAnsicht.swift",
            'private static let chartBeschriftungSumme = String(localized: "auswertungen.chart.summe")\n'
            "// Verwendung: .value(Self.chartBeschriftungSumme, betrag)",
        )
        self.assertEqual(self._pruefen(), 0, "Über String(localized:) referenzierter Schlüssel muss als verwendet gelten")

        # Fehlt derselbe Schlüssel im Katalog, muss genau dieselbe Quelle den Fehler auslösen –
        # das belegt, dass der `.value(...)`-Pfad tatsächlich über String(localized:) geprüft wird.
        self._schreibeKatalog(_katalog({}))
        self.assertEqual(self._pruefen(), 1)

    # Technische, nicht-lokalisierungsbezogene Literale im selben Punktschreibweise-Muster
    # (accessibilityIdentifier, SF-Symbol-Namen) dürfen nicht pauschal als fehlender
    # Übersetzungsschlüssel fehlklassifiziert werden (Befund 2).
    def test_technische_literale_werden_nicht_fehlklassifiziert(self) -> None:
        self._schreibeKatalog(_katalog({}))
        self._schreibeSwiftDatei(
            "Ansicht.swift",
            'Label("regeln.titel", systemImage: "arrow.triangle.2.circlepath")\n'
            '    .accessibilityIdentifier("ausgabenliste.filter.zeitraum")\n',
        )
        # "regeln.titel" fehlt im Katalog und muss weiterhin als Fehler erkannt werden – nur
        # "arrow.triangle.2.circlepath" (systemImage) und "ausgabenliste.filter.zeitraum"
        # (accessibilityIdentifier) dürfen NICHT mitgezählt werden.
        fehlercode = self._pruefen()
        self.assertEqual(fehlercode, 1)
        # Ergänzender Beleg: Werden auch noch "regeln.titel" übersetzt UND die beiden technischen
        # Literale ignoriert, muss die Prüfung sauber durchlaufen.
        self._schreibeKatalog(_katalog({"regeln.titel": _uebersetzt("Regeln")}))
        self.assertEqual(self._pruefen(), 0)

    # 5. Deutscher Quelltext als Schlüssel → kein Fehler.
    def test_deutscher_quelltext_als_schluessel_ist_kein_fehler(self) -> None:
        self._schreibeKatalog(_katalog({"Blau": {}}))
        self.assertEqual(self._pruefen(), 0)

    # 6. Formatzeichenfolge → kein Fehler, auch unübersetzt.
    def test_formatzeichenfolge_ist_kein_fehler(self) -> None:
        self._schreibeKatalog(
            _katalog({"%lld → %lld": _uebersetzt("%1$lld → %2$lld", state="new")})
        )
        self.assertEqual(self._pruefen(), 0)

    # 7. `normalisieren` erhält semantisch sämtliche Schlüssel und Werte (verlustfreier Rundlauf).
    def test_normalisieren_ist_verlustfrei(self) -> None:
        original = _katalog(
            {
                "allgemein.abbrechen": _uebersetzt("Abbrechen"),
                "%lld → %lld": _uebersetzt("%1$lld → %2$lld", state="new"),
                "Blau": {},
                "auswertungen.chart.summe": _uebersetzt("Summe"),
            }
        )
        # Bewusst NICHT in kanonischer Form geschrieben (kompakte Separatoren, unsortiert,
        # ensure_ascii) – genau das reproduziert Xcodes abweichende Formatierung.
        self.katalogPfad.write_text(
            json.dumps(original, ensure_ascii=True, sort_keys=False, separators=(",", ":")),
            encoding="utf-8",
        )

        werkzeug.normalisieren(self.katalogPfad)

        with self.katalogPfad.open(encoding="utf-8") as f:
            normalisiert = json.load(f)
        self.assertEqual(normalisiert, original)

        text = self.katalogPfad.read_text(encoding="utf-8")
        self.assertTrue(text.endswith("\n"))
        self.assertEqual(text, json.dumps(original, ensure_ascii=False, indent=2, sort_keys=True) + "\n")

    # 8. Ungültige sourceLanguage → Fehler.
    def test_ungueltige_sourcelanguage_ist_fehler(self) -> None:
        self._schreibeKatalog(_katalog({}, sourceLanguage="en"))
        self.assertEqual(self._pruefen(), 1)


if __name__ == "__main__":
    unittest.main()
