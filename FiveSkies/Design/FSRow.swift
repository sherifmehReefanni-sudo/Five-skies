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

/// The quiet list row: icon, title, at most one line, and a value or a mark at the end. It has no
/// card of its own: rows that belong together share one `FSRowGroup`. Use it as the label of a
/// NavigationLink or Button with `.buttonStyle(FSRowButtonStyle())`, or alone to show a fact.
struct FSRow: View {
    /// Where the words start when a row has an icon; the lines between rows start there too.
    static let textInset: CGFloat = FSCardPadding.regular + iconWidth + iconGap
    static let iconWidth: CGFloat = 28
    static let iconGap: CGFloat = 12
    static let minHeight: CGFloat = 52

    private let title: String
    private let symbol: String?
    private let line: String?
    private let value: String?
    private let trailing: FSRowTrailing

    @Environment(\.dynamicTypeSize) private var typeSize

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

    var body: some View {
        HStack(alignment: .center, spacing: Self.iconGap) {
            if let symbol {
                Image(systemName: symbol)
                    .font(.body.weight(.medium))
                    .foregroundStyle(FSColor.accent)
                    .frame(minWidth: Self.iconWidth)
                    .accessibilityHidden(true)
            }
            FSAdaptiveStack(spacing: 10, stackedSpacing: 4) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: title)
                        .font(.body)
                        .foregroundStyle(FSColor.text)
                    if let line {
                        Text(verbatim: line)
                            .font(.subheadline)
                            .foregroundStyle(FSColor.secondary)
                    }
                }
                if value != nil, !typeSize.isAccessibilitySize {
                    Spacer(minLength: 0)
                }
                if let value {
                    Text(verbatim: value)
                        .font(.subheadline)
                        .foregroundStyle(FSColor.secondary)
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            end
        }
        .padding(.horizontal, FSCardPadding.regular)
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
            .foregroundStyle(FSColor.secondary)
            .accessibilityHidden(true)
    }
}

/// Lights the whole row while it is pressed, the way a system list does. No movement and no haptic:
/// opening a screen is plain navigation.
struct FSRowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(configuration.isPressed ? FSColor.emphasisFill : Color.clear)
    }
}

/// The line between two rows. `FSRowGroup` puts it in by itself; a `LazyVStack` of many rows adds it.
struct FSRowDivider: View {
    var inset: CGFloat = FSRow.textInset

    var body: some View {
        FSHairline()
            .padding(.leading, inset)
    }
}

/// Rows that belong together on one panel, with a line between each two and an optional title above
/// and note below. For up to about 30 rows: all of them are built at once. A longer list is a
/// `LazyVStack` of `FSRow` and `FSRowDivider`, or a `List`.
struct FSRowGroup<Content: View>: View {
    private let title: String?
    private let note: String?
    private let identifier: String?
    private let dividerInset: CGFloat
    private let content: Content

    /// `identifier` goes on the title. Pass `dividerInset: FSCardPadding.regular` for rows without icons.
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
                    .padding(.horizontal, 4)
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
            .fsCard(padding: 0, cornerRadius: FSRadius.medium)
            if let note {
                Text(verbatim: note)
                    .font(.footnote)
                    .foregroundStyle(FSColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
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
