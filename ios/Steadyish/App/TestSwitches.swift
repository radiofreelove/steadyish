import Foundation

/// Switches that UI tests can set in a debug build.
///
/// A release build compiles them to fixed values. CI searches the release
/// archive for their names and fails if it finds one.
enum TestSwitches {
    #if DEBUG
    private static let environment = ProcessInfo.processInfo.environment

    /// Draws the app in a window this size, such as 320x568.
    static let window: CGSize? = {
        let sides = environment["STEADYISH_TEST_WINDOW"]?.split(separator: "x").compactMap { Double($0) }
        guard let sides, sides.count == 2 else { return nil }
        return CGSize(width: sides[0], height: sides[1])
    }()

    /// Acts as if Reduce Motion were on.
    static let isStill = environment["STEADYISH_TEST_STILL"] != nil

    /// A signed guide to use in place of the website, and the key it needs.
    static let feed: (file: URL, key: Data)? = {
        guard let path = environment["STEADYISH_TEST_FEED"],
              let key = environment["STEADYISH_TEST_KEY"].flatMap({ Data(base64Encoded: $0) })
        else { return nil }
        return (URL(filePath: path), key)
    }()

    /// Unit tests run inside the app. It shows nothing then, and fetches nothing.
    static let isHostingUnitTests = NSClassFromString("XCTestCase") != nil

    /// Starts with empty files.
    static let isFresh = environment["STEADYISH_TEST_FRESH"] != nil
    #else
    static let window: CGSize? = nil
    static let isStill = false
    static let isHostingUnitTests = false
    #endif
}
