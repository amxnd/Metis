import SwiftUI

@main
struct MetisApp: App {
    @StateObject private var store = MetisStore()

    var body: some Scene {
        WindowGroup {
            MetisRootView()
                .environmentObject(store)
                .preferredColorScheme(.light)
        }
    }
}
