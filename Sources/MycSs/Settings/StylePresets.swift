import Foundation
import Observation

/// Ready-made looks. Each one sets a handful of settings at once; the user can
/// then change any of them.
enum StylePreset: String, CaseIterable, Identifiable {
    case music, frenkiieeee, classic, minimal

    var id: String { rawValue }

    var title: String {
        switch self {
        case .music: return tr("Music")
        case .frenkiieeee: return "Frenkiieeee"
        case .classic: return tr("Clásico")
        case .minimal: return tr("Minimal")
        }
    }

    var summary: String {
        switch self {
        case .music: return tr("Portada difuminada de fondo, reloj de cristal y líneas con profundidad, como Apple Music.")
        case .frenkiieeee: return tr("Reloj grande en amarillo MycSs, resplandor de color y la mascota.")
        case .classic: return tr("El aspecto original: reloj fino, resplandor y líneas planas.")
        case .minimal: return tr("Solo la portada y la letra: sin reloj ni reproductor.")
        }
    }

    func apply(to s: AppSettings) {
        // What every look shares.
        s.clockShowDate = true
        s.clockAlignment = .centre
        s.coverOnRight = false
        s.showClock = true
        s.showArtwork = true
        s.showTrackInfo = true
        s.showPlayerControls = true
        s.centerCoverWithoutLyrics = true

        switch self {
        case .music:
            s.backgroundMode = .cover
            s.lyricsDepth = true
            s.clockWeight = .light
            s.clockDesign = .rounded
            s.clockColor = .glass
            s.clockSize = 96

        case .frenkiieeee:
            s.backgroundMode = .glow
            s.lyricsDepth = true
            s.clockWeight = .heavy
            s.clockDesign = .rounded
            s.clockColor = .yellow
            s.clockSize = 112

        case .classic:
            s.backgroundMode = .glow
            s.lyricsDepth = false
            s.clockWeight = .light
            s.clockDesign = .rounded
            s.clockColor = .white
            s.clockSize = 104

        case .minimal:
            s.backgroundMode = .cover
            s.lyricsDepth = true
            s.showClock = false
            s.showPlayerControls = false
            s.clockWeight = .light
            s.clockDesign = .rounded
            s.clockColor = .white
            s.clockSize = 96
        }
    }
}

/// Ready-made looks for the notch: motion, indicators and colour at once.
enum NotchLook: String, CaseIterable, Identifiable {
    case sober, showy, quick, glass, island, neon, retro, aurora

    var id: String { rawValue }

    var title: String {
        switch self {
        case .sober: return tr("Sobrio")
        case .showy: return tr("Vistoso")
        case .quick: return tr("Rápido")
        case .glass: return tr("Cristal")
        case .island: return tr("Isla")
        case .neon: return tr("Neón")
        case .retro: return tr("Retro")
        case .aurora: return tr("Aurora")
        }
    }

    var summary: String {
        switch self {
        case .sober: return tr("Se abre de golpe, cubierta cuadrada, barras blancas y solo el número al cambiar el volumen.")
        case .showy: return tr("Elástica, a los lados primero, disco que gira, onda del color del álbum y anillo de volumen.")
        case .quick: return tr("Respuesta inmediata, puntos amarillos y deslizador de volumen.")
        case .glass: return tr("Cristal que deja ver lo de detrás, borde de luz, acento blanco y rebote suave.")
        case .neon: return tr("Borde de neón rosa, resplandor, latido y apertura en zoom.")
        case .retro: return tr("Casete, grano, ámbar y la cinta corriendo.")
        case .aurora: return tr("Degradado del álbum, partículas, CD y apertura que se despliega.")
        case .island: return tr("Cristal teñido de ámbar, esquinas grandes, anillo de volumen y temporizador de regla.")
        }
    }

    func apply(to s: AppSettings) {
        // Every look sets the layers, so going from one to another leaves nothing behind.
        Self.layers(s)
        defer { extras(s) }
        switch self {
        case .sober:
            s.notchMotion = .smooth
            s.notchOpenStyle = .together
            s.notchPeekStyle = .drop
            s.notchVisualizerStyle = .bars
            s.notchHUDStyle = .minimal
            s.notchHUDNumber = .wheel
            s.notchHUDMotion = .smooth
            s.notchHUDEntrance = .fade
            s.notchAccent = .white
            s.notchCoverShape = .rounded
            Self.surface(s, .solid)
        case .showy:
            s.notchMotion = .bouncy
            s.notchOpenStyle = .sidesFirst
            s.notchPeekStyle = .sides
            s.notchVisualizerStyle = .wave
            s.notchHUDStyle = .ring
            s.notchHUDNumber = .counting
            s.notchHUDMotion = .elastic
            s.notchHUDEntrance = .pop
            s.notchAccent = .album
            s.notchCoverShape = .vinyl
            Self.surface(s, .solid)
        case .quick:
            s.notchMotion = .snappy
            s.notchOpenStyle = .together
            s.notchPeekStyle = .sides
            s.notchVisualizerStyle = .dots
            s.notchHUDStyle = .slider
            s.notchHUDNumber = .fixed
            s.notchHUDMotion = .glide
            s.notchHUDEntrance = .slide
            s.notchAccent = .yellow
            s.notchCoverShape = .rounded
            Self.surface(s, .solid)
        case .glass:
            s.notchMotion = .bouncy
            s.notchOpenStyle = .together
            s.notchPeekStyle = .drop
            s.notchVisualizerStyle = .wave
            s.notchHUDStyle = .slider
            s.notchHUDNumber = .wheel
            s.notchHUDMotion = .glide
            s.notchHUDEntrance = .fade
            s.notchAccent = .white
            s.notchCoverShape = .rounded
            Self.surface(s, .glass, glass: 0.6, corner: 1.15)
        case .neon:
            s.notchMotion = .bouncy
            s.notchOpenStyle = .zoom
            s.notchPeekStyle = .sides
            s.notchVisualizerStyle = .beat
            s.notchHUDStyle = .ring
            s.notchHUDNumber = .counting
            s.notchHUDMotion = .elastic
            s.notchHUDEntrance = .pop
            s.notchAccent = .rose
            s.notchCoverShape = .vinyl
            Self.surface(s, .solid)
        case .retro:
            s.notchMotion = .smooth
            s.notchOpenStyle = .drop
            s.notchPeekStyle = .drop
            s.notchVisualizerStyle = .mirror
            s.notchHUDStyle = .segments
            s.notchHUDNumber = .wheel
            s.notchHUDMotion = .smooth
            s.notchHUDEntrance = .slide
            s.notchAccent = .amber
            s.notchCoverShape = .cassette
            Self.surface(s, .solid, corner: 0.85, timer: .ruler)
        case .aurora:
            s.notchMotion = .slow
            s.notchOpenStyle = .unfold
            s.notchPeekStyle = .sides
            s.notchVisualizerStyle = .particles
            s.notchHUDStyle = .slider
            s.notchHUDNumber = .fixed
            s.notchHUDMotion = .glide
            s.notchHUDEntrance = .fade
            s.notchAccent = .album
            s.notchCoverShape = .cd
            Self.surface(s, .solid, corner: 1.3)
        case .island:
            s.notchMotion = .bouncy
            s.notchOpenStyle = .together
            s.notchPeekStyle = .drop
            s.notchVisualizerStyle = .wave
            s.notchHUDStyle = .ring
            s.notchHUDNumber = .counting
            s.notchHUDMotion = .elastic
            s.notchHUDEntrance = .pop
            s.notchAccent = .amber
            s.notchCoverShape = .rounded
            Self.surface(s, .tinted, glass: 0.5, corner: 1.3, timer: .ruler)
        }
    }

    /// The layers of spec 024, as they are with no look at all.
    private static func layers(_ s: AppSettings) {
        s.notchColor = "000000"
        s.notchGradient = .none
        s.notchBorder = .none
        s.notchGlow = false
        s.notchTexture = .none
        s.notchShadow = .auto
        s.notchLeadingContent = .cover
        s.notchTrailingContent = .visualizer
        s.notchTextSize = 1
        s.notchMusicEntrance = .grow
    }

    /// What the looks that show the layers off add.
    private func extras(_ s: AppSettings) {
        switch self {
        case .neon:
            s.notchBorder = .neon
            s.notchGlow = true
            s.notchMusicEntrance = .flash
        case .retro:
            s.notchTexture = .grain
            s.notchColor = "3A2412"
            s.notchTrailingContent = .remaining
            s.notchMusicEntrance = .drop
        case .aurora:
            s.notchGradient = .album
            s.notchShadow = .strong
            s.notchMusicEntrance = .wave
        default:
            break
        }
    }

    /// The surface part of a look (spec 016). Every look sets it, so going from one
    /// to another leaves nothing behind.
    private static func surface(
        _ s: AppSettings, _ surface: AppSettings.NotchSurface, glass: Double = 0.55,
        corner: Double = 1, timer: AppSettings.NotchTimerStyle = .presets
    ) {
        s.notchSurface = surface
        s.notchGlass = glass
        s.notchCorner = corner
        s.notchTimerStyle = timer
    }
}
