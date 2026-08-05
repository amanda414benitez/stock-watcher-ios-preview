import SwiftUI

@main
struct ReadingLogApp: App {
    @State private var store: ReadingLogStore

    init() {
        _store = State(initialValue: ReadingLogStore(configuration: ReadingLogConfiguration.fromBundle()))
    }

    var body: some Scene {
        WindowGroup {
            ReadingLogRootView()
                .environment(store)
        }
    }
}
