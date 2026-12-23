import SwiftUI

/// Zakat calculator: five amounts in, a plain breakdown and an estimate of zakat due out.
/// Nothing typed here is saved.
struct ZakatView: View {
    @State private var entries: [ZakatField: String] = [:]
    @FocusState private var focusedField: ZakatField?
    @Environment(\.motionEnabled) private var motionEnabled
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                MoreScreenTitle(text: "Zakat calculator", identifier: "zakatTitle")
                form(title: "What you have", fields: ZakatField.assets)
                form(title: "What you owe", fields: ZakatField.liabilities)
                resultCard
                breakdownCard
                notes
                if hasEntries {
                    clearButton
                }
            }
            .foregroundStyle(MorePalette.primaryText)
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
        .moreSkyBackground(.zakat)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { focusedField = nil }
            }
        }
        .onChange(of: focusedField) { previous, _ in
            // Tidy an amount once the user leaves its field: grouping and at most two decimals.
            guard let previous else { return }
            let tidy = ZakatBreakdown.tidy(entries[previous] ?? "", locale: .current)
            if tidy != (entries[previous] ?? "") {
                entries[previous] = tidy
            }
        }
    }

    private var hasEntries: Bool {
        entries.values.contains { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
    }

    private func form(title: String, fields: [ZakatField]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            MoreCaption(text: title)
                .padding(.horizontal, 4)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                ForEach(fields) { field in
                    FSAdaptiveStack(spacing: 10, stackedSpacing: 6) {
                        Text(field.label)
                            .font(.subheadline.weight(.bold))
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        HStack(spacing: 4) {
                            Text(verbatim: ZakatBreakdown.currencySymbol(locale: .current))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(MorePalette.secondaryText)
                                .accessibilityHidden(true)
                            TextField("0", text: binding(for: field))
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .font(.headline.weight(.heavy))
                                .monospacedDigit()
                                .focused($focusedField, equals: field)
                                .frame(minWidth: 80, maxWidth: typeSize.isAccessibilitySize ? CGFloat.infinity : 130, minHeight: 44)
                                .accessibilityLabel(Text(field.label))
                                .accessibilityIdentifier("zakat-\(field.rawValue)")
                        }
                        .padding(.horizontal, 10)
                        .background(
                            RoundedRectangle(cornerRadius: MoreMetrics.controlRadius, style: .continuous)
                                .fill(FSColor.emphasisFill.opacity(0.6))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: MoreMetrics.controlRadius, style: .continuous)
                                .strokeBorder(focusedField == field ? MorePalette.gold : FSColor.hairline, lineWidth: 1)
                        )
                    }
                    .padding(.vertical, 6)
                    .frame(minHeight: 56)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        focusedField = field
                    }
                    if field != fields.last {
                        Divider().overlay(FSColor.hairline)
                    }
                }
            }
            .padding(.leading, 16)
            .padding(.trailing, 12)
            .padding(.vertical, 4)
            .moreGlass(.light, cornerRadius: MoreMetrics.cardRadius)
        }
    }

    private var resultCard: some View {
        let due = ZakatCalculator.zakatDue(inputs)
        return VStack(alignment: .leading, spacing: 4) {
            Text("Zakat due")
                .font(.subheadline.weight(.heavy))
            Text(ZakatCalculator.formatted(due))
                .moreScaledFont(size: 44, weight: .black)
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .contentTransition(.numericText())
                .animation(motionEnabled ? .easeOut(duration: 0.25) : nil, value: due)
                .accessibilityIdentifier("zakatDue")
            Text("2.5% of net zakatable wealth")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(MorePalette.ink.opacity(0.72))
        }
        .foregroundStyle(MorePalette.ink)
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: MoreMetrics.panelRadius, style: .continuous)
                .fsFill(MorePalette.goldGradient, shadow: MorePalette.gold.opacity(0.35), radius: 18, y: 14)
        )
        .overlay(
            RoundedRectangle(cornerRadius: MoreMetrics.panelRadius, style: .continuous)
                .strokeBorder(MorePalette.goldLight, lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
    }

    /// The sum, step by step, in the user's currency.
    private var breakdownCard: some View {
        let values = inputs
        let assets = ZakatBreakdown.assets(values)
        let net = ZakatCalculator.netWealth(values)
        return VStack(alignment: .leading, spacing: 0) {
            Text("How it adds up")
                .font(.headline.weight(.heavy))
                .padding(.bottom, 6)
                .accessibilityAddTraits(.isHeader)
            breakdownRow("What you have", ZakatCalculator.formatted(assets), identifier: "zakatAssets")
            Divider().overlay(FSColor.hairline)
            breakdownRow("What you owe", ZakatBreakdown.minus(values.debts), identifier: "zakatDebts")
            Divider().overlay(FSColor.hairline)
            breakdownRow("Net", ZakatBreakdown.signed(net), identifier: "zakatNet", strong: true)
            Divider().overlay(FSColor.hairline)
            breakdownRow("2.5% of net", ZakatCalculator.formatted(ZakatCalculator.zakatDue(values)), identifier: "zakatShare", strong: true)
            if net <= 0 && assets + values.debts > 0 {
                Text("What you owe meets or passes what you have, so the estimate is zero.")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(MorePalette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
                    .accessibilityIdentifier("zakatZeroNote")
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .moreGlass(.dark, cornerRadius: MoreMetrics.cardRadius)
    }

    private func breakdownRow(_ title: String, _ value: String, identifier: String, strong: Bool = false) -> some View {
        FSAdaptiveStack(alignment: .firstTextBaseline, spacing: 12, stackedSpacing: 2) {
            Text(title)
                .font(.subheadline.weight(strong ? .heavy : .semibold))
                .foregroundStyle(strong ? MorePalette.primaryText : MorePalette.secondaryText)
            Spacer(minLength: 0)
            Text(verbatim: value)
                .font(.subheadline.weight(strong ? .heavy : .bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(minHeight: 40)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(title))
        .accessibilityValue(Text(verbatim: value))
        .accessibilityIdentifier(identifier)
    }

    private var notes: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("This is an estimate of 2.5% of net zakatable wealth. It does not check the nisab threshold yet.")
            Text("Ask a scholar about your situation.")
            Text("Nothing you type here is saved or sent anywhere.")
                .foregroundStyle(MorePalette.secondaryText)
        }
        .font(.footnote.weight(.semibold))
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .moreGlass(.dark, cornerRadius: MoreMetrics.cardRadius)
    }

    private var clearButton: some View {
        Button {
            focusedField = nil
            entries = [:]
        } label: {
            Label("Clear all amounts", systemImage: "arrow.counterclockwise")
                .font(.subheadline.weight(.heavy))
                .frame(maxWidth: .infinity, minHeight: 48)
                .moreGlass(.light, cornerRadius: MoreMetrics.cardRadius)
                .contentShape(RoundedRectangle(cornerRadius: MoreMetrics.cardRadius, style: .continuous))
        }
        .buttonStyle(PressScaleButtonStyle())
        .accessibilityIdentifier("zakatClear")
    }

    private var inputs: ZakatInputs {
        ZakatInputs(
            cash: amount(.cash),
            goldAndSilver: amount(.goldAndSilver),
            investments: amount(.investments),
            owedToYou: amount(.owedToYou),
            debts: amount(.debts)
        )
    }

    private func amount(_ field: ZakatField) -> Decimal {
        ZakatCalculator.parse(entries[field] ?? "", locale: .current)
    }

    private func binding(for field: ZakatField) -> Binding<String> {
        Binding(
            get: { entries[field] ?? "" },
            set: { entries[field] = $0 }
        )
    }
}

/// Display helpers for the zakat breakdown. The sums themselves stay in `ZakatCalculator`.
enum ZakatBreakdown {
    /// Everything the person has, before debts.
    static func assets(_ inputs: ZakatInputs) -> Decimal {
        inputs.cash + inputs.goldAndSilver + inputs.investments + inputs.owedToYou
    }

    /// The currency symbol for the locale, such as "$", falling back to the code or "$".
    static func currencySymbol(locale: Locale) -> String {
        locale.currencySymbol ?? locale.currency?.identifier ?? "$"
    }

    /// A typed amount rewritten with the locale's grouping and at most two decimals.
    /// Empty, unreadable or zero text becomes empty, so the placeholder shows.
    static func tidy(_ text: String, locale: Locale) -> String {
        let value = ZakatCalculator.parse(text, locale: locale)
        guard value > 0 else { return "" }
        return value.formatted(Decimal.FormatStyle(locale: locale).precision(.fractionLength(0...2)))
    }

    /// An amount taken away, such as "-$250.00". Zero stays plain.
    static func minus(_ amount: Decimal, locale: Locale = .current) -> String {
        amount > 0 ? "-" + ZakatCalculator.formatted(amount, locale: locale) : ZakatCalculator.formatted(0, locale: locale)
    }

    /// An amount that may be below zero, with a leading minus when it is.
    static func signed(_ amount: Decimal, locale: Locale = .current) -> String {
        amount < 0 ? "-" + ZakatCalculator.formatted(-amount, locale: locale) : ZakatCalculator.formatted(amount, locale: locale)
    }
}

/// The five zakat inputs, in form order.
enum ZakatField: String, CaseIterable, Identifiable, Hashable {
    case cash
    case goldAndSilver
    case investments
    case owedToYou
    case debts

    var id: String { rawValue }

    /// The amounts that add to the total.
    static let assets: [ZakatField] = [.cash, .goldAndSilver, .investments, .owedToYou]
    /// The amounts taken away from it.
    static let liabilities: [ZakatField] = [.debts]

    var label: String {
        switch self {
        case .cash: return "Cash and savings"
        case .goldAndSilver: return "Gold and silver value"
        case .investments: return "Investments"
        case .owedToYou: return "Money owed to you"
        case .debts: return "Debts you owe"
        }
    }
}
