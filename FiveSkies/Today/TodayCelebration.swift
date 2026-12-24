import SwiftUI

/// All five prayers are marked: the finished tile, large, for a moment. A tap anywhere closes it.
struct TodayCelebration: View {
    let close: () -> Void

    @Environment(\.motionEnabled) private var motionEnabled
    @Environment(WorldSparks.self) private var sparks
    @AccessibilityFocusState private var isRead: Bool
    @State private var isShown = false
    @State private var center: CGPoint?

    init(close: @escaping () -> Void) {
        self.close = close
    }

    static let colors: [Color] = Prayer.allCases.map { Color(hex: WorldSky.of($0).tile) } + [.white]

    var body: some View {
        let shown = isShown || !motionEnabled
        ZStack {
            Color(hex: WorldSky.nightGround.bottom, opacity: 0.88)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture(perform: close)
                .accessibilityHidden(true)
            ViewThatFits(in: .vertical) {
                words(shown)
                ScrollView { words(shown) }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, close)
        .task {
            if motionEnabled {
                withAnimation(.spring(response: 0.6, dampingFraction: 0.62)) { isShown = true }
            }
            try? await Task.sleep(for: .seconds(0.26))
            guard !Task.isCancelled else { return }
            isRead = true
            guard let center else { return }
            sparks.burst(at: center, colors: Self.colors, count: 60, speed: 360, radius: 8, gravity: 160, life: 1.7)
        }
    }

    private func words(_ shown: Bool) -> some View {
        VStack(spacing: 18) {
            WorldTile(done: Set(Prayer.allCases), lineWidth: 2)
                .frame(width: 210, height: 210)
                .scaleEffect(shown ? 1 : 0.1)
                .rotationEffect(.degrees(shown ? 0 : -135))
                .onGeometryChange(for: CGPoint.self) { proxy in
                    let frame = proxy.frame(in: .global)
                    return CGPoint(x: frame.midX, y: frame.midY)
                } action: { place in
                    center = place
                }
            Text("Five of five")
                .fsDisplayFont(size: 32, relativeTo: .title)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($isRead)
                .accessibilityIdentifier("fiveOfFive")
            Text("Today's tile is complete. It joins your wall.")
                .font(.body)
                .frame(maxWidth: 300)
            Button("Close", action: close)
                .buttonStyle(WorldButtonStyle(
                    fill: Color(hex: WorldSky.of(.isha).button),
                    ink: Color(hex: WorldSky.of(.isha).onButton)
                ))
                .accessibilityIdentifier("fiveOfFiveClose")
        }
        .multilineTextAlignment(.center)
        .foregroundStyle(Color(hex: WorldSky.of(.isha).ink))
        .padding(24)
        .frame(maxWidth: .infinity)
    }
}
