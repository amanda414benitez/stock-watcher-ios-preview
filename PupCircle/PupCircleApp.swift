import SwiftUI

@main
struct PupCircleApp: App {
    @State private var store: PupCircleStore

    init() {
        let isPreview = (Bundle.main.object(forInfoDictionaryKey: "CI_PREVIEW_MODE") as? String) == "YES"
            || CommandLine.arguments.contains("-preview-screen")
        let configuration = isPreview ? .preview : PupCircleConfiguration.fromBundle()
        _store = State(initialValue: PupCircleStore(configuration: configuration))
    }

    var body: some Scene {
        WindowGroup {
            PupCircleRootView()
                .environment(store)
        }
    }
}
