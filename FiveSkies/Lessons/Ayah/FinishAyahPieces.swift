import SwiftUI

/// Draws a stored ayah in the lesson, always the whole stored string in one `Text`. The waiting word is
/// there from the start, with clear ink over its range (the way Memorize covers words). Placing it only
/// gives those same characters their ink back: nothing is laid over the ayah and nothing moves.
struct FinishAyahTextView: View {
    enum Mark: Equatable {
        case none
        /// This word (0 based) waits: clear ink.
        case hidden(Int)
        /// This word was just placed: gold ink.
        case placed(Int)
    }

    let words: HifzWords
    let size: CGFloat
    var mark: Mark = .none
    /// The ayah is complete and glows a little warmer.
    var isLit = false
    /// The coordinate space for `onGap`.
    var space = ""
    /// Told where the waiting word stands.
    var onGap: (CGRect) -> Void = { _ in }

    @State private var wordWidth: CGFloat = 0

    var body: some View {
        Text(Self.attributed(words, mark: mark))
            .font(QuranPalette.arabicFont(size: size))
            .foregroundStyle(isLit ? HandsOnInk.litText : Color.white)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .environment(\.layoutDirection, .rightToLeft)
            .quranSpeechLanguage("ar")
            .transaction { $0.animation = nil }
            .accessibilityLabel(spokenLabel)
            .backgroundPreferenceValue(Text.LayoutKey.self) { layouts in
                GeometryReader { proxy in
                    if case .hidden = mark, let first = layouts.first, let line = first.layout.last,
                       let gap = FinishAyahGap.rect(
                        line: line.typographicBounds.rect.offsetBy(dx: proxy[first.origin].x, dy: proxy[first.origin].y),
                        wordWidth: wordWidth, in: proxy.size) {
                        gapPlate(gap)
                    }
                }
                .environment(\.layoutDirection, .leftToRight)
            }
            .background { ruler }
            // Larger than this and the longest word would no longer fit the niche.
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    /// The empty place behind the line, under clear ink.
    private func gapPlate(_ gap: CGRect) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return shape
            .fill(HandsOnInk.gold.opacity(0.14))
            .overlay(shape.strokeBorder(HandsOnInk.gold.opacity(0.55), lineWidth: 2))
            .padding(.vertical, gap.height * 0.1)
            .frame(width: gap.width, height: gap.height)
            .onGeometryChange(for: CGRect.self) { [space] proxy in
                proxy.frame(in: .named(space))
            } action: { frame in
                onGap(frame)
            }
            .position(x: gap.midX, y: gap.midY)
            .accessibilityHidden(true)
    }

    /// Measures how wide the waiting word is. Never seen.
    @ViewBuilder
    private var ruler: some View {
        if case .hidden(let index) = mark {
            Text(verbatim: FinishAyahLesson.slice(words, index))
                .font(QuranPalette.arabicFont(size: size))
                .fixedSize()
                .quranSpeechLanguage("ar")
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.size.width
                } action: { width in
                    wordWidth = width
                }
                .hidden()
                .accessibilityHidden(true)
        }
    }

    /// VoiceOver reads the words that are shown, and says that one is missing.
    private var spokenLabel: Text {
        if case .hidden(let index) = mark {
            return ArabicSpeech.text([
                .arabic(FinishAyahLesson.spokenBefore(words, hidden: index)), .plain("One word is missing at the end.")
            ])
        }
        return ArabicSpeech.text([.arabic(words.text)])
    }

    /// The stored string as an AttributedString. The only change is the ink over one whole word range.
    static func attributed(_ words: HifzWords, mark: Mark) -> AttributedString {
        var attributed = AttributedString(words.text)
        let index: Int
        let ink: Color
        switch mark {
        case .none:
            return attributed
        case .hidden(let word):
            index = word
            ink = .clear
        case .placed(let word):
            index = word
            ink = HandsOnInk.gold
        }
        guard words.offsets.indices.contains(index) else { return attributed }
        let offsets = words.offsets[index]
        let scalars = attributed.unicodeScalars
        guard offsets.lowerBound < offsets.upperBound, offsets.upperBound <= scalars.count else { return attributed }
        let lower = scalars.index(scalars.startIndex, offsetBy: offsets.lowerBound)
        let upper = scalars.index(scalars.startIndex, offsetBy: offsets.upperBound)
        attributed[lower..<upper].foregroundColor = ink
        return attributed
    }
}

/// A copy of the chosen word on its way from the button to its place. It is gone the moment the real
/// word in the ayah gets its ink.
struct FlyingWord: View {
    struct Flight: Equatable {
        let word: String
        let from: CGPoint
        let to: CGPoint
        /// The size in the ayah, and how much smaller the word is on its button.
        let size: CGFloat
        let startScale: CGFloat
    }

    let flight: Flight
    let arrived: () -> Void

    @State private var part: CGFloat = 0

    var body: some View {
        Text(verbatim: flight.word)
            .font(QuranPalette.arabicFont(size: flight.size))
            .foregroundStyle(HandsOnInk.gold)
            .fixedSize()
            .quranSpeechLanguage("ar")
            .modifier(FlyingWordMotion(flight: flight, part: part))
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                withAnimation(.easeInOut(duration: 0.62)) {
                    part = 1
                } completion: {
                    arrived()
                }
            }
    }
}

private struct FlyingWordMotion: ViewModifier, Animatable {
    let flight: FlyingWord.Flight
    var part: CGFloat

    var animatableData: CGFloat {
        get { part }
        set { part = newValue }
    }

    func body(content: Content) -> some View {
        content
            .scaleEffect(flight.startScale + (1 - flight.startScale) * part)
            .position(FinishAyahGap.path(from: flight.from, to: flight.to, at: part))
    }
}

/// Shakes a wrong choice from side to side: animate `turns` from one whole number to the next.
struct GentleShake: ViewModifier, Animatable {
    var turns: CGFloat

    var animatableData: CGFloat {
        get { turns }
        set { turns = newValue }
    }

    func body(content: Content) -> some View {
        content.offset(x: 8 * CGFloat(sin(Double(turns) * 4 * Double.pi)))
    }
}

/// The tiled niche an ayah stands in: tiles in the band only, plain blue behind the words.
struct AyahNiche<Content: View>: View {
    let isLit: Bool
    @ViewBuilder let content: Content

    @Environment(\.motionEnabled) private var motion

    var body: some View {
        content
            .padding(.top, 88)
            .padding(.bottom, 24)
            .padding(.horizontal, 40)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                ZStack {
                    AyahNicheTiles()
                    AyahNicheGlow()
                        .opacity(isLit ? 1 : 0)
                        .animation(motion ? .easeOut(duration: 0.5) : nil, value: isLit)
                }
                .accessibilityHidden(true)
            }
    }
}

/// The two pointed arches of the niche, for a frame `size.width` wide. Numbers are for a width of 320.
enum AyahNicheArch {
    static func outer(in size: CGSize) -> Path {
        arch(in: size, side: 6, spring: 96, shoulder: 40, lean: 0.55, eave: 26, peak: 1.5)
    }

    static func inner(in size: CGSize) -> Path {
        arch(in: size, side: 28, spring: 106, shoulder: 60, lean: 0.62, eave: 50, peak: 27)
    }

    private static func arch(
        in size: CGSize, side: CGFloat, spring: CGFloat, shoulder: CGFloat, lean: CGFloat, eave: CGFloat, peak: CGFloat
    ) -> Path {
        let unit = size.width / 320
        let foot = size.height - 1.5
        let middle = size.width / 2
        let left = side * unit
        let right = size.width - left
        var path = Path()
        path.move(to: CGPoint(x: left, y: foot))
        path.addLine(to: CGPoint(x: left, y: spring * unit))
        path.addCurve(
            to: CGPoint(x: middle, y: peak * unit),
            control1: CGPoint(x: left, y: shoulder * unit),
            control2: CGPoint(x: middle * lean, y: eave * unit)
        )
        path.addCurve(
            to: CGPoint(x: right, y: spring * unit),
            control1: CGPoint(x: size.width - middle * lean, y: eave * unit),
            control2: CGPoint(x: right, y: shoulder * unit)
        )
        path.addLine(to: CGPoint(x: right, y: foot))
        path.closeSubpath()
        return path
    }
}

/// Drawn once and still.
private struct AyahNicheTiles: View {
    var body: some View {
        Canvas { context, size in
            guard size.width > 1, size.height > 1 else { return }
            let unit = size.width / 320
            let outer = AyahNicheArch.outer(in: size)
            let inner = AyahNicheArch.inner(in: size)
            var band = context
            band.clip(to: outer)
            band.fill(outer, with: .color(HandsOnTile.cobalt))
            let tile = 26 * unit
            // Moved by 4 so a star stands in the middle of the band on both sides.
            // Tiles that would lie wholly behind the blue are left out.
            let covered = CGRect(x: 28 * unit, y: 106 * unit, width: size.width - 56 * unit, height: size.height)
            for row in 0...Int(size.height / tile) {
                for column in -1...Int(size.width / tile) {
                    let box = CGRect(x: CGFloat(column) * tile + 4 * unit, y: CGFloat(row) * tile, width: tile, height: tile)
                    if covered.contains(CGRect(x: box.minX, y: box.minY, width: tile, height: 1)) { continue }
                    band.fill(corners(of: box, reach: 4 * unit), with: .color(HandsOnTile.red))
                    band.fill(WorldStar().path(in: box.insetBy(dx: 2 * unit, dy: 2 * unit)), with: .color(HandsOnTile.turquoise))
                    band.fill(Path(ellipseIn: box.insetBy(dx: 9.8 * unit, dy: 9.8 * unit)), with: .color(.white))
                }
            }
            context.fill(inner, with: .linearGradient(
                Gradient(colors: [HandsOnTile.insideTop, HandsOnTile.insideBottom]),
                startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            context.stroke(outer, with: .color(HandsOnInk.gold), lineWidth: 2.5)
            context.stroke(inner, with: .color(.white), lineWidth: 2)
        }
    }

    /// The four small triangles where tiles meet.
    private func corners(of box: CGRect, reach: CGFloat) -> Path {
        var path = Path()
        for (x, y) in [(box.minX, box.minY), (box.maxX, box.minY), (box.minX, box.maxY), (box.maxX, box.maxY)] {
            let inX = x < box.midX ? reach : -reach
            let inY = y < box.midY ? reach : -reach
            path.move(to: CGPoint(x: x, y: y))
            path.addLine(to: CGPoint(x: x + inX, y: y))
            path.addLine(to: CGPoint(x: x, y: y + inY))
            path.closeSubpath()
        }
        return path
    }
}

/// Lamp light from the point of the arch, when the ayah is complete. Smooth, with no shapes in it.
private struct AyahNicheGlow: View {
    var body: some View {
        Canvas { context, size in
            let unit = size.width / 320
            context.fill(AyahNicheArch.inner(in: size), with: .radialGradient(
                Gradient(colors: [HandsOnInk.gold.opacity(0.42), HandsOnInk.gold.opacity(0)]),
                center: CGPoint(x: size.width / 2, y: 34 * unit), startRadius: 0, endRadius: 190 * unit))
            context.stroke(AyahNicheArch.inner(in: size), with: .color(HandsOnInk.gold), lineWidth: 3)
        }
    }
}
