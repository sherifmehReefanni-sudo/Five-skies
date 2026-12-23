import SwiftUI

/// Whether the gallery opens by itself at launch: `-FSOpenTab you -FSGallery`, owner mode only.
enum FSGalleryLaunch {
    static let launchArgument = "-FSGallery"

    static func isRequested(
        arguments: [String] = ProcessInfo.processInfo.arguments,
        isOwner: Bool = OwnerMode.isOn
    ) -> Bool {
        isOwner && arguments.contains(launchArgument)
    }
}

/// Every shared component on one screen, for the owner and for screenshots. It reads and changes
/// nothing in the app. The switch at the top shows the other skin without leaving.
struct FSGallery: View {
    @Environment(\.fsSkin) private var appSkin
    @State private var chosenSkin: FSSkin?
    @State private var isOn = true
    @State private var count = 3
    @State private var isPlaying = false
    @State private var lightStatusBar = false
    @Namespace private var zoom

    init() {}

    private var skin: FSSkin { chosenSkin ?? appSkin }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                FSScreenTitle("Components", line: "What every screen is built from.", identifier: "galleryTitle")
                skinPicker
                heroes
                rows
                marks
                glass
                art
                words
                statusBar
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 32)
        }
        .fsGround()
        .fsScreenTitle("Components")
        .environment(\.fsSkin, skin)
        .environment(\.colorScheme, skin.isDark ? .dark : .light)
        .fsLightStatusBar(lightStatusBar)
    }

    private var skinPicker: some View {
        Picker("Skin", selection: Binding(get: { skin }, set: { chosenSkin = $0 })) {
            Text("Iznik").tag(FSSkin.iznik)
            Text("Mihrab").tag(FSSkin.mihrab)
        }
        .pickerStyle(.segmented)
        .accessibilityIdentifier("gallerySkin")
    }

    private var heroes: some View {
        VStack(alignment: .leading, spacing: 12) {
            FSGroupTitle("Hero")
            // The whole card is the link here, so its action is only a cue, and the screen grows out of it.
            NavigationLink {
                FSGalleryZoomed()
                    .fsZoomDestination(id: "gallery", in: zoom)
            } label: {
                FSHeroCard(
                    art: .star,
                    eyebrow: "Next step",
                    title: "One thing that matters now",
                    line: "One line that says why.",
                    action: FSHeroAction("Continue", symbol: "arrow.right")
                )
                .fsZoomSource(id: "gallery", in: zoom, cornerRadius: FSRadius.large)
            }
            .buttonStyle(PressScaleButtonStyle())
            .accessibilityIdentifier("galleryHero")

            ForEach(FSHeroArt.allCases.filter { $0 != .star }) { art in
                FSHeroCard(art: art, eyebrow: art.rawValue, title: "A drawn ground", line: "Line work from FSArt.")
            }
        }
    }

    private var rows: some View {
        FSRowGroup("Rows", note: "One panel, quiet rows, a line between each two.") {
            Button {} label: { FSRow("Title only", symbol: "calendar") }
            Button {} label: { FSRow("With a line", symbol: "book", line: "One short line under the title") }
            Button {} label: { FSRow("With a value", symbol: "bell", value: "10 min") }
            Button {} label: { FSRow("Leaves the app", symbol: "globe", trailing: .external) }
            Button { isOn.toggle() } label: { FSRow("Done or not", symbol: "flag", trailing: .check(isOn)) }
                .accessibilityAddTraits(isOn ? AccessibilityTraits.isSelected : AccessibilityTraits())
                .accessibilityIdentifier("galleryCheck")
        }
        .buttonStyle(FSRowButtonStyle())
    }

    private var marks: some View {
        VStack(alignment: .leading, spacing: 12) {
            FSGroupTitle("Marks")
            FSAdaptiveStack(spacing: 20) {
                FSProgressRing(value: Double(count) / 5, label: "Sample steps") {
                    FSRollingNumber(count).font(.headline)
                }
                FSCheck(isOn: false)
                FSCheck(isOn: isOn)
                Button("Add one") {
                    count = count % 5 + 1
                    isOn = count % 2 == 1
                }
                .buttonStyle(FSAccentButtonStyle())
                .accessibilityIdentifier("galleryAdd")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .fsCard()
        }
    }

    private var glass: some View {
        VStack(alignment: .leading, spacing: 12) {
            FSGroupTitle("Glass, for floating controls only")
            FSGlassGroup {
                HStack(spacing: 12) {
                    Button {
                        isPlaying.toggle()
                    } label: {
                        Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                            .fsSymbolSwap(value: isPlaying)
                            .frame(width: 44, height: 44)
                            .fsGlassControl(in: Circle())
                    }
                    .accessibilityLabel(isPlaying ? "Pause" : "Play")
                    Text("Go to")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 18)
                        .frame(minHeight: 44)
                        .fsGlassControl()
                }
                .foregroundStyle(FSColor.accent)
            }
            .buttonStyle(.plain)
            .padding(24)
            .frame(maxWidth: .infinity)
            .background { FSHeroGround(art: .lattice) }
            .clipShape(RoundedRectangle(cornerRadius: FSRadius.medium, style: .continuous))
        }
    }

    private var art: some View {
        VStack(alignment: .leading, spacing: 16) {
            FSGroupTitle("Art")
            HStack(spacing: 20) {
                FSArt.Star().fill(FSColor.accent).frame(width: 36, height: 36)
                FSArt.Rosette(folds: 12).stroke(FSColor.accent, lineWidth: 1).frame(width: 72, height: 72)
                FSArt.Niche().stroke(FSColor.accent, lineWidth: 1).frame(width: 56, height: 76)
                FSArt.Tick()
                    .stroke(FSColor.accent, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
                    .frame(width: 48, height: 48)
            }
            FSArt.Band().stroke(FSColor.accent, lineWidth: 1).frame(height: 26)
            FSArt.Lattice().stroke(FSColor.accent, lineWidth: 1).frame(height: 88).clipped()
            FSArt.Arcade(closed: false).stroke(FSColor.accent, lineWidth: 1).frame(height: 28)
        }
        .accessibilityHidden(true)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 8) {
            FSGroupTitle("Words")
            Text("Eyebrow").fsEyebrow()
            Text("Body text is the system font.").font(.body).foregroundStyle(FSColor.text)
            Text("Supporting text").font(.subheadline).foregroundStyle(FSColor.secondary)
        }
    }

    private var statusBar: some View {
        Toggle("Light status bar", isOn: $lightStatusBar)
            .tint(FSColor.accent)
            .foregroundStyle(FSColor.text)
            .fsCard()
            .accessibilityIdentifier("galleryStatusBar")
    }
}

/// What the sample hero grows into.
private struct FSGalleryZoomed: View {
    var body: some View {
        ScrollView {
            FSScreenTitle("Grown from its card", line: "Drag down or go back to return.", identifier: "galleryZoomed")
                .padding(.horizontal, 16)
        }
        .fsGround()
        .fsScreenTitle("Grown from its card")
    }
}

#if DEBUG
struct FSGallery_Previews: PreviewProvider {
    static var previews: some View {
        NavigationStack { FSGallery() }
            .environment(\.fsSkin, .iznik)
            .environment(\.motionEnabled, true)
    }
}
#endif
