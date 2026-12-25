import Observation
import SwiftUI

/// The lyrics view: a stack of lines with the active one highlighted and the
/// active *word* filled in progressively.
///
/// The fill is driven by the interpolated playback position, so it advances
/// continuously inside a word rather than jumping from word to word. That
/// continuity is what makes it read as karaoke.
///
/// **How a line moves when the song does**: the lyrics are a tall column that
/// slides up and down, and the active line is kept in the middle of the
/// screen. The next line arrives from below and the previous one leaves at the
/// top. The movement is a translation, never a fade or a blur, so the eye can
/// follow the text instead of losing it.
///
/// **Why the movement is done by hand**: SwiftUI's own `scrollPosition` and
/// `scrollTo` do nothing on this system, the offset of the scroll view stays
/// where it is, so the column is moved with an offset instead. The offset is
/// worked out from the height of each line, which is measured as the lines are
/// laid out.
///
/// Two details make the movement smooth:
///
/// * **Every line always takes its place in the column**, but only the ones near the
///   screen have words in it (spec 027). The others are a gap of exactly the height they
///   were measured with, so nothing shifts when a line comes or goes. With the words of
///   the whole song in the tree, moving the column cost a fifth of a processor core.
/// * **A line looks the same whether it is active or not.** The karaoke words
///   measure exactly like the plain ones, so a line does not change height
///   when it becomes the active one.
struct LyricsView: View {

    /// The state of the column, one for each display: their widths differ, so the lines
    /// wrap, and measure, differently.
    ///
    /// It lives in an `@Observable` object rather than in `@State`, because the
    /// Command Line Tools do not ship the SwiftUI macros plugin that `@State`
    /// needs.
    @Bindable var layout: LyricsLayout
    /// In Low Power Mode there are no halos and nothing is out of focus (spec 027).
    @Bindable var screens = ScreenActivity.shared

    /// How the active line is highlighted.
    enum Effect {
        /// The whole line is lit.
        case line
        /// The word being sung fills in progressively.
        case word
        /// The word being sung swells, its neighbours taper off.
        case fisheye
    }

    /// The lyrics to display.
    var lyrics: Lyrics?
    /// The index of the active line.
    var activeIndex: Int?

    /// The model, used by the active line only.
    ///
    /// The active line reads the position from the model by itself, so that the
    /// column of seventy lines is not rebuilt sixty times a second: only the
    /// line that is being sung is.
    @Bindable var model: LyricsViewModel

    /// The colour of the text that has not been sung yet.
    var inactiveColor: Color = .white.opacity(0.42)

    /// The highlight style.
    var effect: AppSettings.LyricEffect = .word

    /// Font used for the lyrics.
    var font: Font = .system(size: 38, weight: .bold)

    var body: some View {
        if let lyrics, !lyrics.isEmpty {
            GeometryReader { geometry in
                ZStack(alignment: .topLeading) {
                    lines(lyrics, near: layout.window(
                        around: activeIndex, screen: geometry.size.height, count: lyrics.lines.count,
                        measuredFor: LyricsLayout.Measure(
                            width: geometry.size.width, font: font,
                            lines: lyrics.lines.count, first: lyrics.lines.first?.text ?? "",
                            last: lyrics.lines.last?.text ?? ""
                        )
                    ))
                        // The room above and below the lines, so that the first
                        // and the last one can be in the middle as well.
                        .padding(.vertical, geometry.size.height / 2)
                        // Room on the sides for the halo of the first and
                        // the last word: the halo of a line reaches about
                        // twenty points past the letters, and if the block
                        // ends there it is cut in a straight line.
                        .padding(.horizontal, 26)
                }
                .offset(y: -layout.offset)
            }
            // The letters fade in at the top and fade out at the bottom,
            // instead of being cut off by the edge of the block.
            //
            // The mask is on the reader and not on the column, because the
            // column is as tall as the whole song: the gradient has to be the
            // height of the part of it that is on screen.
            .mask {
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0),
                        .init(color: .white.opacity(0.3), location: 0.05),
                        .init(color: .white.opacity(0.65), location: 0.1),
                        .init(color: .white.opacity(0.88), location: 0.15),
                        .init(color: .white, location: 0.21),
                        .init(color: .white, location: 0.79),
                        .init(color: .white.opacity(0.88), location: 0.85),
                        .init(color: .white.opacity(0.65), location: 0.9),
                        .init(color: .white.opacity(0.3), location: 0.95),
                        .init(color: .clear, location: 1),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            .onPreferenceChange(LineHeightKey.self) { heights in
                // The heights only change when the text or the width changes.
                // Working the offset out again on every measurement would
                // interrupt the movement of the column, which is what makes it
                // look mechanical.
                guard layout.take(heights) else { return }
                layout.move(to: layout.target)
            }
            .onChange(of: activeIndex) { _, newValue in
                // The column follows the song.
                layout.move(to: newValue)
            }
            .onAppear {
                layout.move(to: activeIndex)
            }
        } else {
            Text(tr("Sin letras disponibles"))
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(.white.opacity(0.5))
        }
    }

    // MARK: - The column of lines

    /// Every line of the lyrics, one after the other. The ones out of `near` are a gap.
    private func lines(_ lyrics: Lyrics, near: ClosedRange<Int>) -> some View {
        VStack(alignment: .leading, spacing: LyricsLayout.spacing) {
            ForEach(Array(lyrics.lines.indices), id: \.self) { index in
                Group {
                    if index == activeIndex {
                        ActiveLine(
                            line: lyrics.lines[index],
                            index: index,
                            model: model,
                            inactiveColor: inactiveColor,
                            effect: effect,
                            font: font,
                            glows: !screens.savesPower
                        )
                    } else if near.contains(index) {
                        QuietLine(
                            line: lyrics.lines[index],
                            index: index,
                            inactiveColor: inactiveColor,
                            font: font
                        )
                    } else {
                        Color.clear.frame(height: layout.heights[index] ?? 0)
                    }
                }
                // The depth is applied *outside* the choice between the active
                // and the quiet line, so it belongs to the same view when the
                // song moves on and the change is animated instead of popping.
                .modifier(LineDepth(
                    distance: activeIndex.map { abs(index - $0) } ?? 2,
                    enabled: AppSettings.shared.lyricsDepth,
                    blurs: !screens.savesPower
                ))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Depth

    /// Makes the lines that are far from the active one a little smaller and a
    /// little out of focus, the way Apple Music does.
    ///
    /// Scale and blur are applied after the layout, so they do not change the
    /// height of a line: the column keeps measuring exactly as before and the
    /// movement stays a translation.
    private struct LineDepth: ViewModifier {
        let distance: Int
        let enabled: Bool
        let blurs: Bool

        func body(content: Content) -> some View {
            let d = enabled ? distance : 0
            content
                .scaleEffect(d == 0 ? 1 : 0.94, anchor: .leading)
                // The neighbours stay sharp; the blur starts two lines away and
                // stops growing at three points, so the text stays readable.
                .blur(radius: d <= 1 || !blurs ? 0 : min(Double(d - 1) * 0.9, 3))
                .animation(.smooth(duration: 0.6), value: d)
        }
    }

    // MARK: - Line

    /// A line that is not being sung.
    ///
    /// It is drawn with the same word flow as the active one, so that a line
    /// keeps its height when the song moves on to it, but with plain words: nothing in
    /// it is being filled. The two cross-fade when the song moves on (`LineDepth`).
    private struct QuietLine: View {
        var line: LyricLine
        var index: Int
        var inactiveColor: Color
        var font: Font

        var body: some View {
            WrappingHStack(spacing: 0, lineSpacing: 8) {
                ForEach(Array(line.words.enumerated()), id: \.offset) { _, word in
                    Text(word.text).fixedSize()
                }
            }
            .font(font)
            .foregroundStyle(inactiveColor)
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(MeasuredLine(index: index))
        }
    }

    /// The height of the line, so that the column knows how far it has to move to bring
    /// a line into the middle.
    private struct MeasuredLine: ViewModifier {
        let index: Int
        func body(content: Content) -> some View {
            content.background {
                GeometryReader { proxy in
                    Color.clear.preference(key: LineHeightKey.self, value: [index: proxy.size.height])
                }
            }
        }
    }

    /// The line that is being sung.
    ///
    /// It reads the position from the model, so it is the only part of the
    /// lyrics that is rebuilt while the song plays.
    private struct ActiveLine: View {
        var line: LyricLine
        var index: Int
        @Bindable var model: LyricsViewModel
        var inactiveColor: Color
        var effect: AppSettings.LyricEffect
        var font: Font
        /// The halo is off in Low Power Mode.
        var glows: Bool

        var body: some View {
            LyricsLine(
                line: line,
                index: index,
                accent: .white,
                inactive: inactiveColor,
                fills: model.wordFills,
                effect: effect,
                font: font,
                // Only the fisheye moves between two words.
                position: effect == .fisheye ? model.lyricsPosition : 0
            )
            // The halo: a shadow of the line, in white. A shadow is drawn
            // around the letters by the graphics system, so it is not cut at
            // the edge of the view the way a blurred copy is.
            .shadow(color: .white.opacity(glows ? 0.34 : 0), radius: glows ? 14 : 0)
        }
    }

    /// The words of the line being sung, one by one.
    private struct LyricsLine: View {
        var line: LyricLine
        /// The position of the line in the song, used to measure it.
        var index: Int
        var accent: Color
        var inactive: Color
        /// How much of each word has been sung.
        var fills: [Double]
        var effect: AppSettings.LyricEffect
        var font: Font
        /// The position of the song, for the fisheye effect.
        var position: TimeInterval

        var body: some View {
            WrappingHStack(spacing: 0, lineSpacing: 8) {
                ForEach(Array(line.words.enumerated()), id: \.offset) { offset, word in
                    let fill = offset < fills.count ? fills[offset] : 0
                    // The word is drawn with its own trailing space: that space
                    // is part of the word's own width, and trimming it away
                    // would run the words together ("diamantesdeboda").
                    GlowingWord(
                        text: word.text,
                        accent: accent,
                        inactive: inactive,
                        fill: fill,
                        font: font
                    )
                    // The fisheye effect: the word being sung is slightly
                    // larger, and its neighbours taper off. The change is
                    // continuous, so it reads as a swell rather than a jump.
                    .scaleEffect(fisheyeScale(for: word, fraction: fill), anchor: .leading)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(MeasuredLine(index: index))
        }

        /// The scale of a word in the fisheye effect.
        ///
        /// The word being sung swells while it is being sung, in the same
        /// continuous way as the fill, so it reads as a swell rather than a
        /// jump.
        private func fisheyeScale(for word: LyricWord, fraction: Double) -> CGFloat {
            guard effect == .fisheye else { return 1.0 }

            // Words that have not started yet shrink slightly as they approach.
            if fraction <= 0 {
                let untilStart = word.startTime - position
                guard untilStart < 2.0 else { return 0.96 }
                // Smoothly ramps from 0.90 to 0.96 as the word approaches.
                let approach = 1.0 - min(untilStart / 2.0, 1.0)
                return 0.90 + smoothstep(approach) * 0.06
            }

            // The word being sung swells up and settles back.
            let swell = smoothstep(fraction)
            return 0.96 + swell * 0.14
        }

        /// Smoothstep: a curve with no sudden change of direction at the ends.
        private func smoothstep(_ value: Double) -> Double {
            let clamped = min(max(value, 0), 1)
            return clamped * clamped * (3 - 2 * clamped)
        }
    }
}

/// The state of the column of lyrics.
///
/// It lives in an `@Observable` object rather than in `@State`, because the
/// Command Line Tools do not ship the SwiftUI macros plugin that `@State`
/// needs.
@Observable
final class LyricsLayout {

    /// One for each place the lyrics are shown in. They are kept here because the view is
    /// rebuilt often and a per-view state would be lost each time.
    @MainActor private static var all: [String: LyricsLayout] = [:]

    @MainActor
    static func of(_ place: String) -> LyricsLayout {
        if let known = all[place] { return known }
        let new = LyricsLayout()
        all[place] = new
        return new
    }

    /// The gap between two lines.
    static let spacing: CGFloat = 14

    /// The line the column is centred on.
    var target: Int?

    /// The height of each line, measured as the lines are laid out.
    private(set) var heights: [Int: CGFloat] = [:]

    /// What the heights were measured with. Another width, font or song, and every line
    /// has to be laid out and measured again.
    struct Measure: Equatable {
        var width: CGFloat
        var font: Font
        var lines: Int
        var first: String
        var last: String
    }
    @ObservationIgnored private var measure: Measure?

    /// The lines whose words are laid out: all of them until they are measured, and then
    /// the ones that can be on screen, with a few to spare on each side.
    func window(around index: Int?, screen: CGFloat, count: Int, measuredFor new: Measure) -> ClosedRange<Int> {
        let all = 0...max(count - 1, 0)
        if new != measure {
            // During the layout itself nothing observed can change: the old heights are
            // only marked as old, and `take` starts from nothing.
            measure = new
            isStale = true
        }
        guard !isStale, heights.count >= count, let lowest = heights.values.min() else { return all }
        let reach = Int((screen / 2 / max(lowest + Self.spacing, 12)).rounded(.up)) + 3
        let centre = index ?? 0
        // While the column travels to a far line (a jump in the song), everything it
        // passes over is there.
        let from = min(centre, travelFrom ?? centre), to = max(centre, travelFrom ?? centre)
        return max(from - reach, 0)...min(max(to + reach, from), all.upperBound)
    }
    @ObservationIgnored private var isStale = true

    /// Where the column is coming from, while it moves.
    private var travelFrom: Int?
    @ObservationIgnored private var travelTask: Task<Void, Never>?

    /// New measurements. Only the lines that are laid out measure; the others keep theirs.
    /// Returns whether anything changed.
    func take(_ new: [Int: CGFloat]) -> Bool {
        let merged = isStale ? new : heights.merging(new) { $1 }
        isStale = false
        guard merged != heights else { return false }
        heights = merged
        return true
    }

    /// How far the column is moved up, so that the active line is in the
    /// middle of the screen.
    var offset: CGFloat = 0

    /// Moves the column so that the given line is in the middle.
    ///
    /// The distance is the height of the lines above it plus half of its own
    /// height. The room above and below the lines is already there, so the
    /// first and the last line can be in the middle as well.
    ///
    /// **The line has to be measured first**: the height of the line that is
    /// just starting is not known until it has been laid out, and moving the
    /// column with a guess would start the movement in the wrong place and
    /// then jump to the right one when the measurement arrives. That jump is
    /// what makes the change of line look mechanical.
    func move(to index: Int?) {
        if let index, let old = target, abs(index - old) > 1 {
            travelFrom = old
            travelTask?.cancel()
            travelTask = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if !Task.isCancelled { self?.travelFrom = nil }
            }
        }
        target = index
        guard let index, heights[index] != nil else { return }

        var distance: CGFloat = 0
        for line in 0..<index {
            distance += (heights[line] ?? 0) + Self.spacing
        }
        distance += (heights[index] ?? 0) / 2

        // The movement is a spring: it slows down as it arrives instead of
        // stopping dead, which is what makes the change of line look like the
        // text is being carried rather than being teleported.
        withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
            offset = distance
        }
    }
}

/// The height of each line of the lyrics.
struct LineHeightKey: PreferenceKey {
    static var defaultValue: [Int: CGFloat] = [:]

    static func reduce(value: inout [Int: CGFloat], nextValue: () -> [Int: CGFloat]) {
        value.merge(nextValue()) { _, new in new }
    }
}
