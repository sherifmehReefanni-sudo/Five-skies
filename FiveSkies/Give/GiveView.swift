import SwiftUI

/// The Give page: a short list of charities, each with one link to its own website.
/// The app takes no money. Every link leaves the app and opens in Safari through `openURL`.
struct GiveView: View {
    @Environment(\.openURL) private var openURL

    @State private var list: GiveList? = GiveList.bundled()
    /// Nil shows every charity.
    @State private var selectedRegion: String?
    @State private var showsMailFallback = false

    init() {}

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                topBand

                MoreScreenTitle(text: GiveCopy.title, identifier: "giveTitle")

                Text(GiveCopy.intro)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(FSColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)

                noticeCard

                if let list = list {
                    chips(for: list)
                    cards(for: list)
                    chosenSection(for: list)
                } else {
                    Text(GiveCopy.loadFailed)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(FSColor.secondary)
                        .padding(.horizontal, 4)
                        .accessibilityIdentifier("giveLoadFailed")
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .moreSkyBackground(.more)
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - Top

    /// The one ornament on the page: a quiet line band above the title.
    private var topBand: some View {
        FSGirihBand(points: 8)
            .stroke(FSColor.accent.opacity(0.35), lineWidth: 1)
            .frame(height: 18)
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)
    }

    private var noticeCard: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: "info.circle")
                .font(.body.weight(.semibold))
                .foregroundStyle(FSColor.accent)
                .accessibilityHidden(true)
            Text(GiveCopy.notice)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(FSColor.text)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fsCard(padding: MoreMetrics.cardPadding, cornerRadius: MoreMetrics.cardRadius)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("giveNotice")
    }

    // MARK: - Region chips

    private func chips(for list: GiveList) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip(title: GiveCopy.allChip, regionID: nil)
                ForEach(list.shownRegions) { region in
                    chip(title: region.title, regionID: region.id)
                }
            }
            .padding(.horizontal, 2)
            .padding(.vertical, 2)
        }
        .accessibilityIdentifier("giveChips")
    }

    private func chip(title: String, regionID: String?) -> some View {
        let isSelected = selectedRegion == regionID
        let shape = RoundedRectangle(cornerRadius: MoreMetrics.controlRadius, style: .continuous)
        return Button {
            selectedRegion = regionID
        } label: {
            Text(title)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(isSelected ? FSColor.onAccent : FSColor.text)
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .background(shape.fill(isSelected ? FSColor.accent : FSColor.panel))
                .overlay(shape.strokeBorder(FSColor.hairline, lineWidth: 1))
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("giveChip-\(regionID ?? "all")")
    }

    // MARK: - Charity cards

    private func cards(for list: GiveList) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(list.charities(in: selectedRegion)) { charity in
                card(for: charity, in: list)
            }
        }
    }

    private func card(for charity: GiveCharity, in list: GiveList) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            cardText(for: charity, in: list)
            if let url = charity.url {
                openButton(for: charity, url: url)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fsCard(padding: MoreMetrics.cardPadding, cornerRadius: MoreMetrics.cardRadius)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("giveCard-\(charity.id)")
    }

    private func cardText(for charity: GiveCharity, in list: GiveList) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: charity.displayName)
                .font(.title3.weight(.bold))
                .foregroundStyle(FSColor.text)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)

            if charity.showsLegalName {
                Text(verbatim: charity.legalName)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(FSColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Text(verbatim: charity.summary)
                .font(.body)
                .foregroundStyle(FSColor.text)
                .fixedSize(horizontal: false, vertical: true)

            Text(verbatim: list.regionTitles(for: charity).joined(separator: ", "))
                .font(.footnote.weight(.bold))
                .foregroundStyle(FSColor.accentSmallText)
                .fixedSize(horizontal: false, vertical: true)

            if let score = charity.charityNavigatorScore {
                Text(verbatim: GiveCopy.score(score))
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(FSColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Text(verbatim: GiveCopy.ein(charity.ein))
                .font(.caption2.weight(.semibold))
                .foregroundStyle(FSColor.secondary)
        }
    }

    private func openButton(for charity: GiveCharity, url: URL) -> some View {
        let shape = RoundedRectangle(cornerRadius: MoreMetrics.controlRadius, style: .continuous)
        let title = charity.urlChecked ? GiveCopy.openDonationPage : GiveCopy.openWebsite
        return VStack(alignment: .leading, spacing: 6) {
            Button {
                // Leaves the app: the system browser opens the charity's own page.
                openURL(url)
            } label: {
                HStack(spacing: 8) {
                    Text(title)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 4)
                    Image(systemName: "arrow.up.right.square")
                        .accessibilityHidden(true)
                }
                .font(.subheadline.weight(.bold))
                .foregroundStyle(FSColor.onAccent)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .background(shape.fill(FSColor.accent))
                .contentShape(shape)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: "\(title), \(charity.displayName)"))
            .accessibilityHint(Text(GiveCopy.openHint))
            .accessibilityIdentifier("giveOpen-\(charity.id)")

            if !charity.urlChecked {
                Text(GiveCopy.homePageNote)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(FSColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - How these were chosen

    private func chosenSection(for list: GiveList) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            FSSectionHeader(title: GiveCopy.chosenHeader)
                .padding(.horizontal, 4)
                .padding(.top, 8)

            VStack(alignment: .leading, spacing: 10) {
                ForEach(GiveCopy.chosenLines, id: \.self) { line in
                    Text(line)
                        .font(.subheadline)
                        .foregroundStyle(FSColor.text)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let date = list.checkedOnText {
                    Text(verbatim: GiveCopy.checkedOn(date))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(FSColor.text)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("giveCheckedOn")
                }
                Text(GiveCopy.notEndorsement)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(FSColor.text)
                    .fixedSize(horizontal: false, vertical: true)
                tellUsButton
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .fsCard(padding: MoreMetrics.cardPadding, cornerRadius: MoreMetrics.cardRadius)
            .accessibilityIdentifier("giveChosen")
        }
    }

    private var tellUsButton: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                writeToUs()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "envelope")
                        .accessibilityHidden(true)
                    Text(GiveCopy.tellUs)
                        .multilineTextAlignment(.leading)
                }
                .font(.subheadline.weight(.bold))
                .foregroundStyle(FSColor.accentSmallText)
                .frame(minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(Text("Opens your mail app"))
            .accessibilityIdentifier("giveTellUs")

            if showsMailFallback {
                Text(verbatim: "You can write to \(FeedbackMail.address) from any mail app.")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(FSColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// The app's usual feedback mail, written and sent by the user in their own mail app.
    private func writeToUs() {
        guard let url = FeedbackMail.mailtoURL(kind: .feedback, body: FeedbackMail.currentBody()) else {
            showsMailFallback = true
            return
        }
        openURL(url) { accepted in
            if !accepted {
                showsMailFallback = true
            }
        }
    }
}
