import SwiftUI

@main
struct NasarFlowWatchApp: App {
    @State private var dictation = WatchDictation()

    var body: some Scene {
        WindowGroup {
            WatchContentView(dictation: dictation)
        }
    }
}
