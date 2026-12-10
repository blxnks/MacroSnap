import SwiftUI

struct ContentView: View {
    var body: some View {
        TabView {
            FoodDiaryView()
                .tabItem {
                    Label("Diary", systemImage: "fork.knife")
                }

            FoodScannerView()
                .tabItem {
                    Label("Scan Meal", systemImage: "camera.fill")
                }

            MacroChartView()
                .tabItem {
                    Label("Trends", systemImage: "chart.bar.fill")
                }
        }
    }
}
