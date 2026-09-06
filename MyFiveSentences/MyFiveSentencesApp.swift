import SwiftUI
import SwiftData

@main
struct MyFiveSentencesApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(for: QuestionItem.self)
    }
}
