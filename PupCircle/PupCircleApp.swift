import SwiftUI

@main
struct PupCircleApp: App {
    @State private var store: PupCircleStore

    init() {
        _store = State(initialValue: PupCircleStore(configuration: PupCircleConfiguration.fromBundle()))
    }

    var body: some Scene {
        WindowGroup {
            PupCircleRootView()
                .environment(store)
        }
    }
}
