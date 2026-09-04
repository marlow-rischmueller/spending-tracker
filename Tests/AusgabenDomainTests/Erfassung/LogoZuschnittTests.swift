import AusgabenDomain
import CoreGraphics
import Foundation
import Testing

/// P9.1 Schritt 7: die reine Zuschnittsmathematik (E-6, Risiko R-6).
///
/// Genau diese Rechnung ist der Grund, warum R-6 den Zuschnitt als Risiko führt: Sie ist ohne
/// Systemvorlage geschrieben und am Simulator nur über echte Gesten erreichbar. Hier wird sie
/// stattdessen direkt geprüft – Ausgangszustand, Verschieben, beide Zoomgrenzen, die Begrenzung an
/// **allen vier** Rändern und drei Seitenverhältnisse.
@Suite("LogoZuschnitt")
struct LogoZuschnittTests {
    private let rahmen: CGFloat = 300

    private func nahe(_ wert: CGFloat, _ erwartet: CGFloat, toleranz: CGFloat = 0.0001) -> Bool {
        abs(wert - erwartet) <= toleranz
    }

    // MARK: - Ausgangszustand

    @Test(
        "Ohne Zoom und ohne Versatz ist der Ausschnitt das zentrierte größtmögliche Quadrat",
        arguments: [
            CGSize(width: 1200, height: 800),
            CGSize(width: 800, height: 1200),
            CGSize(width: 900, height: 900),
        ]
    )
    func testAusgangszustandIstZentriertesQuadrat(bildgroesse: CGSize) {
        let rechteck = LogoZuschnitt.quellrechteck(
            bildgroesse: bildgroesse, rahmen: rahmen, zoom: 1, versatz: .zero)

        let seite = min(bildgroesse.width, bildgroesse.height)
        #expect(nahe(rechteck.width, seite))
        #expect(nahe(rechteck.height, seite))
        #expect(nahe(rechteck.midX, bildgroesse.width / 2))
        #expect(nahe(rechteck.midY, bildgroesse.height / 2))
    }

    @Test("Der Ausschnitt liegt bei jedem Zoom vollständig innerhalb des Bildes")
    func testAusschnittBleibtImBild() {
        let bildgroesse = CGSize(width: 1600, height: 900)
        for zoom in [1.0, 1.5, 2.0, 4.0] as [CGFloat] {
            for versatz in [CGPoint(x: -5000, y: -5000), CGPoint(x: 5000, y: 5000), CGPoint(x: 120, y: -80)] {
                let rechteck = LogoZuschnitt.quellrechteck(
                    bildgroesse: bildgroesse, rahmen: rahmen, zoom: zoom, versatz: versatz)
                #expect(rechteck.minX >= -0.0001)
                #expect(rechteck.minY >= -0.0001)
                #expect(rechteck.maxX <= bildgroesse.width + 0.0001)
                #expect(rechteck.maxY <= bildgroesse.height + 0.0001)
                #expect(nahe(rechteck.width, rechteck.height))
            }
        }
    }

    // MARK: - Verschieben und Begrenzung an allen Rändern

    @Test("Verschieben nach rechts zeigt den linken Bildbereich, nach links den rechten")
    func testVerschiebenVerschiebtDenAusschnittGegenlaeufig() {
        let bildgroesse = CGSize(width: 1600, height: 900)
        let nachRechts = LogoZuschnitt.quellrechteck(
            bildgroesse: bildgroesse, rahmen: rahmen, zoom: 1, versatz: CGPoint(x: 60, y: 0))
        let nachLinks = LogoZuschnitt.quellrechteck(
            bildgroesse: bildgroesse, rahmen: rahmen, zoom: 1, versatz: CGPoint(x: -60, y: 0))

        #expect(nachRechts.minX < nachLinks.minX)
    }

    @Test("Ein unbegrenzter Versatz wird an jedem der vier Ränder exakt bündig gestoppt")
    func testBegrenzungAnAllenVierRaendern() {
        // Querformat: waagerecht bleibt Spielraum, senkrecht nicht.
        let quer = CGSize(width: 1600, height: 900)
        let linksAnschlag = LogoZuschnitt.quellrechteck(
            bildgroesse: quer, rahmen: rahmen, zoom: 1, versatz: CGPoint(x: 99_999, y: 0))
        let rechtsAnschlag = LogoZuschnitt.quellrechteck(
            bildgroesse: quer, rahmen: rahmen, zoom: 1, versatz: CGPoint(x: -99_999, y: 0))
        #expect(nahe(linksAnschlag.minX, 0))
        #expect(nahe(rechtsAnschlag.maxX, quer.width))

        // Hochformat: senkrecht bleibt Spielraum, waagerecht nicht.
        let hoch = CGSize(width: 900, height: 1600)
        let obenAnschlag = LogoZuschnitt.quellrechteck(
            bildgroesse: hoch, rahmen: rahmen, zoom: 1, versatz: CGPoint(x: 0, y: 99_999))
        let untenAnschlag = LogoZuschnitt.quellrechteck(
            bildgroesse: hoch, rahmen: rahmen, zoom: 1, versatz: CGPoint(x: 0, y: -99_999))
        #expect(nahe(obenAnschlag.minY, 0))
        #expect(nahe(untenAnschlag.maxY, hoch.height))
    }

    @Test("Bei Mindestzoom gibt es in der kürzeren Richtung keinen Spielraum")
    func testKeinSpielraumInDerKurzenRichtung() {
        let quer = CGSize(width: 1600, height: 900)
        let begrenzt = LogoZuschnitt.begrenzterVersatz(
            CGPoint(x: 500, y: 500), bildgroesse: quer, rahmen: rahmen, zoom: 1)
        #expect(begrenzt.y == 0)
        #expect(begrenzt.x > 0)
    }

    // MARK: - Zoomgrenzen

    @Test("Der Zoom wird auf [1, 4] begrenzt")
    func testZoomgrenzen() {
        #expect(LogoZuschnitt.begrenzterZoom(0.1) == LogoZuschnitt.minimalerZoom)
        #expect(LogoZuschnitt.begrenzterZoom(-3) == LogoZuschnitt.minimalerZoom)
        #expect(LogoZuschnitt.begrenzterZoom(99) == LogoZuschnitt.maximalerZoom)
        #expect(LogoZuschnitt.begrenzterZoom(2.5) == 2.5)
        #expect(LogoZuschnitt.begrenzterZoom(.nan) == LogoZuschnitt.minimalerZoom)
    }

    @Test("Ein Zoom unterhalb des Mindestwerts kann keinen leeren Rand erzeugen")
    func testUnterschreitenDesMindestzoomsWirktNicht() {
        let bildgroesse = CGSize(width: 1200, height: 800)
        let zuKlein = LogoZuschnitt.quellrechteck(
            bildgroesse: bildgroesse, rahmen: rahmen, zoom: 0.2, versatz: .zero)
        let mindestens = LogoZuschnitt.quellrechteck(
            bildgroesse: bildgroesse, rahmen: rahmen, zoom: 1, versatz: .zero)
        #expect(zuKlein == mindestens)
    }

    @Test("Höheres Zoom verkleinert den Ausschnitt genau proportional")
    func testZoomVerkleinertDenAusschnittProportional() {
        let bildgroesse = CGSize(width: 1000, height: 1000)
        let einfach = LogoZuschnitt.quellrechteck(
            bildgroesse: bildgroesse, rahmen: rahmen, zoom: 1, versatz: .zero)
        let doppelt = LogoZuschnitt.quellrechteck(
            bildgroesse: bildgroesse, rahmen: rahmen, zoom: 2, versatz: .zero)
        let vierfach = LogoZuschnitt.quellrechteck(
            bildgroesse: bildgroesse, rahmen: rahmen, zoom: 4, versatz: .zero)

        #expect(nahe(doppelt.width, einfach.width / 2))
        #expect(nahe(vierfach.width, einfach.width / 4))
        #expect(nahe(vierfach.midX, bildgroesse.width / 2))
    }

    // MARK: - Entartete Eingaben

    @Test(
        "Ein leeres Bild oder ein leerer Rahmen liefert ein leeres Rechteck statt einer Division durch null",
        arguments: [
            (CGSize(width: 0, height: 0), CGFloat(300)),
            (CGSize(width: 100, height: 0), CGFloat(300)),
            (CGSize(width: 100, height: 100), CGFloat(0)),
        ]
    )
    func testEntarteteEingaben(bildgroesse: CGSize, rahmen: CGFloat) {
        let rechteck = LogoZuschnitt.quellrechteck(
            bildgroesse: bildgroesse, rahmen: rahmen, zoom: 1, versatz: .zero)
        #expect(rechteck == .zero)
        #expect(LogoZuschnitt.basisMassstab(bildgroesse: bildgroesse, rahmen: rahmen) == 0)
    }
}
