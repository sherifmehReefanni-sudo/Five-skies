import SwiftUI

/// The living background: one shader over the whole screen. Every tab puts it behind its
/// `NavigationStack` with `WorldTab`; pages are clear and move the shared camera.
struct WorldBackdrop: View {
    @Environment(WorldCamera.self) private var camera
    @Environment(\.ambientMotionEnabled) private var ambient

    var body: some View {
        let isMoving = camera.isMoving
        let rest = camera.rest
        GeometryReader { proxy in
            TimelineView(.animation(minimumInterval: isMoving ? nil : AmbientPace.drift, paused: !isMoving && !ambient)) { context in
                WorldPicture(
                    // At rest the numbers are handed in: a paused timeline draws again only when what it
                    // was given has changed.
                    numbers: isMoving ? camera.numbers(at: max(context.date, Date.now)) : rest,
                    time: camera.skyTime(at: context.date, drifts: ambient),
                    size: proxy.size
                )
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

/// One still of the background.
struct WorldPicture: View {
    let numbers: WorldNumbers
    let time: Double
    let size: CGSize

    var body: some View {
        Rectangle()
            .fill(Color(hex: WorldSky.nightGround.middle))
            .colorEffect(ShaderLibrary.skyWorld(
                .float2(Float(size.width), Float(size.height)),
                .float(Float(time)),
                .floatArray(Array(numbers.values.prefix(WorldNumbers.shaderCount)))
            ))
    }
}

/// Draws its content with the background's numbers, every frame while the camera moves. For words
/// that ride on a horizon.
struct WorldTimeline<Content: View>: View {
    @Environment(WorldCamera.self) private var camera
    let content: (WorldNumbers) -> Content

    init(@ViewBuilder content: @escaping (WorldNumbers) -> Content) {
        self.content = content
    }

    var body: some View {
        let isMoving = camera.isMoving
        let rest = camera.rest
        TimelineView(.animation(minimumInterval: nil, paused: !isMoving)) { context in
            content(isMoving ? camera.numbers(at: max(context.date, Date.now)) : rest)
        }
    }
}

/// A tab standing on the living background. Put the tab's `NavigationStack` inside.
struct WorldTab<Content: View>: View {
    /// The page in front covers the sky, so it need not drift.
    var skyRests = false
    @ViewBuilder let content: Content

    var body: some View {
        ZStack {
            WorldBackdrop()
                .ambientMotionPaused(skyRests)
            content.arrivalRise()
        }
    }
}

extension View {
    /// Frames the background for this page: when it comes to the front, when its size, the hour or
    /// `value` changes. Also makes the page itself clear, so the background shows.
    /// `scroll` is the page's own scroll offset at the moment it returns to the front.
    func worldPage<Value: Equatable>(
        _ page: WorldPage,
        value: Value,
        scroll: @escaping () -> Double = { 0 },
        shot: @escaping (WorldStage) -> WorldShot
    ) -> some View {
        modifier(WorldPageModifier(page: page, value: value, scroll: scroll, shot: shot))
    }

    func worldPage(_ page: WorldPage, shot: @escaping (WorldStage) -> WorldShot) -> some View {
        worldPage(page, value: 0, shot: shot)
    }

    /// Lets the background follow this scroll view.
    func worldScroll(_ page: WorldPage) -> some View {
        modifier(WorldScrollModifier(page: page))
    }
}

private struct WorldPageModifier<Value: Equatable>: ViewModifier {
    let page: WorldPage
    let value: Value
    let scroll: () -> Double
    let shot: (WorldStage) -> WorldShot

    @Environment(WorldCamera.self) private var camera
    @Environment(WorldSparks.self) private var sparks: WorldSparks?
    @Environment(\.motionEnabled) private var motion
    @Environment(\.fsSkin) private var skin
    @State private var isInFront = false
    /// The page has framed the picture since it came to the front.
    @State private var hasShown = false

    func body(content: Content) -> some View {
        content
            .containerBackground(.clear, for: .navigation)
            .background {
                GeometryReader { proxy in
                    let stage = WorldStage(
                        width: proxy.size.width + proxy.safeAreaInsets.leading + proxy.safeAreaInsets.trailing,
                        height: proxy.size.height + proxy.safeAreaInsets.top + proxy.safeAreaInsets.bottom,
                        topInset: proxy.safeAreaInsets.top,
                        bottomInset: proxy.safeAreaInsets.bottom,
                        phase: camera.phase,
                        isDayGround: !skin.isDark
                    )
                    Color.clear
                        .onAppear {
                            isInFront = true
                            hasShown = false
                            // A star in flight never crosses Quran text.
                            if page == .quran || page == .reader || page == .lesson { sparks?.clear() }
                            come(on: stage)
                        }
                        .onDisappear {
                            isInFront = false
                            camera.leave(page)
                        }
                        // Another page framed the picture and went away again, as when a swipe back
                        // is let go half way: this one never left, so it takes the picture back.
                        .onChange(of: camera.vacancies) { _, _ in
                            guard isInFront, camera.page != page else { return }
                            come(on: stage)
                        }
                        .onChange(of: stage) { _, now in
                            guard isInFront, now.width > 1, now.height > 1 else { return }
                            if hasShown {
                                camera.update(page, shot: shot(now), animated: motion)
                            } else {
                                come(on: now)
                            }
                        }
                        .onChange(of: value) { _, _ in
                            guard isInFront, hasShown else { return }
                            camera.update(page, shot: shot(stage), animated: motion)
                        }
                }
            }
    }

    /// A page can appear before it has a size. It frames the picture as soon as it has one, so nothing
    /// ever moves in from a corner.
    private func come(on stage: WorldStage) {
        guard stage.width > 1, stage.height > 1 else { return }
        hasShown = true
        camera.show(page, shot: shot(stage), scroll: scroll(), animated: motion)
    }
}

private struct WorldScrollModifier: ViewModifier {
    let page: WorldPage
    @Environment(WorldCamera.self) private var camera

    func body(content: Content) -> some View {
        content.onScrollGeometryChange(for: Double.self) { geometry in
            Double(geometry.contentOffset.y + geometry.contentInsets.top)
        } action: { _, offset in
            camera.follow(page, scroll: offset)
        }
    }
}
