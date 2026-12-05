import SwiftUI

struct ContentView: View {
    var body: some View {
        TabView {
            FoodScannerView()
                .tabItem {
                    Label("Scan Meal", systemImage: "camera.fill")
                }
            
            MacroChartView()
                .tabItem {
                    Label("Macros", systemImage: "chart.bar.fill")
                }
        }
    }
}
