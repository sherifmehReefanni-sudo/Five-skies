import Foundation

/// Whether the owner-only screens may be shown: the "Draft content" row, the adhan sound test.
///
/// On in builds run from Xcode (DEBUG) and in TestFlight builds, off in App Store builds.
/// TestFlight is told apart by the name of the receipt file Apple installs with the app:
/// "sandboxReceipt" for TestFlight, "receipt" for the App Store.
/// The UI test launch arguments also turn it on, so tests and screenshots keep working in
/// any build configuration.
enum OwnerMode {
    /// Turns owner mode on for one launch.
    static let launchArgument = "-FSOwnerMode"
    static let sandboxReceiptName = "sandboxReceipt"

    /// The launch arguments that turn owner mode on: its own, the drafts one and the fixed
    /// phase one every UI test passes.
    static let enablingArguments: [String] = [
        launchArgument,
        StoriesGate.launchArgument,
        LaunchOptions.fixedPhaseArgument
    ]

    /// Worked out once per launch; none of the inputs change while the app runs.
    static let isOn: Bool = resolve(
        isDebugBuild: isDebugBuild,
        receiptName: Bundle.main.appStoreReceiptURL?.lastPathComponent,
        arguments: ProcessInfo.processInfo.arguments
    )

    static var isDebugBuild: Bool {
        #if DEBUG
        return true
        #else
        return false
        #endif
    }

    /// The whole rule. Pure, so tests can check each kind of build.
    static func resolve(isDebugBuild: Bool, receiptName: String?, arguments: [String]) -> Bool {
        if isDebugBuild {
            return true
        }
        if receiptName == sandboxReceiptName {
            return true
        }
        return arguments.contains { enablingArguments.contains($0) }
    }
}
