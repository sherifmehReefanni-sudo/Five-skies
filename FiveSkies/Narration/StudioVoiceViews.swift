import SwiftUI

/// The studio voice in the voice list and on the voice help sheet: download, progress, delete,
/// choose, and "Play sample". Shows nothing on a build without the voice engine.
/// Nothing downloads until Download is tapped, and mobile data is asked about first.
struct StudioVoiceRow: View {
    @ObservedObject private var store = StudioVoiceStore.shared
    @ObservedObject private var player = NarrationPlayer.shared
    @Environment(\.openURL) private var openURL
    @State private var asksCellular = false
    @State private var asksDelete = false

    private var isChosen: Bool {
        NarrationVoice.isStudio(player.savedVoiceID)
    }

    private var isSampling: Bool {
        NarrationVoice.isStudio(player.samplingVoiceID)
    }

    var body: some View {
        if StudioVoiceSupport.isBuiltIn {
            VStack(alignment: .leading, spacing: 8) {
                header
                controls
                licence
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(FSColor.panel))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(FSColor.hairline, lineWidth: 1))
            .accessibilityIdentifier("studioVoiceRow")
            .confirmationDialog(
                Text(verbatim: StudioVoice.cellularTitle),
                isPresented: $asksCellular,
                titleVisibility: .visible
            ) {
                Button(StudioVoice.cellularConfirm) {
                    store.download(allowsCellular: true)
                }
                .accessibilityIdentifier("studioVoiceCellularConfirm")
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(verbatim: StudioVoice.cellularMessage(megabytes: store.megabytes))
            }
            .confirmationDialog(
                Text(verbatim: StudioVoice.deleteTitle),
                isPresented: $asksDelete,
                titleVisibility: .visible
            ) {
                Button(StudioVoice.deleteLabel, role: .destructive) {
                    store.delete()
                }
                .accessibilityIdentifier("studioVoiceDeleteConfirm")
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(verbatim: StudioVoice.deleteMessage)
            }
        }
    }

    // MARK: - Parts

    @ViewBuilder
    private var header: some View {
        if store.state.isReady {
            Button {
                player.selectVoice(StudioVoice.voiceIdentifier)
            } label: {
                HStack(spacing: 10) {
                    titleBlock(title: StudioVoice.name, detail: isChosen ? StudioVoice.chosenDetail : StudioVoice.readyDetail)
                    Spacer(minLength: 0)
                    if isChosen {
                        Image(systemName: "checkmark")
                            .font(.body.weight(.heavy))
                            .foregroundStyle(FSColor.accent)
                            .accessibilityHidden(true)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressScaleButtonStyle())
            .accessibilityAddTraits(isChosen ? .isSelected : [])
            .accessibilityIdentifier("studioVoiceChoose")
        } else {
            titleBlock(title: StudioVoice.rowTitle(megabytes: store.megabytes), detail: StudioVoice.detail)
        }
    }

    @ViewBuilder
    private var controls: some View {
        switch store.state {
        case .notInstalled:
            fillButton(StudioVoice.downloadLabel, symbol: "arrow.down.circle.fill", identifier: "studioVoiceDownload") {
                startDownload()
            }
        case .downloading(let progress):
            VStack(alignment: .leading, spacing: 6) {
                ProgressView(value: min(1, max(0, progress)))
                    .tint(FSColor.accent)
                    .accessibilityIdentifier("studioVoiceProgress")
                HStack(spacing: 10) {
                    Text(verbatim: StudioVoice.progressLabel(progress))
                        .font(.footnote.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(FSColor.secondary)
                    Spacer(minLength: 0)
                    textButton(StudioVoice.cancelLabel, symbol: "xmark", identifier: "studioVoiceCancel") {
                        store.cancel()
                    }
                }
            }
        case .ready:
            HStack(spacing: 16) {
                textButton(
                    isSampling ? StudioVoice.stopSampleLabel : StudioVoice.sampleLabel,
                    symbol: isSampling ? "stop.fill" : "play.fill",
                    identifier: "studioVoiceSample"
                ) {
                    if isSampling {
                        player.stopSample()
                    } else {
                        player.playSample(voiceIdentifier: StudioVoice.voiceIdentifier)
                    }
                }
                Spacer(minLength: 0)
                textButton(StudioVoice.deleteLabel, symbol: "trash", identifier: "studioVoiceDelete") {
                    asksDelete = true
                }
            }
        case .failed(let message):
            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: message)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(FSColor.error)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("studioVoiceError")
                HStack(spacing: 16) {
                    textButton(StudioVoice.retryLabel, symbol: "arrow.clockwise", identifier: "studioVoiceDownload") {
                        startDownload()
                    }
                    Spacer(minLength: 0)
                    textButton(StudioVoice.deleteLabel, symbol: "trash", identifier: "studioVoiceDelete") {
                        store.delete()
                    }
                }
            }
        }
    }

    private var licence: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: StudioVoice.licenceNote)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(FSColor.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                if let url = URL(string: StudioVoiceManifest.licenceURL) {
                    openURL(url)
                }
            } label: {
                Text(verbatim: StudioVoice.licenceLinkLabel)
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(FSColor.accentSmallText)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressScaleButtonStyle())
            .accessibilityIdentifier("studioVoiceLicence")
        }
    }

    // MARK: - Helpers

    private func startDownload() {
        if store.needsCellularConsent {
            asksCellular = true
        } else {
            store.download(allowsCellular: false)
        }
    }

    private func titleBlock(title: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: title)
                .font(.body.weight(.heavy))
                .foregroundStyle(FSColor.text)
                .fixedSize(horizontal: false, vertical: true)
            Text(verbatim: detail)
                .font(.caption.weight(.semibold))
                .foregroundStyle(FSColor.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .multilineTextAlignment(.leading)
    }

    private func fillButton(
        _ title: String,
        symbol: String,
        identifier: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.subheadline.weight(.heavy))
                .foregroundStyle(FSColor.onAccent)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(FSColor.accent))
        }
        .buttonStyle(PressScaleButtonStyle())
        .accessibilityIdentifier(identifier)
    }

    private func textButton(
        _ title: String,
        symbol: String,
        identifier: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.footnote.weight(.heavy))
                .foregroundStyle(FSColor.accentSmallText)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleButtonStyle())
        .accessibilityIdentifier(identifier)
    }
}
