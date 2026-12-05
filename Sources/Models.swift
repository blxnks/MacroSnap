import Foundation
import SwiftUI

struct FoodItem: Identifiable, Equatable {
    let id = UUID()
    let name: String
    var grams: Double
    let caloriesPer100g: Double
    let proteinPer100g: Double
    let carbsPer100g: Double
    let fatPer100g: Double
    
    var totalCalories: Double { (grams / 100.0) * caloriesPer100g }
    var totalProtein: Double { (grams / 100.0) * proteinPer100g }
    var totalCarbs: Double { (grams / 100.0) * carbsPer100g }
    var totalFat: Double { (grams / 100.0) * fatPer100g }
}

struct LoggedMeal: Identifiable {
    let id = UUID()
    let date: Date
    let items: [FoodItem]
}

class MealStore: ObservableObject {
    @Published var loggedMeals: [LoggedMeal] = []
    
    // Mock database of common foods
    static let foodDatabase: [String: (cal: Double, pro: Double, carb: Double, fat: Double)] = [
        "Chicken Breast": (165, 31, 0, 3.6),
        "Rice": (130, 2.7, 28, 0.3),
        "Egg": (155, 13, 1.1, 11),
        "Avocado": (160, 2, 8.5, 15),
        "Salmon": (208, 20, 0, 13)
    ]
    
    init() {
        // Sample data
        let sampleItem = FoodItem(name: "Chicken Breast", grams: 150, caloriesPer100g: 165, proteinPer100g: 31, carbsPer100g: 0, fatPer100g: 3.6)
        loggedMeals.append(LoggedMeal(date: Date(), items: [sampleItem]))
    }
    
    func addMeal(items: [FoodItem]) {
        loggedMeals.append(LoggedMeal(date: Date(), items: items))
    }
    
    var todayMeals: [LoggedMeal] {
        loggedMeals.filter { Calendar.current.isDate($0.date, inSameDayAs: Date()) }
    }
}
