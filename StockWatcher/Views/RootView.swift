import SwiftUI

struct RootView: View {
    @Environment(WorkspaceStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            switch store.authState {
            case .loading:
                LoadingState()
            case .signedOut:
                AuthView()
            case .signedIn:
                AppShellView()
            }
        }
        .tint(AppTheme.teal)
        .background(AppTheme.bone.ignoresSafeArea())
        .task { await store.start() }
        .task { await store.refreshLoop() }
        .onOpenURL { store.handleDeepLink($0) }
        .onChange(of: scenePhase) { _, phase in
            store.isAppVisible = phase == .active
            if phase == .active { Task { await store.refreshQuotes() } }
        }
    }
}

#Preview("Signed out") {
    RootView().environment(WorkspaceStore(configuration: .preview))
}
