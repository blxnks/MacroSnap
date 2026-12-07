import SwiftUI
import PhotosUI

struct FoodScannerView: View {
    @EnvironmentObject var mealStore: MealStore
    @State private var selectedItem: PhotosPickerItem?
    @State private var detectedItems: [FoodItem] = []
    @State private var isPicking: Bool = false
    @State private var showCamera = false
    
    @State private var currentItem: FoodItem?
    @State private var grams: Double = 100.0
    
    private let analyzer = FoodAnalyzer()
    
    var body: some View {
        NavigationStack {
            VStack {
                if let item = currentItem {
                    VStack(spacing: 20) {
                        Text("Detected: \(item.name)")
                            .font(.title)
                        
                        VStack {
                            Text("Weight: \(Int(grams))g")
                            Slider(value: $grams, in: 50...500)
                        }
                        .padding()
                        
                        Button("Log Meal") {
                            var finalItem = item
                            finalItem.grams = grams
                            mealStore.addMeal(items: [finalItem])
                            detectedItems.removeAll()
                            currentItem = nil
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
                .onChange(of: selectedItem) {
                    if let newItem = selectedItem {
                        Task {
                            if let data = try? await newItem.loadTransferable(type: Data.self),
                               let uiImage = UIImage(data: data) {
                                analyzer.analyzeFood(image: uiImage) { items in
                                    if let first = items.first {
                                        self.currentItem = first
                                        self.grams = first.grams
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
