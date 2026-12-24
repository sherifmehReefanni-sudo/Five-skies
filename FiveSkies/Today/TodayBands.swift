import SwiftUI

/// What one horizon says.
struct TodayBand: Identifiable, Equatable {
    let prayer: Prayer
    /// "5:49 AM", or dashes while the place is not known.
    let time: String
    /// The plain line under the open name.
    let line: String
    /// "The dawn prayer", for someone new to Islam. nil otherwise.
    let plainLabel: String?
    /// The time and whether it is now, next and marked, for VoiceOver.
    let spokenState: String
    let isPrayed: Bool

    var id: String { prayer.rawValue }
}

/// What can be done on a horizon.
struct TodayBandActions {
    let open: (Prayer) -> Void
    /// Opened with VoiceOver: the reading place moves to the open name.
    let openSpoken: (Prayer) -> Void
    let toggle: (Prayer) -> Void
    let qibla: () -> Void
}

/// Places on the screen, for the stars that fly to the tile and for coming back to a scrolled page.
/// A plain box: they change on every frame of a move, and nothing has to be drawn again for them.
final class TodaySpots {
    var stars: [Prayer: CGPoint] = [:]
    var tile: CGPoint?
    var scroll: Double = 0
}

/// The words of the five horizons. They ride on them: drawn from the background's own numbers on
/// every frame of a move, and scrolling with the page like any other content.
struct TodayBands: View {
    let bands: [TodayBand]
    let open: Prayer
    let look: TodayLook
    let stage: WorldStage
    let layout: TodayWorldLayout
    let spots: TodaySpots
    let focus: AccessibilityFocusState<Prayer?>.Binding
    let actions: TodayBandActions
    let measured: (Prayer, TodayMeasure) -> Void

    @Environment(WorldCamera.self) private var camera

    var body: some View {
        WorldTimeline { numbers in
            // At rest in place until Today frames the background, and while another page does.
            let rides = camera.page == .today && numbers[WorldNumbers.bandHeight(0)] > 0
            let scroll = camera.scroll
            ZStack(alignment: .topLeading) {
                ForEach(Array(bands.enumerated()), id: \.element.id) { index, band in
                    let isOpen = band.prayer == open
                    let top = Self.settled(rides ? numbers.top(index) + scroll : layout.tops[index], at: layout.tops[index])
                    TodayBandView(
                        band: band,
                        isOpen: isOpen,
                        openness: rides ? numbers.openness(index) : (isOpen ? 1 : 0),
                        look: look,
                        width: stage.width,
                        closedHeight: layout.closedHeight,
                        spots: spots,
                        focus: focus,
                        actions: actions,
                        measured: measured
                    )
                    .equatable()
                    .offset(y: top + (index == 0 ? layout.header : TodayLook.crest) - stage.topInset)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    /// The background's numbers are rounded; at rest the words stand exactly where they belong, so
    /// scrolling the page does not lay them out again.
    private static func settled(_ top: Double, at goal: Double) -> Double {
        abs(top - goal) < 0.05 ? goal : top
    }
}

/// The two parts of an open horizon whose height depends on the text size.
enum TodayMeasure {
    case detail(Double)
    case buttons(Double)
}

/// One horizon: the name, which grows from small to large while it opens, the time beside it or under
/// it, the star, and in the open one the line and the buttons.
private struct TodayBandView: View {
    let band: TodayBand
    let isOpen: Bool
    /// 0 closed, 1 open. Runs a little past 1 on the spring.
    let openness: Double
    let look: TodayLook
    let width: Double
    let closedHeight: Double
    let spots: TodaySpots
    let focus: AccessibilityFocusState<Prayer?>.Binding
    let actions: TodayBandActions
    let measured: (Prayer, TodayMeasure) -> Void

    @Environment(\.fsSkin) private var skin
    @State private var nameWidth: Double

    init(
        band: TodayBand,
        isOpen: Bool,
        openness: Double,
        look: TodayLook,
        width: Double,
        closedHeight: Double,
        spots: TodaySpots,
        focus: AccessibilityFocusState<Prayer?>.Binding,
        actions: TodayBandActions,
        measured: @escaping (Prayer, TodayMeasure) -> Void
    ) {
        self.band = band
        self.isOpen = isOpen
        self.openness = openness
        self.look = look
        self.width = width
        self.closedHeight = closedHeight
        self.spots = spots
        self.focus = focus
        self.actions = actions
        self.measured = measured
        // A fair guess until it is measured, so the time does not jump on the first frame.
        _nameWidth = State(initialValue: look.nameSize * 0.55 * Double(band.prayer.displayName.count))
    }

    private var sky: WorldSky { WorldSky.of(band.prayer) }
    private var ink: Color { Color(hex: sky.ink) }
    private var amount: Double { min(1.06, max(0, openness)) }
    private var scale: Double { TodayLook.closedScale + (1 - TodayLook.closedScale) * amount }

    var body: some View {
        ZStack(alignment: .topLeading) {
            closedArea
            name
            closedTime
            // Not there at all while closed: its words would lie unseen over the horizons below.
            if isOpen || amount > 0.01 {
                openPart
            }
            star
        }
        .foregroundStyle(ink)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .contain)
    }

    /// The whole closed horizon opens it. A tap and not a button, so a sideways swipe that ends on it
    /// does not open it as well.
    private var closedArea: some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: closedHeight - 4)
            .contentShape(Rectangle())
            .onTapGesture { actions.open(band.prayer) }
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(Text(verbatim: band.prayer.displayName))
            .accessibilityValue(Text(verbatim: band.spokenState))
            .accessibilityHint(Text("Opens this prayer"))
            .accessibilityAction { actions.openSpoken(band.prayer) }
            .accessibilityAction(named: markActionName) { actions.toggle(band.prayer) }
            .accessibilityIdentifier("tile-\(band.prayer.rawValue)")
            .accessibilityHidden(isOpen)
            .allowsHitTesting(!isOpen)
            .offset(y: band.prayer == .fajr ? -4 : -14)
    }

    private var markActionName: Text {
        Text(verbatim: TodayWords.markAction(band.prayer, isPrayed: band.isPrayed))
    }

    private var name: some View {
        Text(verbatim: band.prayer.displayName)
            .font(TodayFont.name(skin, size: look.nameSize))
            .lineLimit(1)
            .fixedSize()
            .onGeometryChange(for: Double.self) { proxy in
                Double(proxy.size.width)
            } action: { value in
                nameWidth = value
            }
            // The font brings much air of its own; the words are placed without it.
            .frame(height: look.nameHeight)
            .accessibilityAddTraits(.isHeader)
            .accessibilityValue(Text(verbatim: band.spokenState))
            .accessibilityAction(named: markActionName) { actions.toggle(band.prayer) }
            .accessibilityIdentifier(isOpen ? "nextPrayerName" : "closedPrayerName")
            .accessibilityFocused(focus, equals: band.prayer)
            .accessibilityHidden(!isOpen)
            .scaleEffect(scale, anchor: .topLeading)
            .offset(x: TodayLook.margin, y: band.prayer == .fajr ? 4 * amount : 0)
            .allowsHitTesting(false)
    }

    /// Beside the small name, or under it at the accessibility text sizes. Gone as soon as it opens.
    private var closedTime: some View {
        let small = look.nameHeight * TodayLook.closedScale
        return Text(verbatim: band.time)
            .font(.body.weight(.semibold))
            .monospacedDigit()
            .lineLimit(1)
            .fixedSize()
            .frame(height: look.isStacked ? look.textLine : small)
            .offset(
                x: TodayLook.margin + (look.isStacked ? 0 : nameWidth * scale + 12),
                y: look.isStacked ? small + 2 : 0
            )
            .opacity(max(0, 1 - amount * 3))
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }

    private var openPart: some View {
        VStack(alignment: .leading, spacing: TodayLook.buttonGap) {
            TodayOpenDetail(band: band, sky: sky)
                .onGeometryChange(for: Double.self) { proxy in
                    Double(proxy.size.height)
                } action: { value in
                    measured(band.prayer, .detail(value))
                }
            TodayOpenButtons(band: band, sky: sky, toggle: actions.toggle, qibla: actions.qibla)
                .onGeometryChange(for: Double.self) { proxy in
                    Double(proxy.size.height)
                } action: { value in
                    measured(band.prayer, .buttons(value))
                }
        }
        .frame(width: max(0, width - 2 * TodayLook.margin), alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .offset(x: TodayLook.margin, y: look.nameHeight + 2 + 4 + (1 - amount) * 30)
        .opacity(min(1, max(0, amount * 2.4 - 1.4)))
        .allowsHitTesting(isOpen)
        .accessibilityHidden(!isOpen)
    }

    private var star: some View {
        Button {
            actions.toggle(band.prayer)
        } label: {
            TodayStar(isDone: band.isPrayed, ink: ink, tick: Color(hex: sky.onInk))
        }
        .buttonStyle(PressScaleButtonStyle(pressedScale: 0.85))
        .onGeometryChange(for: CGPoint.self) { proxy in
            let frame = proxy.frame(in: .global)
            return CGPoint(x: frame.midX, y: frame.midY)
        } action: { place in
            spots.stars[band.prayer] = place
        }
        // The same is offered on the horizon and by the button in the open one.
        .accessibilityHidden(true)
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(.trailing, 20)
        .offset(y: (look.closedWords - 44) / 2 + 5 + 9 * amount)
    }
}

/// Drawn again only when something it shows changes. Its line counts the minutes, so the actions it
/// holds are never older than that either.
extension TodayBandView: Equatable {
    nonisolated static func == (lhs: TodayBandView, rhs: TodayBandView) -> Bool {
        lhs.band == rhs.band && lhs.isOpen == rhs.isOpen && lhs.openness == rhs.openness
            && lhs.look == rhs.look && lhs.width == rhs.width && lhs.closedHeight == rhs.closedHeight
    }
}

/// The time, the plain label and the line of the open horizon.
private struct TodayOpenDetail: View {
    let band: TodayBand
    let sky: WorldSky

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let label = band.plainLabel {
                Text(verbatim: label)
                    .font(.headline)
                    .padding(.vertical, 6)
                    .explainsTerm(GlossaryTerm(band.prayer))
                    .accessibilityIdentifier("nextPrayerPlainLabel")
            }
            Text(verbatim: band.time)
                .font(.title.weight(.semibold))
                .monospacedDigit()
                // Already said with the name.
                .accessibilityHidden(true)
            Text(verbatim: band.line)
                .font(.body)
                .accessibilityIdentifier("todayLine")
        }
        // Clouds pass behind these words by day.
        .modifier(TodaySkyWords(sky: sky))
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// White words get a soft dark edge, so they stay readable over a cloud. Dark words need none.
private struct TodaySkyWords: ViewModifier {
    let sky: WorldSky

    func body(content: Content) -> some View {
        content.fsSkyText(Color(hex: sky.ink), shadow: sky.ink == 0xFFFFFF ? 0.6 : 0, radius: 5, y: 1)
    }
}

private struct TodayOpenButtons: View {
    let band: TodayBand
    let sky: WorldSky
    let toggle: (Prayer) -> Void
    let qibla: () -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) { buttons }
            VStack(alignment: .leading, spacing: 10) { buttons }
        }
    }

    @ViewBuilder
    private var buttons: some View {
        let quiet = TodayLook.quietButton(on: sky)
        Button {
            toggle(band.prayer)
        } label: {
            HStack(spacing: 8) {
                if band.isPrayed {
                    Image(systemName: "checkmark")
                        .accessibilityHidden(true)
                }
                Text(band.isPrayed ? "Prayed" : "Mark as prayed")
            }
        }
        .buttonStyle(WorldButtonStyle(fill: Color(hex: sky.button), ink: Color(hex: sky.onButton)))
        .accessibilityLabel(Text(verbatim: TodayWords.markAction(band.prayer, isPrayed: band.isPrayed)))
        .accessibilityIdentifier("todayMarkButton")
        Button(action: qibla) {
            Text("Qibla")
        }
        .buttonStyle(WorldButtonStyle(fill: Color(hex: quiet.color, opacity: quiet.opacity), ink: Color(hex: sky.ink)))
        .accessibilityLabel(Text("Qibla"))
        .accessibilityHint(Text("Shows the direction of prayer"))
        .accessibilityIdentifier("todayQiblaButton")
    }
}

/// The eight-point star of a prayer: an outline, or filled with a tick once it is marked.
struct TodayStar: View {
    let isDone: Bool
    let ink: Color
    let tick: Color

    @Environment(\.motionEnabled) private var motionEnabled

    var body: some View {
        ZStack {
            ZStack {
                WorldStar()
                    .fill(ink)
                    .opacity(isDone ? 1 : 0)
                WorldStar()
                    .stroke(ink, style: StrokeStyle(lineWidth: 1.8, lineJoin: .round))
            }
            .rotationEffect(.degrees(isDone ? 45 : 0))
            TodayTick()
                .trim(from: 0, to: isDone ? 1 : 0)
                .stroke(tick, style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round))
                .opacity(isDone ? 1 : 0)
        }
        .frame(width: 34, height: 34)
        .frame(width: 44, height: 44)
        .contentShape(Rectangle())
        .animation(motionEnabled ? .spring(response: 0.45, dampingFraction: 0.6) : nil, value: isDone)
    }
}

private struct TodayTick: Shape {
    func path(in rect: CGRect) -> Path {
        let unit = min(rect.width, rect.height) / 34
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + 11.5 * unit, y: rect.minY + 17.4 * unit))
        path.addLine(to: CGPoint(x: rect.minX + 15.4 * unit, y: rect.minY + 21.2 * unit))
        path.addLine(to: CGPoint(x: rect.minX + 22.6 * unit, y: rect.minY + 13.4 * unit))
        return path
    }
}

enum TodayFont {
    /// The display font at an exact size: the names scale through `TodayLook`, not through the font.
    static func name(_ skin: FSSkin, size: Double) -> Font {
        if let font = FSFont.loadedName(for: skin) {
            return Font.custom(font, fixedSize: size)
        }
        return Font.system(size: size, weight: .bold)
    }
}
