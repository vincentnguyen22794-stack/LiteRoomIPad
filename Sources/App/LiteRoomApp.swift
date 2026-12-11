import SwiftUI

@main
struct LiteRoomApp: App {
    @StateObject private var store = CatalogStore()

    var body: some Scene {
        WindowGroup {
            MainWorkspaceView()
                .environmentObject(store)
                .preferredColorScheme(.dark)
                .onOpenURL { url in
                    store.handleImportedFiles([url])
                }
        }
    }
}
