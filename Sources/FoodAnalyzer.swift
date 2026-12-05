import UIKit
import Vision

class FoodAnalyzer {
    func analyzeFood(image: UIImage, completion: @escaping ([FoodItem]) -> Void) {
        guard let cgImage = image.cgImage else {
            completion([])
            return
        }
        
        let request = VNClassifyImageRequest()
        request.recognitionCandidates = 3
        
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                try handler.perform([request])
                
                guard let results = request.results as? [VNClassificationObservation] else {
                    completion([])
                    return
                }
                
                // Since we don't have a custom CoreML model yet, we simulate detection
                // based on the first result or a fallback.
                let topResult = results.first?.identifier ?? "Chicken Breast"
                
                let db = MealStore.foodDatabase[topResult] ?? (150, 10, 10, 5)
                
                let detectedItems = [
                    FoodItem(
                        name: topResult,
                        grams: 100,
                        caloriesPer100g: db.cal,
                        proteinPer100g: db.pro,
                        carbsPer100g: db.carb,
                        fatPer100g: db.fat
                    )
                ]
                
                DispatchQueue.main.async {
                    completion(detectedItems)
                }
            } catch {
                DispatchQueue.main.async {
                    completion([])
                }
            }
        }
    }
}
