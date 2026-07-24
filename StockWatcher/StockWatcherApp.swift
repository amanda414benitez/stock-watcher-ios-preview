import SwiftUI

@main
struct StockWatcherApp: App {
    @State private var store: WorkspaceStore

    init() {
        let isCIPreview = Bundle.main.object(forInfoDictionaryKey: "CI_PREVIEW_MODE") as? String == "YES"
        let configuration = isCIPreview ? .preview : (AppConfiguration.fromBundle() ?? .preview)
        _store = State(initialValue: WorkspaceStore(configuration: configuration))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
        }
    }
}
