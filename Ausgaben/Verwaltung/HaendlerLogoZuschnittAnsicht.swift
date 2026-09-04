import AusgabenDomain
import SwiftUI

/// Eigener quadratischer Zuschnitt für Händlerlogos (E-6, R-6): verschieben, hinein-/herauszoomen,
/// Live-Vorschau, „Übernehmen"/„Abbrechen".
///
/// Es gibt hinter `PhotosPicker` keine Systemkomponente für einen quadratischen Zuschnitt; die
/// Eigenimplementierung ist unvermeidbar und bleibt bewusst klein. **Die gesamte Mathematik liegt in
/// `LogoZuschnitt`** – diese Ansicht führt nur Zoomfaktor und Versatz als Zustand und stellt dar.
/// Damit ist die fehleranfällige Transformationsrechnung ohne Gesten und ohne Simulator prüfbar
/// (Risiko R-6).
///
/// Die Vorschau entspricht dem Ergebnis exakt, weil derselbe `rahmen`-Wert an
/// `HaendlerLogoAufbereiter.zuschneiden(...)` weitergereicht wird, der hier gezeichnet wird.
struct HaendlerLogoZuschnittAnsicht: View {
    let bild: UIImage
    /// Erhält die fertigen JPEG-Bytes des 512er-Zuschnitts – nie das Originalbild (E-5).
    ///
    /// Liefert bei Erfolg `nil` (die Ansicht schließt sich), bei einem Fehler dessen deutsche
    /// Beschreibung – dann bleibt der Zuschnitt mit unverändertem Zustand geöffnet, statt nach einem
    /// fehlgeschlagenen Speichern kommentarlos zu verschwinden.
    let onUebernehmen: (Data) async -> String?

    @Environment(\.dismiss) private var dismiss

    @State private var zoom: CGFloat = LogoZuschnitt.minimalerZoom
    @State private var versatz: CGPoint = .zero
    /// Der bei Gestenbeginn festgehaltene Stand – Gesten liefern kumulative Werte relativ dazu.
    @State private var zoomBasis: CGFloat = LogoZuschnitt.minimalerZoom
    @State private var versatzBasis: CGPoint = .zero
    @State private var wirdUebernommen = false
    @State private var fehlermeldung: String?

    /// Seitenlänge des Zuschnittsrahmens in Punkten. Fest statt geometrieabhängig, damit die
    /// übernommene Fläche nicht von der Gerätebreite abhängt.
    private let rahmen: CGFloat = 280

    private var bildgroesse: CGSize {
        CGSize(width: bild.size.width * bild.scale, height: bild.size.height * bild.scale)
    }

    private var massstab: CGFloat {
        LogoZuschnitt.basisMassstab(bildgroesse: bildgroesse, rahmen: rahmen) * zoom
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Text("haendler.logo.zuschnitt.hinweis")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)

                zuschnittsflaeche
                    .accessibilityIdentifier("haendler.logo.zuschnitt.flaeche")
                    .accessibilityElement()
                    .accessibilityLabel("haendler.logo.zuschnitt.zoom")
                    .accessibilityValue(Text(verbatim: "\(Int((zoom * 100).rounded())) %"))
                    // VoiceOver-Bedienung des Zooms ohne Kneifgeste (Matrix §9): Die Position bleibt
                    // dabei gültig, weil jede Zoomänderung den Versatz erneut begrenzt.
                    .accessibilityAdjustableAction { richtung in
                        switch richtung {
                        case .increment: zoomAendern(um: 0.25)
                        case .decrement: zoomAendern(um: -0.25)
                        @unknown default: break
                        }
                    }

                Spacer()
            }
            .padding(.top)
            .navigationTitle("haendler.logo.zuschnitt.titel")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("allgemein.abbrechen") { dismiss() }
                        .accessibilityIdentifier("haendler.logo.zuschnitt.abbrechen")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("haendler.logo.zuschnitt.uebernehmen") { uebernehmen() }
                        .accessibilityIdentifier("haendler.logo.zuschnitt.uebernehmen")
                        .disabled(wirdUebernommen)
                }
            }
            .disabled(wirdUebernommen)
            .alert(
                "fehler.stammdaten.titel",
                isPresented: Binding(
                    get: { fehlermeldung != nil },
                    set: { istPraesentiert in
                        if !istPraesentiert { fehlermeldung = nil }
                    }
                )
            ) {
                Button("allgemein.ok", role: .cancel) {}
            } message: {
                Text(fehlermeldung ?? "")
            }
        }
    }

    private var zuschnittsflaeche: some View {
        Image(uiImage: bild)
            .resizable()
            .frame(width: bildgroesse.width * massstab, height: bildgroesse.height * massstab)
            .offset(x: versatz.x, y: versatz.y)
            .frame(width: rahmen, height: rahmen)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(Color.secondary, lineWidth: 1)
            }
            .contentShape(Rectangle())
            .gesture(verschieben)
            .simultaneousGesture(zoomen)
    }

    private var verschieben: some Gesture {
        DragGesture()
            .onChanged { wert in
                versatz = begrenzt(
                    CGPoint(
                        x: versatzBasis.x + wert.translation.width,
                        y: versatzBasis.y + wert.translation.height
                    ),
                    zoom: zoom
                )
            }
            .onEnded { _ in versatzBasis = versatz }
    }

    private var zoomen: some Gesture {
        MagnifyGesture()
            .onChanged { wert in
                let neuerZoom = LogoZuschnitt.begrenzterZoom(zoomBasis * wert.magnification)
                zoom = neuerZoom
                // Beim Herauszoomen kann der bisherige Versatz einen leeren Rand freilegen – deshalb
                // wird er bei jeder Zoomänderung erneut begrenzt.
                versatz = begrenzt(versatz, zoom: neuerZoom)
            }
            .onEnded { _ in
                zoomBasis = zoom
                versatzBasis = versatz
            }
    }

    private func begrenzt(_ punkt: CGPoint, zoom: CGFloat) -> CGPoint {
        LogoZuschnitt.begrenzterVersatz(punkt, bildgroesse: bildgroesse, rahmen: rahmen, zoom: zoom)
    }

    private func zoomAendern(um schritt: CGFloat) {
        let neuerZoom = LogoZuschnitt.begrenzterZoom(zoom + schritt)
        zoom = neuerZoom
        zoomBasis = neuerZoom
        versatz = begrenzt(versatz, zoom: neuerZoom)
        versatzBasis = versatz
    }

    private func uebernehmen() {
        wirdUebernommen = true
        Task {
            defer { wirdUebernommen = false }
            do {
                let daten = try HaendlerLogoAufbereiter.zuschneiden(
                    bild: bild, rahmen: rahmen, zoom: zoom, versatz: versatz)
                if let fehler = await onUebernehmen(daten) {
                    fehlermeldung = fehler
                } else {
                    dismiss()
                }
            } catch {
                fehlermeldung = error.localizedDescription
            }
        }
    }
}
