import SwiftUI

/// What stands at the end of a row.
enum FSRowTrailing: Equatable {
    case none
    /// Opens another screen of the app.
    case chevron
    /// Leaves the app.
    case external
    /// Done or not, drawn by `FSCheck`.
    case check(Bool)
}

extension EnvironmentValues {
    /// True for rows that stand straight on a sky, so their words are white in both skins.
    @Entry var fsIsOnSky: Bool = false
}

/// The quiet list row: icon, title, at most one line, and a value or a mark at the end. Rows stand on
/// the page or on a sky, never in a box; `FSRowGroup` puts a hairline between them. Use it as the
/// label of a NavigationLink or Button with `.buttonStyle(FSRowButtonStyle())`, or alone to show a fact.
struct FSRow: View {
    /// The row's own room at both sides, so a pressed row is wider than its words. On a page that has
    /// side padding of its own, take this off again (`.padding(.horizontal, -FSRow.sideInset)`).
    static let sideInset: CGFloat = FSCardPadding.regular
    /// Where the words start when a row has an icon; the lines between rows start there too.
    static let textInset: CGFloat = sideInset + iconWidth + iconGap
    static let iconWidth: CGFloat = 28
    static let iconGap: CGFloat = 12
    static let minHeight: CGFloat = 52

    private let title: String
    private let symbol: String?
    private let line: String?
    private let value: String?
    private let trailing: FSRowTrailing

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.fsIsOnSky) private var isOnSky

    init(
        _ title: String,
        symbol: String? = nil,
        line: String? = nil,
        value: String? = nil,
        trailing: FSRowTrailing = .chevron
    ) {
        self.title = title
        self.symbol = symbol
        self.line = line
        self.value = value
        self.trailing = trailing
    }

    private var ink: Color { isOnSky ? FSColor.onSky : FSColor.text }
    private var quiet: Color { isOnSky ? FSColor.onSkySecondary : FSColor.secondary }

    var body: some View {
        HStack(alignment: .center, spacing: Self.iconGap) {
            if let symbol {
                Image(systemName: symbol)
                    .font(.body.weight(.medium))
                    .foregroundStyle(isOnSky ? FSColor.onSky : FSColor.accent)
                    .frame(minWidth: Self.iconWidth)
                    .accessibilityHidden(true)
            }
            FSAdaptiveStack(spacing: 10, stackedSpacing: 4) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: title)
                        .font(.body)
                        .foregroundStyle(ink)
                    if let line {
                        Text(verbatim: line)
                            .font(.subheadline)
                            .foregroundStyle(quiet)
                    }
                }
                if value != nil, !typeSize.isAccessibilitySize {
                    Spacer(minLength: 0)
                }
                if let value {
                    Text(verbatim: value)
                        .font(.subheadline)
                        .foregroundStyle(quiet)
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            end
        }
        .padding(.horizontal, Self.sideInset)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: Self.minHeight)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private var end: some View {
        switch trailing {
        case .none:
            EmptyView()
        case .chevron:
            mark("chevron.right")
        case .external:
            mark("arrow.up.right")
        case .check(let isOn):
            FSCheck(isOn: isOn)
        }
    }

    private func mark(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(quiet)
            .accessibilityHidden(true)
    }
}

/// Lights the whole row while it is pressed, the way a system list does. No movement and no haptic:
/// opening a screen is plain navigation.
struct FSRowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        FSRowPressLabel(label: configuration.label, isPressed: configuration.isPressed)
    }
}

private struct FSRowPressLabel<Label: View>: View {
    let label: Label
    let isPressed: Bool

    @Environment(\.fsIsOnSky) private var isOnSky

    var body: some View {
        label
            .background(
                isPressed ? (isOnSky ? FSColor.onSkyFill : FSColor.emphasisFill) : Color.clear,
                in: RoundedRectangle(cornerRadius: FSRadius.small, style: .continuous)
            )
    }
}

/// The line between two rows. `FSRowGroup` puts it in by itself; a `LazyVStack` of many rows adds it.
struct FSRowDivider: View {
    let inset: CGFloat

    @Environment(\.fsIsOnSky) private var isOnSky

    // Written out because the private property above would make the memberwise init private.
    init(inset: CGFloat = FSRow.textInset) {
        self.inset = inset
    }

    var body: some View {
        Rectangle()
            .fill(isOnSky ? FSColor.onSkyHairline : FSColor.hairline)
            .frame(height: 1)
            .accessibilityHidden(true)
            .padding(.leading, inset)
    }
}

/// Rows that belong together, with a line between each two and an optional title above and note below. For up to about 30 rows: all of them are built at once. A longer list is a
/// `LazyVStack` of `FSRow` and `FSRowDivider`, or a `List`.
struct FSRowGroup<Content: View>: View {
    private let title: String?
    private let note: String?
    private let identifier: String?
    private let dividerInset: CGFloat
    private let content: Content

    /// `identifier` goes on the title. Pass `dividerInset: FSRow.sideInset` for rows without icons.
    init(
        _ title: String? = nil,
        note: String? = nil,
        identifier: String? = nil,
        dividerInset: CGFloat = FSRow.textInset,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.note = note
        self.identifier = identifier
        self.dividerInset = dividerInset
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title {
                FSGroupTitle(title, identifier: identifier)
                    .padding(.horizontal, FSRow.sideInset)
            }
            VStack(spacing: 0) {
                Group(subviews: content) { rows in
                    ForEach(rows) { row in
                        if row.id != rows.first?.id {
                            FSRowDivider(inset: dividerInset)
                        }
                        row
                    }
                }
            }
            if let note {
                Text(verbatim: note)
                    .font(.footnote)
                    .foregroundStyle(FSColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, FSRow.sideInset)
            }
        }
    }
}

#if DEBUG
struct FSRow_Previews: PreviewProvider {
    static var previews: some View {
        ScrollView {
            FSRowGroup("Prayer", note: "A short note about these rows.") {
                Button {} label: { FSRow("Timetable", symbol: "tablecells") }
                Button {} label: { FSRow("Reading plan", symbol: "calendar", line: "Pages 61 to 81", value: "Today") }
                FSRow("Fajr", symbol: "sunrise", trailing: .check(true))
            }
            .buttonStyle(FSRowButtonStyle())
            .padding(16)
        }
        .fsGround()
        .environment(\.fsSkin, .iznik)
    }
}
#endif
