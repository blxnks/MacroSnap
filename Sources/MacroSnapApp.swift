import SwiftUI

@main
struct MacroSnapApp: App {
    @StateObject private var mealStore = MealStore()
    
    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(mealStore)
        }
    }
}
