import SwiftUI

/// Credits and licenses for the content and code the app ships with.
/// The Tanzil and font attributions are license requirements, so this screen must stay reachable.
struct SourcesView: View {
    private let tanzilURL = URL(string: "https://tanzil.net")
    private let geoNamesURL = URL(string: "https://www.geonames.org")
    private let sunnahURL = URL(string: "https://sunnah.com")

    @EnvironmentObject private var translations: TranslationStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                MoreScreenTitle(text: "About and sources", identifier: "sourcesTitle")

                Text("Everything in Five Skies comes from a named source. Here is each one, and the terms it is used under.")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(MorePalette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)

                // Grouped so no stack holds more than ten views.
                Group {
                sectionHeader("Quran")

                card {
                    Text("Quran text: Tanzil Project, Uthmani text, Creative Commons Attribution 3.0. The text is shown exactly as published.")
                    if let tanzilURL {
                        Link(destination: tanzilURL) {
                            HStack(spacing: 6) {
                                Text(verbatim: "tanzil.net")
                                Image(systemName: "arrow.up.right")
                                    .accessibilityHidden(true)
                            }
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(FSColor.accentSmallText)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .accessibilityIdentifier("sourcesTanzilLink")
                    }
                }

                card {
                    Text("Translations: provided by Quran Foundation. Each translation is shown unmodified and credited to its translator.")
                    ForEach(translations.downloaded) { summary in
                        Text(verbatim: TranslationText.attribution(name: summary.name, authorName: summary.authorName))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(MorePalette.secondaryText)
                    }
                }

                sectionHeader("Hadith")

                card {
                    Text("Hadith: from sunnah.com, through their API, with their permission. Each hadith is shown as published, with its reference, its grade when sunnah.com gives one, and a link to its page. The English is as published by sunnah.com.")
                    if let sunnahURL {
                        Link(destination: sunnahURL) {
                            HStack(spacing: 6) {
                                Text(verbatim: "sunnah.com")
                                Image(systemName: "arrow.up.right")
                                    .accessibilityHidden(true)
                            }
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(FSColor.accentSmallText)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .accessibilityIdentifier("sourcesSunnahLink")
                    }
                }

                }

                Group {
                sectionHeader("Prayer times and places")

                card {
                    Text("Prayer times and Qibla: Adhan library by Batoul Apps, MIT License.")
                }

                card {
                    Text("City names: GeoNames (geonames.org), CC BY 4.0. Shortened to name, country and position.")
                    if let geoNamesURL {
                        Link(destination: geoNamesURL) {
                            HStack(spacing: 6) {
                                Text(verbatim: "geonames.org")
                                Image(systemName: "arrow.up.right")
                                    .accessibilityHidden(true)
                            }
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(FSColor.accentSmallText)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .accessibilityIdentifier("sourcesGeoNamesLink")
                    }
                }

                sectionHeader("Type")

                card {
                    Text("Quran typeface: Amiri Quran, SIL Open Font License.")
                }

                card {
                    Text("Title typefaces: Cormorant Garamond by the Cormorant Project Authors and El Messiri by the El Messiri Project Authors, SIL Open Font License 1.1.")
                }

                }

                Group {
                sectionHeader("Voice")

                card {
                    Text("Studio voice code: FluidAudio by FluidInference, Apache License 2.0.")
                }

                card {
                    Text("Studio voice model: Supertonic 3 by Supertone Inc., BigScience OpenRAIL-M licence.")
                    if let licenceURL = URL(string: StudioVoiceManifest.licenceURL) {
                        Link(destination: licenceURL) {
                            HStack(spacing: 6) {
                                Text(verbatim: StudioVoice.licenceLinkLabel)
                                Image(systemName: "arrow.up.right")
                                    .accessibilityHidden(true)
                            }
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(FSColor.accentSmallText)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .accessibilityIdentifier("sourcesVoiceLicenceLink")
                    }
                }

                sectionHeader("The app")

                card {
                    Text("Five Skies is free and has no ads.")
                    if let version = Self.versionText {
                        Text(verbatim: version)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(MorePalette.secondaryText)
                            .accessibilityIdentifier("sourcesVersion")
                    }
                }
                }
            }
            .foregroundStyle(MorePalette.primaryText)
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .moreSkyBackground(.more)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func sectionHeader(_ title: String) -> some View {
        FSSectionHeader(title: title)
            .padding(.horizontal, 4)
            .padding(.top, 6)
    }

    /// "Version 1.2 (34)" from the app bundle, or nil if the bundle has no version.
    private static var versionText: String? {
        SourcesVersion.text(
            version: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
            build: Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        )
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            content()
        }
        .font(.body.weight(.semibold))
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .moreGlass(.dark, cornerRadius: MoreMetrics.cardRadius)
    }
}

/// The version line on the sources screen.
enum SourcesVersion {
    /// "Version 1.2 (34)", "Version 1.2", or nil without a version.
    static func text(version: String?, build: String?) -> String? {
        guard let version = version?.trimmingCharacters(in: .whitespaces), !version.isEmpty else { return nil }
        if let build = build?.trimmingCharacters(in: .whitespaces), !build.isEmpty {
            return "Version \(version) (\(build))"
        }
        return "Version \(version)"
    }
}
