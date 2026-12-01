import SwiftUI

@main
struct MetisApp: App {
    @StateObject private var store = MetisStore()
    @AppStorage("metis.darkMode") private var darkMode = false

    var body: some Scene {
        WindowGroup {
            MetisRootView()
                .environmentObject(store)
                .preferredColorScheme(darkMode ? .dark : .light)
        }
    }
}
