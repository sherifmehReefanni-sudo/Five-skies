import AVFoundation
import Combine
import SwiftUI
import UIKit

/// The bundled pictures and clips of the filmed lessons.
@MainActor
enum LessonPictures {
    private static let cache = NSCache<NSString, UIImage>()

    static func image(_ name: String) -> UIImage? {
        if let known = cache.object(forKey: name as NSString) { return known }
        guard let url = Bundle.main.url(forResource: name, withExtension: "jpg"),
              let image = UIImage(contentsOfFile: url.path) else { return nil }
        cache.setObject(image, forKey: name as NSString)
        return image
    }

    /// Reads and unpacks a picture off the main thread, so it is there when the step comes.
    static func prepare(_ name: String) async {
        guard cache.object(forKey: name as NSString) == nil,
              let url = Bundle.main.url(forResource: name, withExtension: "jpg"),
              let ready = await UIImage(contentsOfFile: url.path)?.byPreparingForDisplay() else { return }
        cache.setObject(ready, forKey: name as NSString)
    }

    static func clip(_ name: String) -> URL? {
        Bundle.main.url(forResource: name, withExtension: "mp4")
    }
}

/// Plays one filmed movement, once. The clips have no sound track and the player is muted, so it
/// never asks for the audio session: a recitation plays on (`AudioCoordinator` is not involved).
@MainActor
final class LessonFilmPlayer: ObservableObject {
    /// True from the moment a clip starts until it has played to its end.
    @Published private(set) var isMoving = false

    let player: AVPlayer
    private var current: String?
    private var next: (name: String, asset: AVURLAsset)?
    private var watches: Set<AnyCancellable> = []

    init() {
        player = AVPlayer()
        player.isMuted = true
        player.actionAtItemEnd = .pause
        player.automaticallyWaitsToMinimizeStalling = false
        // Not on a television, and the phone may sleep: it is a few seconds of picture.
        player.allowsExternalPlayback = false
        player.preventsDisplaySleepDuringVideoPlayback = false
        player.audiovisualBackgroundPlaybackPolicy = .pauses
    }

    func play(_ name: String) {
        if current == name, let item = player.currentItem, item.status != .failed {
            isMoving = true
            player.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero)
            player.play()
            return
        }
        guard let asset = asset(name) else {
            rest()
            return
        }
        let item = AVPlayerItem(asset: asset)
        watch(item)
        current = name
        isMoving = true
        player.replaceCurrentItem(with: item)
        player.play()
    }

    /// Shows the still at once.
    func rest() {
        player.pause()
        isMoving = false
    }

    /// Lets go of the clip when the lesson leaves the screen.
    func stop() {
        rest()
        watches = []
        current = nil
        next = nil
        player.replaceCurrentItem(with: nil)
    }

    func pause() { player.pause() }

    func resume() {
        if isMoving { player.play() }
    }

    /// Opens the next clip ahead of time.
    func prepare(_ name: String) async {
        guard next?.name != name, current != name, let url = LessonPictures.clip(name) else { return }
        let asset = AVURLAsset(url: url)
        next = (name, asset)
        _ = try? await asset.load(.isPlayable, .duration)
    }

    private func asset(_ name: String) -> AVURLAsset? {
        if let next, next.name == name { return next.asset }
        return LessonPictures.clip(name).map { AVURLAsset(url: $0) }
    }

    private func watch(_ item: AVPlayerItem) {
        watches = []
        for ended in [AVPlayerItem.didPlayToEndTimeNotification, AVPlayerItem.failedToPlayToEndTimeNotification] {
            NotificationCenter.default.publisher(for: ended, object: item)
                .receive(on: DispatchQueue.main)
                .sink { [weak self] _ in
                    MainActor.assumeIsolated {
                        guard let self else { return }
                        self.ended(item, brokeOff: ended == AVPlayerItem.failedToPlayToEndTimeNotification)
                    }
                }
                .store(in: &watches)
        }
        item.publisher(for: \.status)
            .filter { $0 == .failed }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.ended(item, brokeOff: true)
                }
            }
            .store(in: &watches)
    }

    /// A late note about an older clip, or about one that was started again, changes nothing.
    private func ended(_ item: AVPlayerItem, brokeOff: Bool) {
        guard item === player.currentItem else { return }
        if !brokeOff, item.status == .readyToPlay, item.duration.isNumeric, player.currentTime() < item.duration - CMTime(value: 1, timescale: 5) {
            return
        }
        isMoving = false
    }
}

/// The picture of the player and nothing else: no controls, no touches. Clear until its first frame.
private struct LessonFilmLayer: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> Picture {
        let view = Picture()
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        view.layerOfFilm?.videoGravity = .resize
        view.layerOfFilm?.player = player
        return view
    }

    func updateUIView(_ view: Picture, context: Context) {
        if view.layerOfFilm?.player !== player { view.layerOfFilm?.player = player }
    }

    static func dismantleUIView(_ view: Picture, coordinator: ()) {
        view.layerOfFilm?.player = nil
    }

    final class Picture: UIView {
        override static var layerClass: AnyClass { AVPlayerLayer.self }
        var layerOfFilm: AVPlayerLayer? { layer as? AVPlayerLayer }
    }
}

/// A bundled picture that fills its frame and shows the part `focus` says (0 the top, 1 the foot).
struct LessonPicture: View {
    let name: String
    var focus = LessonMedia.tileFocus

    var body: some View {
        Color.clear
            .overlay {
                LessonFill(aspect: LessonMedia.aspect, focus: focus) {
                    LessonStill(name: name)
                }
            }
            .clipped()
            .accessibilityHidden(true)
    }
}

private struct LessonStill: View {
    let name: String

    var body: some View {
        if let image = LessonPictures.image(name) {
            Image(uiImage: image).resizable()
        } else {
            LessonInk.film
        }
    }
}

/// Lays its content out at `aspect`, large enough to cover the frame, and slides it up or down so the
/// part at `focus` is seen.
private struct LessonFill<Content: View>: View {
    let aspect: Double
    let focus: Double
    @ViewBuilder let content: Content

    var body: some View {
        GeometryReader { proxy in
            let ratio = CGFloat(aspect)
            let width = max(proxy.size.width, proxy.size.height * ratio)
            let height = width / ratio
            content
                .frame(width: width, height: height)
                .offset(x: (proxy.size.width - width) / 2, y: (proxy.size.height - height) * CGFloat(focus))
        }
    }
}

/// The film on top of a lesson: the movement plays once and turns into the sharp still it ends on.
/// "Look closer" fades to the close-up. With motion off there are only stills.
struct LessonFilmView: View {
    let media: LessonMedia
    let still: Int
    /// The still the movement starts from, under the first frame of the clip.
    let previous: Int?
    let isNear: Bool
    @ObservedObject var film: LessonFilmPlayer

    @Environment(\.motionEnabled) private var motion

    var body: some View {
        ZStack {
            LessonFill(aspect: LessonMedia.aspect, focus: media.focus(still)) {
                ZStack {
                    // Pictures change at once; only the view of them glides.
                    LessonStill(name: media.still(still))
                        .transaction { $0.animation = nil }
                    if let previous, film.isMoving {
                        LessonStill(name: media.still(previous))
                            .transition(.identity)
                            .transaction { $0.animation = nil }
                    }
                    LessonFilmLayer(player: film.player)
                        .opacity(film.isMoving ? 1 : 0)
                        .animation(film.isMoving ? nil : .easeOut(duration: 0.3), value: film.isMoving)
                }
            }
            // The view follows the person down to the ground.
            .animation(motion ? .easeInOut(duration: 2.4) : nil, value: media.focus(still))
            LessonFill(aspect: 1, focus: 0.5) {
                LessonStill(name: media.closeUp(still))
            }
            .scaleEffect(isNear || !motion ? 1 : 0.82)
            .opacity(isNear ? 1 : 0)
            .animation(motion ? .easeOut(duration: 0.4) : nil, value: isNear)
        }
        .background(LessonInk.film)
        .clipped()
    }
}
