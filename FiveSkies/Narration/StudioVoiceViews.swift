import SwiftUI

/// The Five Skies voice on the Voice screen: its name, its state, the size, download with
/// progress, "Play sample", delete, and the credit and licence notice.
/// Shows nothing on a build without the voice engine (the Voice screen says so itself).
/// Nothing downloads until Download is tapped, and mobile data is asked about first.
struct StudioVoiceRow: View {
    @ObservedObject private var store = StudioVoiceStore.shared
    @ObservedObject private var player = NarrationPlayer.shared
    @Environment(\.openURL) private var openURL
    @State private var asksCellular = false
    @State private var asksDelete = false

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

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: StudioVoice.name)
                .font(.body.weight(.heavy))
                .foregroundStyle(FSColor.text)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("studioVoiceName")
            Text(verbatim: StudioVoice.stateLabel(store.state))
                .font(.subheadline.weight(.heavy))
                .monospacedDigit()
                .foregroundStyle(store.state.isReady ? FSColor.accentSmallText : FSColor.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("studioVoiceState")
            Text(verbatim: StudioVoice.detail)
                .font(.caption.weight(.semibold))
                .foregroundStyle(FSColor.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text(verbatim: StudioVoice.sizeLabel(megabytes: store.megabytes))
                .font(.caption.weight(.semibold))
                .foregroundStyle(FSColor.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("studioVoiceSize")
            if !store.state.isReady {
                Text(verbatim: StudioVoice.untilReady)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(FSColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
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
                    // The percentage is in the state line above.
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

/// The Voice screen: the one place to get, try or delete the Five Skies voice. There is no list
/// of voices to choose from. Pushed from Settings, and shown as a sheet by `NarrationVoiceSheet`.
struct NarrationVoiceScreen: View {
    @ObservedObject private var player = NarrationPlayer.shared

    init() {}

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(verbatim: "Five Skies reads English text aloud on this iPhone. Nothing is sent anywhere.")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(FSColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                if StudioVoiceSupport.isBuiltIn {
                    StudioVoiceRow()
                } else {
                    Text(verbatim: StudioVoice.unavailable)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(FSColor.text)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(FSColor.panel))
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(FSColor.hairline, lineWidth: 1))
                        .accessibilityIdentifier("studioVoiceUnavailable")
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 28)
        }
        .background(FSColor.ground.ignoresSafeArea())
        .accessibilityIdentifier("narrationVoiceList")
        .onAppear {
            player.refreshVoices()
        }
        .onDisappear {
            player.stopSample()
        }
    }
}

/// The Voice screen as its own sheet (from the control bar and the Quran player).
struct NarrationVoiceSheet: View {
    @Environment(\.dismiss) private var dismiss

    init() {}

    var body: some View {
        NavigationStack {
            NarrationVoiceScreen()
                .navigationTitle(Text(verbatim: "Voice"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Done") {
                            dismiss()
                        }
                        .accessibilityIdentifier("narrationVoicePickerDone")
                    }
                }
        }
        .presentationDetents([.medium, .large])
    }
}

/// The one-time offer: "Download the Five Skies voice", with Download and Not now.
/// `NarrationVoiceOffer.take` decides whether it is shown and remembers that it was, so closing
/// it in any way counts as "Not now". Mobile data is asked about first, as on the Voice screen.
struct NarrationVoiceOfferSheet: View {
    @ObservedObject private var store = StudioVoiceStore.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var asksCellular = false

    init() {}

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Image(systemName: "waveform")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(FSColor.accent)
                    .accessibilityHidden(true)

                Text(verbatim: NarrationVoiceOffer.title)
                    .font(.title3.weight(.heavy))
                    .foregroundStyle(FSColor.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("narrationVoiceOfferTitle")

                VStack(alignment: .leading, spacing: 6) {
                    Text(verbatim: NarrationVoiceOffer.lead)
                    Text(verbatim: NarrationVoiceOffer.sizeLine(megabytes: store.megabytes))
                    Text(verbatim: NarrationVoiceOffer.untilReady)
                }
                .font(.body)
                .foregroundStyle(FSColor.text)
                .fixedSize(horizontal: false, vertical: true)

                Button {
                    if store.needsCellularConsent {
                        asksCellular = true
                    } else {
                        store.download(allowsCellular: false)
                        dismiss()
                    }
                } label: {
                    Text(verbatim: NarrationVoiceOffer.download)
                        .font(.subheadline.weight(.heavy))
                        .foregroundStyle(FSColor.onAccent)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(FSColor.accent))
                }
                .buttonStyle(PressScaleButtonStyle())
                .accessibilityIdentifier("narrationVoiceOfferDownload")

                Button {
                    dismiss()
                } label: {
                    Text(verbatim: NarrationVoiceOffer.notNow)
                        .font(.subheadline.weight(.heavy))
                        .foregroundStyle(FSColor.text)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(FSColor.panel))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(FSColor.hairline, lineWidth: 1))
                }
                .buttonStyle(PressScaleButtonStyle())
                .accessibilityIdentifier("narrationVoiceOfferNotNow")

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
                    .accessibilityIdentifier("narrationVoiceOfferLicence")
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 24)
            .padding(.bottom, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(FSColor.ground.ignoresSafeArea())
        .presentationDetents([.medium, .large])
        .accessibilityIdentifier("narrationVoiceOffer")
        .confirmationDialog(
            Text(verbatim: StudioVoice.cellularTitle),
            isPresented: $asksCellular,
            titleVisibility: .visible
        ) {
            Button(StudioVoice.cellularConfirm) {
                store.download(allowsCellular: true)
                dismiss()
            }
            .accessibilityIdentifier("narrationVoiceOfferCellularConfirm")
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(verbatim: StudioVoice.cellularMessage(megabytes: store.megabytes))
        }
    }
}

/// The "Voice" row for Settings: opens the Voice screen. Must sit inside a NavigationStack.
struct NarrationVoiceSettingsRow: View {
    @ObservedObject private var store = StudioVoiceStore.shared

    // Written out because the private property above would make the memberwise init private.
    init() {}

    private var detail: String {
        StudioVoiceSupport.isBuiltIn
            ? "\(StudioVoice.name) \u{00B7} \(StudioVoice.stateLabel(store.state))"
            : StudioVoice.iPhoneVoice
    }

    var body: some View {
        NavigationLink {
            NarrationVoiceScreen()
                .navigationTitle(Text(verbatim: "Voice"))
                .navigationBarTitleDisplayMode(.inline)
                .miniPlayer()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "person.wave.2.fill")
                    .font(.body.weight(.bold))
                    .foregroundStyle(FSColor.accent)
                    .frame(width: 28)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: "Voice")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(FSColor.text)
                    Text(verbatim: detail)
                        .font(.footnote)
                        .monospacedDigit()
                        .foregroundStyle(FSColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(FSColor.secondary)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .fsCard(padding: FSCardPadding.regular, cornerRadius: FSRadius.large)
        .accessibilityIdentifier("voiceSettingsRow")
    }
}
