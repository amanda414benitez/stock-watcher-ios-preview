import SwiftUI

@main
struct StockWatcherApp: App {
    @State private var store: WorkspaceStore

    init() {
        let configuration = AppConfiguration.fromBundle() ?? .preview
        _store = State(initialValue: WorkspaceStore(configuration: configuration))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
        }
    }
}
