import Foundation
import Testing

/// What the App Store checks when a build is uploaded. The tests run inside the app, so they see
/// the bundle that would ship.
@Suite struct StoreRequirementTests {
    @Test func theAppSaysWhatKindItIs() {
        let category = Bundle.main.object(forInfoDictionaryKey: "LSApplicationCategoryType") as? String
        #expect(category == "public.app-category.puzzle-games")
    }

    /// Without this the app stops when it asks for Game Center friends.
    @Test func theAppSaysWhyItListsFriends() {
        #expect(Bundle.main.object(forInfoDictionaryKey: "NSGKFriendListUsageDescription") is String)
    }

    /// The app keeps letters and settings in `UserDefaults`, which Apple wants a reason for.
    @Test func thePrivacyManifestCoversSavedSettings() throws {
        let url = try #require(Bundle.main.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
        let plist = try PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil)
        let manifest = try #require(plist as? [String: Any])
        #expect(manifest["NSPrivacyTracking"] as? Bool == false)
        let reasons = try #require(manifest["NSPrivacyAccessedAPITypes"] as? [[String: Any]])
        #expect(
            reasons.contains {
                $0["NSPrivacyAccessedAPIType"] as? String == "NSPrivacyAccessedAPICategoryUserDefaults"
            })
    }

    #if os(macOS)
        @Test func theMacAppRunsInTheSandbox() {
            // The system sets this only for a sandboxed app.
            #expect(ProcessInfo.processInfo.environment["APP_SANDBOX_CONTAINER_ID"] != nil)
        }
    #endif
}
