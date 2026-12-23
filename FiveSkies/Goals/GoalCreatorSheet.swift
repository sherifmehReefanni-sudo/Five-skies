import SwiftUI

/// Pick a goal template, set the target, and add it.
struct GoalCreatorSheet: View {
    static let nameLimit = 40

    let onCreate: (GoalKind, Int, String) -> Void

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var settings: AppSettings
    @State private var kind: GoalKind = .fajrThisMonth
    @State private var target = GoalKind.fajrThisMonth.defaultTarget
    @State private var name = ""

    init(onCreate: @escaping (GoalKind, Int, String) -> Void) {
        self.onCreate = onCreate
    }

    private var canCreate: Bool {
        kind != .custom || !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Spacer()
                    Button("Cancel") {
                        dismiss()
                    }
                    .font(.headline.weight(.bold))
                    .foregroundStyle(MorePalette.gold)
                    .frame(minWidth: 44, minHeight: 44)
                    .accessibilityIdentifier("goalCancel")
                }
                MoreScreenTitle(text: "New goal", identifier: "goalCreatorTitle")
                MoreCaption(text: "Choose a goal")
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, 4)
                ForEach(GoalKind.allCases) { item in
                    templateRow(item)
                }
                MoreCaption(text: "Target")
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, 8)
                targetCard
                if kind == .custom {
                    nameField
                }
            }
            .foregroundStyle(MorePalette.primaryText)
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .safeAreaInset(edge: .bottom) {
            createButton
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 8)
                .background(FSColor.ground.opacity(0.7).ignoresSafeArea())
        }
        .moreSkyBackground(.more)
        .onChange(of: kind) { _, newKind in
            target = newKind.defaultTarget
        }
        .onAppear {
            // Plan N2: someone new to prayer starts from the smallest goal.
            if settings.newToIslam, kind == .fajrThisMonth {
                kind = .onePrayerDays
            }
        }
    }

    private func templateRow(_ item: GoalKind) -> some View {
        let selected = item == kind
        return Button {
            kind = item
        } label: {
            HStack(spacing: 12) {
                Image(systemName: item.symbol)
                    .font(.system(size: 17, weight: .semibold))
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(FSColor.emphasisFill))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.templateTitle)
                        .font(.subheadline.weight(.heavy))
                    Text(item.detail)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(MorePalette.secondaryText)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(selected ? MorePalette.gold : MorePalette.secondaryText)
                    .accessibilityHidden(true)
            }
            .foregroundStyle(MorePalette.primaryText)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .moreGlass(selected ? .light : .dark, cornerRadius: MoreMetrics.cardRadius)
            .contentShape(RoundedRectangle(cornerRadius: MoreMetrics.cardRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? AccessibilityTraits.isSelected : AccessibilityTraits())
        .accessibilityIdentifier("goalTemplate-\(item.rawValue)")
    }

    private var targetCard: some View {
        Stepper(value: $target, in: kind.targetRange, step: kind.targetStep) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: String(target))
                    .font(.title2.weight(.black))
                    .monospacedDigit()
                Text(targetUnit)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(MorePalette.secondaryText)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .moreGlass(.dark, cornerRadius: MoreMetrics.cardRadius)
        .accessibilityIdentifier("goalTarget")
    }

    private var targetUnit: String {
        switch kind {
        case .onePrayerDays: return "days, any days you like"
        case .fajrThisMonth: return "days this month"
        case .allFiveDays: return "days, any days you like"
        case .nightPrayer: return "nights, any nights you like"
        case .dhikrToday: return "times today"
        case .dhikrWeek: return "times this week"
        case .custom: return "times"
        }
    }

    private var nameField: some View {
        TextField("Name", text: $name, prompt: Text("Name your goal"))
            .font(.body.weight(.semibold))
            .textInputAutocapitalization(.sentences)
            .submitLabel(.done)
            .padding(.horizontal, 16)
            .frame(minHeight: 52)
            .moreGlass(.dark, cornerRadius: MoreMetrics.cardRadius)
            .onChange(of: name) { _, newName in
                if newName.count > Self.nameLimit {
                    name = String(newName.prefix(Self.nameLimit))
                }
            }
            .accessibilityIdentifier("goalName")
    }

    private var createButton: some View {
        Button {
            onCreate(kind, target, name)
            dismiss()
        } label: {
            Text("Add goal")
                .font(.headline.weight(.heavy))
                .foregroundStyle(MorePalette.ink)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(
                    RoundedRectangle(cornerRadius: MoreMetrics.cardRadius, style: .continuous)
                        .fill(MorePalette.goldGradient)
                )
        }
        .buttonStyle(PressScaleButtonStyle())
        .disabled(!canCreate)
        .opacity(canCreate ? 1 : 0.5)
        .accessibilityIdentifier("goalCreate")
    }
}
