import Foundation

/// Who may see the Stories section.
///
/// The text is not yet reviewed by a scholar, so the section is hidden unless the content itself
/// says `reviewed: true`, or the owner has turned on "Show draft content" (UserDefaults
/// `stories.showDrafts`, default false) or launched with `-FSShowDrafts`.
enum StoriesGate {
    static let showDraftsKey = "stories.showDrafts"
    static let launchArgument = "-FSShowDrafts"
    /// The banner shown on the home and reader screens while `reviewed` is false.
    static let draftBanner = "Draft. Not yet reviewed by a scholar."

    /// True when the launch argument is present.
    static func launchedWithDrafts(arguments: [String] = ProcessInfo.processInfo.arguments) -> Bool {
        arguments.contains(launchArgument)
    }

    /// The switch, which counts only in owner mode (`OwnerMode`), or the launch argument.
    /// So a switch value that reached a phone some other way, such as a restored backup or an
    /// old build, never shows drafts to anyone else.
    static func showDrafts(
        defaults: UserDefaults = .standard,
        arguments: [String] = ProcessInfo.processInfo.arguments,
        ownerMode: Bool = OwnerMode.isOn
    ) -> Bool {
        (ownerMode && defaults.bool(forKey: showDraftsKey)) || launchedWithDrafts(arguments: arguments)
    }

    /// The whole rule: drafts switched on, or content we hold that is reviewed.
    /// `reviewed` is nil when no content is on the device.
    static func isVisible(showDrafts: Bool, reviewed: Bool?) -> Bool {
        showDrafts || reviewed == true
    }

    /// True when the draft banner belongs on screen.
    static func showsDraftBanner(reviewed: Bool) -> Bool {
        !reviewed
    }

    /// May the app download the story text?
    /// With drafts on: yes. With drafts off: only when the relay says the content is reviewed,
    /// so unreviewed text never lands on a phone that cannot show it.
    static func mayDownload(showDrafts: Bool, remoteReviewed: Bool?) -> Bool {
        showDrafts || remoteReviewed == true
    }
}
