import SwiftUI
import PhotosUI

struct FoodScannerView: View {
    @EnvironmentObject var mealStore: MealStore
    @State private var selectedItem: FoodItem?
    @State private var detectedItems: [FoodItem] = []
    @State private var isPicking: Bool = false
    @State private var showCamera = false
    
    private let analyzer = FoodAnalyzer()
    
    var body: some View {
        NavigationStack {
            VStack {
                if let item = selectedItem {
                    VStack(spacing: 20) {
                        Text("Detected: \(item.name)")
                            .font(.title)
                        
                        VStack {
                            Text("Weight: \(Int(item.grams))g")
                            Slider(value: Binding(
                                get: { item.grams },
                                set: { item.grams = $0 }
                            ), in: 50...500)
                        }
                        .padding()
                        
                        Button("Log Meal") {
                            mealStore.addMeal(items: [item])
                            detectedItems.removeAll()
                            selectedItem = nil
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.green)
                    }
                    .padding()
                    .background(Color(.secondarySystemBackground))
                    .cornerRadius(15)
                } else {
                    ContentUnavailableView("No Food Detected", 
                                         systemImage: "fork.knife", 
                                         description: Text("Snap a photo of your meal to start."))
                }
            }
            .navigationTitle("Scan Meal")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Scan") {
                        isPicking = true
                    }
                }
            }
            .sheet(isPresented: $isPicking) {
                PhotosPicker(selection: $selectedItem) {
                    Image(systemName: "camera")
                }
                .onChange(of: selectedItem) { newValue in
                    if let newValue = newValue, let uiImage = newValue.image {
                        analyzer.analyzeFood(image: uiImage) { items in
                            if let first = items.first {
                                self.selectedItem = first
                            }
                        }
                    }
                }
            }
        }
    }
}
