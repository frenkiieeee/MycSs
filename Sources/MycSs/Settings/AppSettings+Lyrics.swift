import AppKit
import Foundation
import SwiftUI

/// The lyrics screen: layout, font, highlight, background, content and animations.
extension AppSettings {

    // MARK: - Layout

    /// Whether the cover is on the right and the lyrics on the left.
    var coverOnRight: Bool {
        get { defaults.object(forKey: SettingKey.coverOnRight) as? Bool ?? false }
        set { defaults.set(newValue, forKey: SettingKey.coverOnRight) }
    }

    // MARK: - Look of the lyrics

    /// Whether the lines far from the active one are drawn a little smaller and
    /// out of focus, the way Apple Music does it, so the one being sung stands
    /// out. The movement of the column is still a plain translation.
    var lyricsDepth: Bool {
        get { defaults.object(forKey: SettingKey.lyricsDepth) as? Bool ?? true }
        set { defaults.set(newValue, forKey: SettingKey.lyricsDepth) }
    }

    // MARK: - Sync

    /// How much earlier (positive) or later the lyrics go than the player says, in
    /// seconds, for every song.
    var lyricsOffsetGlobal: Double {
        get { Self.clamp(defaults.object(forKey: SettingKey.lyricsOffset) as? Double ?? 0, -2, 2) }
        set { defaults.set(Self.clamp(newValue, -2, 2), forKey: SettingKey.lyricsOffset) }
    }

    /// The adjustment of single songs, by track key, on top of the general one.
    var lyricsSongOffsets: [String: Double] {
        get { defaults.object(forKey: SettingKey.lyricsSongOffsets) as? [String: Double] ?? [:] }
        set { defaults.set(newValue, forKey: SettingKey.lyricsSongOffsets) }
    }

    /// What the lyrics of this song are moved by.
    func lyricsOffset(for trackKey: String) -> Double {
        lyricsOffsetGlobal + (lyricsSongOffsets[trackKey] ?? 0)
    }

    /// Moves one song a step; back to zero forgets it.
    func adjustLyrics(of trackKey: String, by step: Double) {
        var all = lyricsSongOffsets
        let value = Self.clamp((all[trackKey] ?? 0) + step, -2, 2)
        all[trackKey] = abs(value) < 0.01 ? nil : value
        lyricsSongOffsets = all
    }

    // MARK: - Background

    /// The background style.
    var backgroundMode: BackgroundView.Mode {
        get {
            let raw = defaults.string(forKey: SettingKey.backgroundMode) ?? BackgroundView.Mode.glow.rawValue
            return BackgroundView.Mode(rawValue: raw) ?? .glow
        }
        set { defaults.set(newValue.rawValue, forKey: SettingKey.backgroundMode) }
    }

    /// How fast the background animates, from 0 (still) to 2 (fast).
    var animationIntensity: Double {
        get {
            let value = defaults.object(forKey: SettingKey.animationIntensity) as? Double ?? 1.0
            return min(max(value, 0), 2)
        }
        set { defaults.set(newValue, forKey: SettingKey.animationIntensity) }
    }

    /// Whether the colours come from the album artwork.
    ///
    /// When off, a fixed accent colour is used instead. This is the switch that
    /// makes the album's colours actually reach the screen.
    var useArtworkColours: Bool {
        get { defaults.object(forKey: SettingKey.useArtworkColours) as? Bool ?? true }
        set { defaults.set(newValue, forKey: SettingKey.useArtworkColours) }
    }

    // MARK: - Lyrics

    /// How the active line is highlighted.
    enum LyricEffect: String, CaseIterable {
        /// The whole line is lit at once.
        case line
        /// The word being sung fills in progressively.
        case word
        /// The word being sung swells, its neighbours taper off.
        case fisheye

        var title: String {
            switch self {
            case .line: return tr("Línea completa")
            case .word: return tr("Palabra a palabra")
            case .fisheye: return tr("Palabra destacada")
            }
        }
    }

    /// The lyrics font.
    ///
    /// The default is the system font, which is Apple's own typeface (SF Pro).
    /// It cannot be named directly, CoreText refuses to hand out the system
    /// fonts by name, so it is represented by this sentinel and resolved
    /// through `NSFont.systemFont`.
    var fontName: String {
        get { defaults.string(forKey: SettingKey.fontName) ?? SystemFonts.systemFontSentinel }
        set { defaults.set(newValue, forKey: SettingKey.fontName) }
    }

    /// The lyrics font size.
    var fontSize: Double {
        get {
            let value = defaults.object(forKey: SettingKey.fontSize) as? Double ?? 42
            return min(max(value, 18), 88)
        }
        set { defaults.set(newValue, forKey: SettingKey.fontSize) }
    }

    /// The highlight style.
    var lyricEffect: LyricEffect {
        get {
            let raw = defaults.string(forKey: SettingKey.lyricEffect) ?? LyricEffect.word.rawValue
            return LyricEffect(rawValue: raw) ?? .word
        }
        set { defaults.set(newValue.rawValue, forKey: SettingKey.lyricEffect) }
    }

    /// How the words are timed.
    enum WordTiming: String, CaseIterable {
        /// The words are spread evenly inside their line.
        case even
        /// The words are spread following the natural length of each word, so a
        /// long word gets more time than a short one.
        case weighted

        var title: String {
            switch self {
            case .even: return tr("Proporcional a la longitud")
            case .weighted: return tr("Proporcional a la letra")
            }
        }
    }

    /// How the words inside a line are distributed.
    var wordTiming: WordTiming {
        get {
            let raw = defaults.string(forKey: SettingKey.wordTiming) ?? WordTiming.weighted.rawValue
            return WordTiming(rawValue: raw) ?? .weighted
        }
        set { defaults.set(newValue.rawValue, forKey: SettingKey.wordTiming) }
    }

    /// The font used for the lyrics.
    var lyricsFont: NSFont {
        SystemFonts.font(postScriptName: fontName, size: fontSize)
    }

    // MARK: - Content

    /// Whether the clock is shown.
    var showClock: Bool {
        get { defaults.object(forKey: SettingKey.showClock) as? Bool ?? true }
        set { defaults.set(newValue, forKey: SettingKey.showClock) }
    }

    /// Whether the clock goes away a few seconds after the lyrics appear, so the
    /// screen is only the song. On by default.
    var clockAutoHide: Bool {
        get { defaults.object(forKey: SettingKey.clockAutoHide) as? Bool ?? true }
        set { defaults.set(newValue, forKey: SettingKey.clockAutoHide) }
    }

    /// How many seconds the clock stays before it goes.
    var clockAutoHideSeconds: Double {
        get { min(max(defaults.object(forKey: SettingKey.clockAutoHideSeconds) as? Double ?? 3, 1), 60) }
        set { defaults.set(newValue, forKey: SettingKey.clockAutoHideSeconds) }
    }

    /// Whether moving the mouse brings the clock back.
    var clockRevealOnMove: Bool {
        get { defaults.object(forKey: SettingKey.clockRevealOnMove) as? Bool ?? false }
        set { defaults.set(newValue, forKey: SettingKey.clockRevealOnMove) }
    }

    /// Whether the album artwork is shown.
    var showArtwork: Bool {
        get { defaults.object(forKey: SettingKey.showArtwork) as? Bool ?? true }
        set { defaults.set(newValue, forKey: SettingKey.showArtwork) }
    }

    /// Whether the title and artist are shown.
    var showTrackInfo: Bool {
        get { defaults.object(forKey: SettingKey.showTrackInfo) as? Bool ?? true }
        set { defaults.set(newValue, forKey: SettingKey.showTrackInfo) }
    }

    /// The side length of the artwork, in points.
    var artworkSize: Double {
        get {
            let value = defaults.object(forKey: SettingKey.artworkSize) as? Double ?? 400
            return min(max(value, 160), 700)
        }
        set { defaults.set(newValue, forKey: SettingKey.artworkSize) }
    }

    /// How long the colour transition between tracks lasts, in seconds.
    var crossFadeSeconds: Double {
        get {
            let value = defaults.object(forKey: SettingKey.crossFadeSeconds) as? Double ?? 1.2
            return min(max(value, 0), 4)
        }
        set { defaults.set(newValue, forKey: SettingKey.crossFadeSeconds) }
    }

    // MARK: - Entrance

    /// How the overlay appears when the screen is locked.
    enum Entrance: String, CaseIterable {
        /// The overlay fades in and grows slightly.
        case fade
        /// The overlay falls in from the top.
        case fall
        /// The overlay rises from the bottom.
        case rise

        var title: String {
            switch self {
            case .fade: return tr("Aparecer suave")
            case .fall: return tr("Caer desde arriba")
            case .rise: return tr("Subir desde abajo")
            }
        }
    }

    /// How the screen changes when the song does.
    enum SongTransition: String, CaseIterable {
        case off, fade, glide, cinematic

        var title: String {
            switch self {
            case .off: return tr("Sin animación")
            case .fade: return tr("Fundido")
            case .glide: return tr("Deslizar")
            case .cinematic: return tr("Cinematográfica")
            }
        }
    }

    var songTransition: SongTransition {
        get { SongTransition(rawValue: defaults.string(forKey: SettingKey.songTransition) ?? "") ?? .cinematic }
        set { defaults.set(newValue.rawValue, forKey: SettingKey.songTransition) }
    }

    /// How long the change takes, in seconds.
    var songTransitionSeconds: Double {
        get { min(max(defaults.object(forKey: SettingKey.songTransitionSeconds) as? Double ?? 0.8, 0.25), 1.8) }
        set { defaults.set(newValue, forKey: SettingKey.songTransitionSeconds) }
    }

    /// The entrance animation.
    var entranceAnimation: Entrance {
        get {
            let raw = defaults.string(forKey: SettingKey.entranceAnimation) ?? Entrance.fade.rawValue
            return Entrance(rawValue: raw) ?? .fade
        }
        set { defaults.set(newValue.rawValue, forKey: SettingKey.entranceAnimation) }
    }

    // MARK: - Volume and brightness on the lock screen

    /// Whether the volume and brightness indicator shows on the lock screen (only there:
    /// not over the desktop, where the system draws its own).
    var lockHUD: Bool {
        get { defaults.object(forKey: SettingKey.lockHUD) as? Bool ?? true }
        set { defaults.set(newValue, forKey: SettingKey.lockHUD) }
    }

    /// How that indicator comes and goes.
    enum LockHUDAnimation: String, CaseIterable {
        case fade, slide, grow, pop, drop, blur

        var title: String {
            switch self {
            case .fade: return tr("Fundido")
            case .slide: return tr("Deslizar desde arriba")
            case .grow: return tr("Crecer")
            case .pop: return tr("Rebote")
            case .drop: return tr("Caída con rebote")
            case .blur: return tr("Desenfoque")
            }
        }

        /// What the indicator does when it appears and disappears.
        var transition: AnyTransition {
            switch self {
            case .fade:
                return .opacity
            case .slide:
                return .move(edge: .top).combined(with: .opacity)
            case .grow:
                return .scale(scale: 0.5, anchor: .topTrailing).combined(with: .opacity)
            case .pop:
                return .scale(scale: 0.25, anchor: .topTrailing).combined(with: .opacity)
            case .drop:
                return .offset(y: -140).combined(with: .opacity)
            case .blur:
                return AnyTransition(.blurReplace).combined(with: .scale(scale: 0.92, anchor: .topTrailing))
            }
        }

        /// The curve that goes with it.
        var animation: Animation {
            switch self {
            case .fade: return .easeInOut(duration: 0.25)
            case .slide: return .smooth(duration: 0.4)
            case .grow: return .spring(response: 0.4, dampingFraction: 0.8)
            case .pop: return .spring(response: 0.45, dampingFraction: 0.5)
            case .drop: return .spring(response: 0.6, dampingFraction: 0.55)
            case .blur: return .smooth(duration: 0.45)
            }
        }
    }

    var lockHUDAnimation: LockHUDAnimation {
        get { LockHUDAnimation(rawValue: defaults.string(forKey: SettingKey.lockHUDAnimation) ?? "") ?? .slide }
        set { defaults.set(newValue.rawValue, forKey: SettingKey.lockHUDAnimation) }
    }
}
