import SwiftUI

@main
struct FuzzyIOSApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .task { await model.start() }
                .onOpenURL { url in
                    Task { await model.importOpenedURL(url) }
                }
        }
    }
}
