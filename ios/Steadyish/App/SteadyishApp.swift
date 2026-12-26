import SwiftUI
import UIKit

@main
struct SteadyishApp: App {
    @State private var model = AppModel.live()

    var body: some Scene {
        WindowGroup {
            if !TestSwitches.isHostingUnitTests { RootView(model: model) }
        }
    }
}

extension AppModel {
    /// The app the way readers get it.
    static func live() -> AppModel {
        var fetcher = EditionFetcher(loader: AnonymousLoader())
        #if DEBUG
        if let feed = TestSwitches.feed {
            fetcher = EditionFetcher(
                loader: FileLoader(file: feed.file),
                verifier: EditionVerifier(trustedKeys: ["test": feed.key])
            )
        }
        let store = LocalStore()
        let watermarkStore = WatermarkStore()
        if TestSwitches.isFresh {
            try? FileManager.default.removeItem(at: store.folder)
            try? FileManager.default.removeItem(at: watermarkStore.file)
            try? FileManager.default.removeItem(at: .cachesDirectory.appending(path: "edition_cache_v1.json"))
            UserDefaults.standard.removePersistentDomain(forName: SiteConfig.bundleID)
        }
        #endif
        return AppModel(
            bundled: .bundled,
            fetcher: fetcher,
            store: LocalStore(),
            watermarkStore: WatermarkStore(),
            comfortStore: ComfortStore(),
            motor: TapticMotor(),
            speaker: DeviceSpeaker(),
            keepAwake: { UIApplication.shared.isIdleTimerDisabled = $0 }
        )
    }
}

extension Edition {
    /// The guide that ships inside the app, so the first launch needs no
    /// connection. A unit test proves that it is there and readable.
    static let bundled: Edition = {
        guard let file = Bundle.main.url(forResource: "seed_edition", withExtension: "json"),
              let data = try? Data(contentsOf: file),
              let edition = try? JSONDecoder().decode(Edition.self, from: data)
        else { preconditionFailure("the app was built without its guide") }
        return edition
    }()
}

#if DEBUG
/// Answers the guide request from a file, for UI tests.
private struct FileLoader: ByteLoading {
    let file: URL

    func load(_ url: URL, limit: Int) async throws -> Data {
        guard url.absoluteString == SiteConfig.editionFeed else { throw URLError(.notConnectedToInternet) }
        return try Data(contentsOf: file)
    }
}
#endif
