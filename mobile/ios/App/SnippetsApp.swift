import SwiftUI

@main
struct SnippetsApp: App {
    @StateObject private var model = LibraryModel(directory: AppGroupDirectory.appStorageURL())

    var body: some Scene {
        WindowGroup {
            RootView(model: model)
        }
    }
}
