import SwiftUI

/// The buttons at the foot of a standing sky. They stand on the next horizon and never move sideways off
/// the screen: side by side, or under one another where the text is large.
struct StandingSkyFoot<Buttons: View>: View {
    /// The height of the whole foot, without the safe area.
    let measured: (Double) -> Void
    @ViewBuilder let buttons: Buttons

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) { buttons }
            VStack(spacing: 10) { buttons }
        }
        .multilineTextAlignment(.center)
        // Keeps the buttons on the screen, which leaves the rest to the words.
        .dynamicTypeSize(...DynamicTypeSize.accessibility3)
        .padding(.horizontal, 24)
        .padding(.top, StandingSky.crest)
        .padding(.bottom, 10)
        .frame(maxWidth: .infinity)
        .onGeometryChange(for: Double.self) { proxy in
            Double(proxy.size.height)
        } action: { height in
            measured(height.rounded(.up))
        }
    }
}

extension View {
    /// Big display lines stand close together. The font itself brings more air than a title needs.
    @ViewBuilder
    func fsCloseLines() -> some View {
        if #available(iOS 26.0, *) {
            lineHeight(.multiple(factor: 1.14))
        } else {
            self
        }
    }

    /// Words on an open sky travel with it while it rises or sinks. `prayer` is the sky they stand on.
    func ridesSky(of prayer: Prayer, topInset: Double) -> some View {
        modifier(RidesSky(prayer: prayer, topInset: topInset))
    }
}

private struct RidesSky: ViewModifier {
    let prayer: Prayer
    let topInset: Double

    func body(content: Content) -> some View {
        let band = Prayer.allCases.firstIndex(of: prayer) ?? 0
        let rest = StandingSky.top(of: prayer, topInset: topInset)
        WorldTimeline { numbers in
            // Before the picture has a size there is nothing to ride on.
            let isFramed = numbers[WorldNumbers.bandHeight(band)] > 0
            content.offset(y: isFramed ? numbers.top(band) - rest : 0)
        }
    }
}
