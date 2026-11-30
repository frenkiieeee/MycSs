import AppKit
import SwiftUI

/// `--cards-snapshot <png>`: every option card of the notch settings in one picture, for
/// judging them without opening the settings window (a `Form` is not drawn by the renderer).
enum OptionCardsSnapshot {

    @MainActor
    static func run(path: String) {
        let s = AppSettings.shared
        let gallery = VStack(alignment: .leading, spacing: 14) {
            OptionCards("Superficie", selection: .constant(s.notchSurface), options: AppSettings.NotchSurface.allCases,
                        label: \.title, preview: OptionPreview.surface)
            OptionCards("Movimiento", selection: .constant(AppSettings.NotchMotionStyle.smooth), options: AppSettings.NotchMotionStyle.allCases,
                        label: \.title, preview: OptionPreview.motion)
            OptionCards("Al abrirse", selection: .constant(AppSettings.NotchOpenStyle.sidesFirst), options: AppSettings.NotchOpenStyle.allCases,
                        label: \.title, preview: OptionPreview.openStyle)
            OptionCards("Canción nueva", selection: .constant(AppSettings.NotchPeekStyle.drop), options: AppSettings.NotchPeekStyle.allCases,
                        label: \.title, preview: OptionPreview.peek)
            OptionCards("Portada", selection: .constant(AppSettings.NotchCoverShape.vinyl), options: AppSettings.NotchCoverShape.allCases,
                        label: \.title, preview: OptionPreview.cover)
            OptionCards("Visualizador", selection: .constant(AppSettings.NotchVisualizerStyle.bars), options: AppSettings.NotchVisualizerStyle.allCases,
                        label: \.title, preview: OptionPreview.visualizer)
            OptionCards("Temporizador", selection: .constant(AppSettings.NotchTimerStyle.ruler), options: AppSettings.NotchTimerStyle.allCases,
                        label: \.title, preview: OptionPreview.timer)
            OptionCards("Color de acento", selection: .constant(AppSettings.NotchAccent.album), options: AppSettings.NotchAccent.allCases, width: 86,
                        label: \.title, preview: OptionPreview.accent)
            OptionCards("Forma en pantallas sin notch", selection: .constant(AppSettings.NotchPlainStyle.pill), options: AppSettings.NotchPlainStyle.allCases,
                        label: \.title, preview: OptionPreview.plain)
            OptionCards("En reposo", selection: .constant(AppSettings.NotchPlainRest.visible), options: AppSettings.NotchPlainRest.allCases,
                        label: \.title, preview: OptionPreview.rest)
            OptionCards("Indicador de volumen y brillo", selection: .constant(AppSettings.NotchHUDStyle.segments), options: AppSettings.NotchHUDStyle.allCases,
                        label: \.title, preview: OptionPreview.hud)
        }
        .padding(20)
        .frame(width: 700)
        .background(Color(nsColor: .windowBackgroundColor))
        let renderer = ImageRenderer(content: gallery)
        renderer.scale = 2
        guard let image = renderer.nsImage, let tiff = image.tiffRepresentation,
              let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:])
        else { return }
        try? png.write(to: URL(fileURLWithPath: path))
    }
}
