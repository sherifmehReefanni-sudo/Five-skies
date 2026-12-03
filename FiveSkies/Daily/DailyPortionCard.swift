import SwiftUI

/// When the Today card shows. In the still screenshot mode (`-FSFixedPhase`) it stays hidden,
/// so older screenshots do not change, unless `-FSDailySample` asks for it.
struct DailyPortionCardMode {
    static let sampleArgument = "-FSDailySample"

    let isFixedPhase: Bool
    let wantsSample: Bool

    init(isFixedPhase: Bool, wantsSample: Bool) {
        self.isFixedPhase = isFixedPhase
        self.wantsSample = wantsSample
    }

    init(processInfo: ProcessInfo = .processInfo) {
        isFixedPhase = LaunchOptions(processInfo: processInfo).fixedPhase != nil
        wantsSample = processInfo.arguments.contains(Self.sampleArgument)
    }

    var isVisible: Bool {
        !isFixedPhase || wantsSample
    }
}

/// Today's reading on the Today tab, in the current skin:
/// "Today's reading: Al-Baqara 142 to 157, about 8 minutes", with a Continue button.
/// It marks itself done when the reader passes the end of the portion (see `DailyReading`).
/// Carries its own padding like `ContinueCard`, so place it without any.
/// No timer of its own: it follows `now`, which Today already refreshes.
@MainActor
struct DailyPortionCard: View {
    let now: Date

    @EnvironmentObject private var quran: QuranStore
    @EnvironmentObject private var navigator: QuranNavigator
    @EnvironmentObject private var settings: AppSettings
    @ObservedObject private var reading: DailyReading
    @ObservedObject private var plans: ReadingPlanStore
    @ObservedObject private var continueStore: ContinueStore
    @Environment(\.fsSkin) private var skin

    @State private var showsPlan = false
    @State private var tapCount = 0

    private let mode: DailyPortionCardMode
    private let calendar = Calendar.current

    init(now: Date) {
        self.now = now
        let shared = DailyReading.shared
        _reading = ObservedObject(wrappedValue: shared)
        _plans = ObservedObject(wrappedValue: shared.plans)
        _continueStore = ObservedObject(wrappedValue: ContinueStore.shared)
        mode = DailyPortionCardMode()
    }

    var body: some View {
        VStack(spacing: 0) {
            if mode.isVisible, let data = quran.data {
                card(model(data))
                    .padding(.horizontal, 16)
                    .padding(.bottom, 10)
            }
        }
        .onAppear {
            attach()
            plans.reload()
        }
        .onChange(of: quran.data == nil) { _, _ in
            attach()
        }
        .sensoryFeedback(.selection, trigger: tapCount)
        .sensoryFeedback(.success, trigger: reading.doneCount)
        .sheet(isPresented: $showsPlan) {
            planSheet
        }
        .readingMoment(reading, isActive: !showsPlan)
    }

    private func attach() {
        if let data = quran.data {
            reading.attach(data)
        }
    }

    private func model(_ data: QuranData) -> DailyPortionCardModel {
        var resume: AyahRef?
        if let entry = continueStore.stored, entry.kind == .reading, let ayah = entry.ayah {
            resume = AyahRef(sura: entry.sura, aya: ayah)
        }
        return DailyPortionCardModel.make(plan: plans.plan, data: data, today: now, calendar: calendar, resume: resume)
    }

    private func card(_ model: DailyPortionCardModel) -> some View {
        let shape = RoundedRectangle(cornerRadius: FSRadius.medium, style: .continuous)
        return Button {
            act(on: model)
        } label: {
            HStack(alignment: .center, spacing: 10) {
                Image(systemName: Self.symbol(for: model.state))
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(skin.onAccent)
                    .frame(width: 34, height: 34)
                    .background(RoundedRectangle(cornerRadius: FSRadius.small, style: .continuous).fill(skin.accent))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: model.title)
                        .font(.footnote.weight(.heavy))
                        .foregroundStyle(skin.text)
                    if !model.detail.isEmpty {
                        Text(verbatim: model.detail)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(skin.secondary)
                    }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Text(verbatim: model.buttonTitle)
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(skin.onAccent)
                    .lineLimit(1)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 32)
                    .background(Capsule().fill(skin.accent))
            }
            .padding(.leading, FSCardPadding.compact)
            .padding(.trailing, 12)
            .padding(.vertical, FSCardPadding.compact)
            .frame(maxWidth: .infinity, minHeight: 56)
            .fsCard(padding: 0, cornerRadius: FSRadius.medium)
            .contentShape(shape)
        }
        .buttonStyle(PressScaleButtonStyle())
        .contextMenu {
            if model.state == .today {
                Button {
                    reading.markTodayDone(today: now, calendar: calendar)
                } label: {
                    Label("I read today's portion", systemImage: "checkmark.circle")
                }
            }
            Button {
                showsPlan = true
            } label: {
                Label("Open my plan", systemImage: "calendar")
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: model.spokenLabel))
        .accessibilityHint(Text(verbatim: model.target == nil ? "Opens your reading plan" : "\(model.buttonTitle): opens the Quran at this place"))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(named: Text("Open my plan")) {
            showsPlan = true
        }
        .accessibilityIdentifier("dailyPortionCard")
    }

    private func act(on model: DailyPortionCardModel) {
        tapCount += 1
        if let target = model.target {
            navigator.open(QuranReaderTarget(sura: target.sura, aya: target.aya))
        } else {
            showsPlan = true
        }
    }

    @ViewBuilder
    private var planSheet: some View {
        if let data = quran.data {
            NavigationStack {
                ReadingPlanView(data: data) { target in
                    showsPlan = false
                    navigator.open(target)
                }
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") {
                            showsPlan = false
                        }
                        .accessibilityIdentifier("dailyPlanSheetDone")
                    }
                }
            }
            .environmentObject(settings)
            .environmentObject(quran)
            .environmentObject(navigator)
        }
    }

    static func symbol(for state: DailyPortionCardModel.State) -> String {
        switch state {
        case .noPlan: return "book"
        case .today: return "book.fill"
        case .doneToday: return "checkmark"
        case .finished: return "checkmark.seal.fill"
        }
    }
}
