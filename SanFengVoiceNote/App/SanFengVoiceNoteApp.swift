import SwiftUI

@main
struct SanFengVoiceNoteApp: App {
    @StateObject private var store = LedgerDataStore.shared

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environmentObject(store)
        }
    }
}
