import SwiftUI

// The Arabic name of a surah travels from its row, or from the sun of the list, into the sun of the
// reader. The system's zoom transition is not used here: the pages are clear, so it would show the
// list through the reader, and its drag to close would fight with reading.
//
// Only the surah's name moves, never an ayah, and the ayahs of the page that comes in stay hidden
// until the name has landed, so nothing ever moves over Quran text.

@MainActor
@Observable
final class SurahNameFlights {
    enum Source: Hashable {
        case sun
        case row(Int)
    }

    struct Flight: Equatable {
        let id: Int
        let sura: Int
        /// As stored in the surah list.
        let name: String
        let from: CGRect
        /// Out of a sun the letters already have the sun's ink.
        let startsInSun: Bool
    }

    private(set) var flight: Flight?
    /// Where the name stands in the reader's sun, once that is on the screen.
    private(set) var destination: CGRect?

    /// Where the names are now. Written while the list scrolls, so nothing observes it.
    @ObservationIgnored private var places: [Source: CGRect] = [:]
    @ObservationIgnored private var landing: Task<Void, Never>?
    @ObservationIgnored private var count = 0

    /// Longer than the whole trip. Whatever happens, the reader is shown after this.
    static let longest: Double = 1.1

    func note(_ source: Source, at place: CGRect) {
        places[source] = place
    }

    /// Only for a surah that opens at its top: further down there is no sun to land in.
    static func canFly(motion: Bool, ayah: Int?, from place: CGRect?) -> Bool {
        guard motion, (ayah ?? 1) <= 1, let place else { return false }
        return place.width > 1 && place.height > 1
    }

    func takeOff(_ sura: Sura, ayah: Int?, from source: Source, motion: Bool) {
        end()
        guard Self.canFly(motion: motion, ayah: ayah, from: places[source]), let place = places[source] else { return }
        count += 1
        flight = Flight(id: count, sura: sura.number, name: sura.arabicName, from: place, startsInSun: source == .sun)
        landing = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.longest))
            guard !Task.isCancelled else { return }
            self?.end()
        }
    }

    func arrives(_ sura: Int, at place: CGRect) {
        guard flight?.sura == sura, place.width > 1, destination != place else { return }
        destination = place
    }

    func isFlying(to sura: Int) -> Bool {
        flight?.sura == sura
    }

    func end() {
        landing?.cancel()
        landing = nil
        if flight != nil { flight = nil }
        if destination != nil { destination = nil }
    }
}

/// Hides part of the reader while the name is on its way, and Quran text also until the ground stands
/// behind it, so no star ever shows through an ayah. With motion off nothing waits.
struct HiddenDuringNameFlight: ViewModifier {
    let sura: Int
    /// The name itself is swapped at once; the ayahs fade in.
    let fades: Bool
    /// The page is not ready for text yet.
    var isWaiting: Bool = false

    @Environment(SurahNameFlights.self) private var flights

    func body(content: Content) -> some View {
        let isHidden = isWaiting || flights.isFlying(to: sura)
        content
            .opacity(isHidden ? 0 : 1)
            .animation(fades && !isHidden ? .easeOut(duration: 0.3) : nil, value: isHidden)
    }
}

/// The name on its way, over the whole tab.
struct SurahNameFlightLayer: View {
    @Environment(SurahNameFlights.self) private var flights

    var body: some View {
        GeometryReader { proxy in
            let origin = proxy.frame(in: .global).origin
            if let flight = flights.flight {
                SurahNameOnItsWay(flight: flight, destination: flights.destination, origin: origin) {
                    flights.end()
                }
                .id(flight.id)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct SurahNameOnItsWay: View {
    let flight: SurahNameFlights.Flight
    let destination: CGRect?
    let origin: CGPoint
    let onLanded: () -> Void

    @Environment(WorldCamera.self) private var camera
    @State private var progress: Double = 0

    init(flight: SurahNameFlights.Flight, destination: CGRect?, origin: CGPoint, onLanded: @escaping () -> Void) {
        self.flight = flight
        self.destination = destination
        self.origin = origin
        self.onLanded = onLanded
    }

    var body: some View {
        let sunInk = Color(hex: QuranSkyInk.onSun(camera.sky))
        let end = destination ?? flight.from
        SurahNameInSun(arabicName: flight.name)
            .foregroundStyle(flight.startsInSun || progress > 0 ? sunInk : FSColor.accentSmallText)
            .modifier(SurahNamePath(
                progress: progress,
                from: CGPoint(x: flight.from.midX - origin.x, y: flight.from.midY - origin.y),
                to: CGPoint(x: end.midX - origin.x, y: end.midY - origin.y),
                // Both ends draw the same letters, so their widths give the size to start with.
                startScale: end.width > 1 ? flight.from.width / end.width : 1
            ))
            // Nothing is drawn until both ends are known: the row still shows the name.
            .opacity(destination == nil ? 0 : 1)
            .onChange(of: destination, initial: true) { _, place in
                guard place != nil, progress == 0 else { return }
                withAnimation(.timingCurve(0.3, 0.8, 0.25, 1, duration: 0.6)) {
                    progress = 1
                } completion: {
                    onLanded()
                }
            }
    }
}

/// A soft arc, a little larger on the way.
struct SurahNamePath: ViewModifier, Animatable {
    var progress: Double
    let from: CGPoint
    let to: CGPoint
    let startScale: CGFloat

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    static func place(_ t: Double, from: CGPoint, to: CGPoint) -> CGPoint {
        let bend = CGPoint(x: (from.x + to.x) / 2, y: min(from.y, to.y) - 30)
        let e = CGFloat(t), b = 1 - e
        return CGPoint(
            x: b * b * from.x + 2 * b * e * bend.x + e * e * to.x,
            y: b * b * from.y + 2 * b * e * bend.y + e * e * to.y
        )
    }

    static func scale(_ t: Double, start: CGFloat) -> CGFloat {
        start + (1 - start) * CGFloat(t) + 0.2 * CGFloat(sin(Double.pi * min(max(t, 0), 1)))
    }

    func body(content: Content) -> some View {
        content
            .scaleEffect(Self.scale(progress, start: startScale))
            .position(Self.place(progress, from: from, to: to))
    }
}
