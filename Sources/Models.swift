import Foundation
import SwiftUI

enum MealCategory: String, CaseIterable, Codable, Identifiable {
    case breakfast = "Breakfast"
    case lunch = "Lunch"
    case dinner = "Dinner"
    case snack = "Snack"

    var id: String { rawValue }
}

struct FoodItem: Identifiable, Codable, Hashable {
    let id: UUID
    var name: String
    var grams: Double
    var caloriesPer100g: Double
    var proteinPer100g: Double
    var carbsPer100g: Double
    var fatPer100g: Double

    var calories: Double { (grams / 100.0) * caloriesPer100g }
    var protein: Double { (grams / 100.0) * proteinPer100g }
    var carbs: Double { (grams / 100.0) * carbsPer100g }
    var fat: Double { (grams / 100.0) * fatPer100g }

    init(
        id: UUID = UUID(),
        name: String,
        grams: Double,
        caloriesPer100g: Double,
        proteinPer100g: Double,
        carbsPer100g: Double,
        fatPer100g: Double
    ) {
        self.id = id
        self.name = name
        self.grams = grams
        self.caloriesPer100g = caloriesPer100g
        self.proteinPer100g = proteinPer100g
        self.carbsPer100g = carbsPer100g
        self.fatPer100g = fatPer100g
    }

    /// Convenience initializer accepting total macros for the given gram weight.
    init(
        id: UUID = UUID(),
        name: String,
        grams: Double,
        calories: Double,
        protein: Double,
        carbs: Double,
        fat: Double
    ) {
        let scale = grams > 0 ? (100.0 / grams) : 0.0
        self.init(
            id: id,
            name: name,
            grams: grams,
            caloriesPer100g: calories * scale,
            proteinPer100g: protein * scale,
            carbsPer100g: carbs * scale,
            fatPer100g: fat * scale
        )
    }
}

struct MealEntry: Identifiable, Codable, Hashable {
    let id: UUID
    var date: Date
    var category: MealCategory
    var items: [FoodItem]

    var totalCalories: Double { items.reduce(0) { $0 + $1.calories } }
    var totalProtein: Double { items.reduce(0) { $0 + $1.protein } }
    var totalCarbs: Double { items.reduce(0) { $0 + $1.carbs } }
    var totalFat: Double { items.reduce(0) { $0 + $1.fat } }

    init(
        id: UUID = UUID(),
        date: Date = Date(),
        category: MealCategory,
        items: [FoodItem] = []
    ) {
        self.id = id
        self.date = date
        self.category = category
        self.items = items
    }
}

final class MealStore: ObservableObject {
    private enum StorageKey {
        static let entries = "macrosnap.mealEntries"
        static let calorieGoal = "macrosnap.calorieGoal"
        static let proteinGoal = "macrosnap.proteinGoal"
        static let carbsGoal = "macrosnap.carbsGoal"
        static let fatGoal = "macrosnap.fatGoal"
    }

    enum DefaultGoals {
        static let calories: Double = 2000
        static let protein: Double = 150
        static let carbs: Double = 200
        static let fat: Double = 65
    }

    // Mock database of common foods (per 100g)
    static let foodDatabase: [String: (cal: Double, pro: Double, carb: Double, fat: Double)] = [
        "Chicken Breast": (165, 31, 0, 3.6),
        "Rice": (130, 2.7, 28, 0.3),
        "Egg": (155, 13, 1.1, 11),
        "Avocado": (160, 2, 8.5, 15),
        "Salmon": (208, 20, 0, 13),
        "Oats": (389, 16.9, 66.3, 6.9),
        "Greek Yogurt": (59, 10, 3.6, 0.4),
        "Banana": (89, 1.1, 22.8, 0.3),
        "Broccoli": (34, 2.8, 6.6, 0.4),
        "Almonds": (579, 21.2, 21.6, 49.9)
    ]

    private let userDefaults: UserDefaults
    private let calendar: Calendar

    @Published var entries: [MealEntry] = [] {
        didSet { saveEntries() }
    }

    @Published var calorieGoal: Double {
        didSet { userDefaults.set(calorieGoal, forKey: StorageKey.calorieGoal) }
    }

    @Published var proteinGoal: Double {
        didSet { userDefaults.set(proteinGoal, forKey: StorageKey.proteinGoal) }
    }

    @Published var carbsGoal: Double {
        didSet { userDefaults.set(carbsGoal, forKey: StorageKey.carbsGoal) }
    }

    @Published var fatGoal: Double {
        didSet { userDefaults.set(fatGoal, forKey: StorageKey.fatGoal) }
    }

    init(userDefaults: UserDefaults = .standard, calendar: Calendar = .current) {
        self.userDefaults = userDefaults
        self.calendar = calendar

        self.calorieGoal = (userDefaults.object(forKey: StorageKey.calorieGoal) as? Double) ?? DefaultGoals.calories
        self.proteinGoal = (userDefaults.object(forKey: StorageKey.proteinGoal) as? Double) ?? DefaultGoals.protein
        self.carbsGoal = (userDefaults.object(forKey: StorageKey.carbsGoal) as? Double) ?? DefaultGoals.carbs
        self.fatGoal = (userDefaults.object(forKey: StorageKey.fatGoal) as? Double) ?? DefaultGoals.fat

        if let data = userDefaults.data(forKey: StorageKey.entries),
           let decoded = try? JSONDecoder().decode([MealEntry].self, from: data) {
            self.entries = decoded
        } else {
            self.entries = []
        }
    }

    // MARK: - Queries

    func entries(for date: Date) -> [MealEntry] {
        entries.filter { calendar.isDate($0.date, inSameDayAs: date) }
    }

    func entries(for date: Date, category: MealCategory) -> [MealEntry] {
        entries.filter {
            $0.category == category && calendar.isDate($0.date, inSameDayAs: date)
        }
    }

    func totalCalories(for date: Date) -> Double {
        entries(for: date).reduce(0) { $0 + $1.totalCalories }
    }

    func totalProtein(for date: Date) -> Double {
        entries(for: date).reduce(0) { $0 + $1.totalProtein }
    }

    func totalCarbs(for date: Date) -> Double {
        entries(for: date).reduce(0) { $0 + $1.totalCarbs }
    }

    func totalFat(for date: Date) -> Double {
        entries(for: date).reduce(0) { $0 + $1.totalFat }
    }

    func recentFoods(limit: Int = 10) -> [FoodItem] {
        var seenNames = Set<String>()
        var recent: [FoodItem] = []

        for entry in entries.sorted(by: { $0.date > $1.date }) {
            for item in entry.items.reversed() {
                let normalized = item.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                guard !normalized.isEmpty, seenNames.insert(normalized).inserted else { continue }
                recent.append(item)
                if recent.count >= limit {
                    return recent
                }
            }
        }

        return recent
    }

    // MARK: - Mutations

    func addItems(_ items: [FoodItem], to category: MealCategory, on date: Date = Date()) {
        guard !items.isEmpty else { return }

        if let index = entries.firstIndex(where: {
            $0.category == category && calendar.isDate($0.date, inSameDayAs: date)
        }) {
            entries[index].items.append(contentsOf: items)
        } else {
            entries.append(MealEntry(date: date, category: category, items: items))
        }
    }

    func addItem(_ item: FoodItem, to category: MealCategory, on date: Date = Date()) {
        addItems([item], to: category, on: date)
    }

    func updateItemWeight(itemID: UUID, grams: Double) {
        let clampedGrams = max(0, grams)
        for entryIndex in entries.indices {
            if let itemIndex = entries[entryIndex].items.firstIndex(where: { $0.id == itemID }) {
                entries[entryIndex].items[itemIndex].grams = clampedGrams
                return
            }
        }
    }

    func deleteItem(id itemID: UUID) {
        deleteItems(ids: [itemID])
    }

    func deleteItems(ids itemIDs: Set<UUID>) {
        guard !itemIDs.isEmpty else { return }

        var updated = entries
        for index in updated.indices {
            updated[index].items.removeAll { itemIDs.contains($0.id) }
        }
        updated.removeAll { $0.items.isEmpty }
        entries = updated
    }

    func deleteItems(at offsets: IndexSet, in entryID: UUID) {
        guard let index = entries.firstIndex(where: { $0.id == entryID }) else { return }

        var updated = entries
        updated[index].items.remove(atOffsets: offsets)
        if updated[index].items.isEmpty {
            updated.remove(at: index)
        }
        entries = updated
    }

    // MARK: - Persistence

    private func saveEntries() {
        guard let encoded = try? JSONEncoder().encode(entries) else { return }
        userDefaults.set(encoded, forKey: StorageKey.entries)
    }
}
