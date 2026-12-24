import SwiftUI

/// The top of Today, on the sky: a greeting for someone who gave a name, the date, which opens the
/// whole day, the settings, and today's tile, which leads to You. Below it, only when it matters:
/// where the times are for, and what to know about them.
struct TodayHeader: View {
    let greeting: String?
    let date: String
    /// The date with the weekday and the Gregorian day too, for VoiceOver.
    let spokenDate: String
    /// "Makkah · Set location" or "Locating…"; nil while a real place is in use.
    let place: String?
    let placeHint: String
    /// Substitute times, a moved phone, a city in another time zone. In the engine's own words.
    let notices: [String]
    let ink: Color
    /// The prayers whose fifth of the tile is filled. Follows the marks once the stars have arrived.
    let tile: Set<Prayer>
    /// Between midnight and Fajr the tile is still about the evening before.
    let tileIsLastNight: Bool
    /// Goes up each time a star arrives, so the tile gives a little jump.
    let arrivals: Int
    let spots: TodaySpots
    let openDay: () -> Void
    let openSettings: () -> Void
    let openPlace: () -> Void
    let openYou: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.motionEnabled) private var motionEnabled

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 0) {
                dateButton
                    .frame(maxWidth: .infinity, alignment: .leading)
                settingsButton
                tileButton
            }
            if let place {
                placeButton(place)
                    // Closer to the date than two full rows of buttons would stand.
                    .padding(.top, typeSize.isAccessibilitySize ? 0 : -10)
            }
            if !notices.isEmpty {
                notice
                    .padding(.top, 4)
                    .padding(.bottom, 10)
            }
        }
        .foregroundStyle(ink)
        .padding(.leading, TodayLook.margin)
        .padding(.trailing, 20)
    }

    private var dateButton: some View {
        Button(action: openDay) {
            VStack(alignment: .leading, spacing: 0) {
                if let greeting {
                    Text(verbatim: greeting)
                        .font(.subheadline)
                        .accessibilityIdentifier("greetingLine")
                }
                Text(verbatim: date)
                    .font(.callout.weight(.semibold))
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleButtonStyle(pressedScale: 0.96))
        .accessibilityLabel(Text(verbatim: [greeting, spokenDate].compactMap { $0 }.joined(separator: ". ")))
        .accessibilityHint(Text("Shows the full day"))
        .accessibilityIdentifier("openDayView")
    }

    private var settingsButton: some View {
        Button(action: openSettings) {
            Image(systemName: "gearshape")
                .font(.system(size: 18, weight: .semibold))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleButtonStyle(pressedScale: 0.9))
        .accessibilityLabel(Text("Settings"))
    }

    private var tileButton: some View {
        Button(action: openYou) {
            WorldTile(done: tile, field: ink.opacity(0.14), line: ink.opacity(0.7))
                .frame(width: 38, height: 38)
                .phaseAnimator([1.0, 1.4], trigger: arrivals) { view, scale in
                    view.scaleEffect(scale)
                } animation: { _ in
                    motionEnabled ? .spring(response: 0.3, dampingFraction: 0.6) : nil
                }
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleButtonStyle(pressedScale: 0.9))
        .onGeometryChange(for: CGPoint.self) { proxy in
            let frame = proxy.frame(in: .global)
            return CGPoint(x: frame.midX, y: frame.midY)
        } action: { place in
            spots.tile = place
        }
        .accessibilityLabel(Text(tileIsLastNight ? "Last night's tile" : "Today's tile"))
        .accessibilityValue(Text(verbatim: TodayWords.marked(tile.count)))
        .accessibilityHint(Text("Opens You"))
        .accessibilityIdentifier("todayTile")
    }

    private func placeButton(_ text: String) -> some View {
        Button(action: openPlace) {
            HStack(spacing: 6) {
                Image(systemName: "location")
                    .accessibilityHidden(true)
                Text(verbatim: text)
            }
            .font(.subheadline.weight(.semibold))
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleButtonStyle(pressedScale: 0.96))
        .accessibilityHint(Text(verbatim: placeHint))
        .accessibilityIdentifier("locationPill")
    }

    private var notice: some View {
        TodayNotice(lines: notices)
            .accessibilityIdentifier("todayTimesNotice")
    }
}

/// Plain lines about the times. Takes the colour of the words around it.
struct TodayNotice: View {
    let lines: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                Text(verbatim: line)
                    .font(.subheadline)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
