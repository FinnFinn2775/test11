import SwiftUI
import SwiftData

@main
struct ZhViLiveTranslatorApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(for: TranslationRecord.self)
    }
}