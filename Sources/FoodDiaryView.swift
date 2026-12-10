import SwiftUI

struct FoodDiaryView: View {
    @EnvironmentObject var mealStore: MealStore

    @State private var selectedDate: Date = Date()
    @State private var showDatePicker = false
    @State private var showGoalEditor = false
    @State private var scannerTarget: ScannerTarget?
    @State private var editingItem: FoodItem?

    private let calendar = Calendar.current

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    DateSwitcherBar(
                        selectedDate: $selectedDate,
                        onOpenPicker: { showDatePicker = true }
                    )

                    DailySummaryCard(
                        consumedCalories: mealStore.totalCalories(for: selectedDate),
                        calorieGoal: mealStore.calorieGoal,
                        consumedCarbs: mealStore.totalCarbs(for: selectedDate),
                        carbsGoal: mealStore.carbsGoal,
                        consumedProtein: mealStore.totalProtein(for: selectedDate),
                        proteinGoal: mealStore.proteinGoal,
                        consumedFat: mealStore.totalFat(for: selectedDate),
                        fatGoal: mealStore.fatGoal,
                        onEditGoals: { showGoalEditor = true }
                    )

                    ForEach(MealCategory.allCases) { category in
                        let items = mealStore.entries(for: selectedDate, category: category).flatMap(\.items)
                        MealCategoryCard(
                            category: category,
                            items: items,
                            onAdd: {
                                scannerTarget = ScannerTarget(category: category, date: selectedDate)
                            },
                            onTapItem: { item in
                                editingItem = item
                            },
                            onDeleteItem: { item in
                                withAnimation {
                                    mealStore.deleteItem(id: item.id)
                                }
                            }
                        )
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 12)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Food Diary")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !calendar.isDateInToday(selectedDate) {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Today") {
                            withAnimation {
                                selectedDate = Date()
                            }
                        }
                    }
                }
            }
            .sheet(isPresented: $showDatePicker) {
                DatePickerSheet(selectedDate: $selectedDate)
            }
            .sheet(isPresented: $showGoalEditor) {
                GoalEditorSheet(mealStore: mealStore)
            }
            .sheet(item: $scannerTarget) { target in
                FoodScannerView(
                    initialCategory: target.category,
                    targetDate: target.date,
                    isPresentedModally: true
                )
                .environmentObject(mealStore)
            }
            .sheet(item: $editingItem) { item in
                WeightEditorSheet(
                    item: item,
                    onSave: { newGrams in
                        mealStore.updateItemWeight(itemID: item.id, grams: newGrams)
                    },
                    onDelete: {
                        mealStore.deleteItem(id: item.id)
                    }
                )
            }
        }
    }
}

private struct ScannerTarget: Identifiable {
    let id = UUID()
    let category: MealCategory
    let date: Date
}

// MARK: - Date Switcher Bar

private struct DateSwitcherBar: View {
    @Binding var selectedDate: Date
    let onOpenPicker: () -> Void

    private let calendar = Calendar.current

    private var dateTitle: String {
        if calendar.isDateInToday(selectedDate) {
            return "Today"
        } else if calendar.isDateInYesterday(selectedDate) {
            return "Yesterday"
        } else if calendar.isDateInTomorrow(selectedDate) {
            return "Tomorrow"
        }
        return selectedDate.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }

    var body: some View {
        HStack {
            Button {
                shiftDate(by: -1)
            } label: {
                Image(systemName: "chevron.left")
                    .font(.body.weight(.semibold))
                    .frame(width: 40, height: 36)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Previous Day")

            Spacer()

            Button(action: onOpenPicker) {
                HStack(spacing: 6) {
                    Image(systemName: "calendar")
                        .font(.subheadline)
                    Text(dateTitle)
                        .font(.headline)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Color(.tertiarySystemFill), in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Select Date")

            Spacer()

            Button {
                shiftDate(by: 1)
            } label: {
                Image(systemName: "chevron.right")
                    .font(.body.weight(.semibold))
                    .frame(width: 40, height: 36)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Next Day")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func shiftDate(by days: Int) {
        guard let nextDate = calendar.date(byAdding: .day, value: days, to: selectedDate) else { return }
        withAnimation(.easeInOut(duration: 0.2)) {
            selectedDate = nextDate
        }
    }
}

// MARK: - VeSync-style Daily Summary Card

private struct DailySummaryCard: View {
    let consumedCalories: Double
    let calorieGoal: Double
    let consumedCarbs: Double
    let carbsGoal: Double
    let consumedProtein: Double
    let proteinGoal: Double
    let consumedFat: Double
    let fatGoal: Double
    let onEditGoals: () -> Void

    private var remainingCalories: Double {
        calorieGoal - consumedCalories
    }

    private var isOverGoal: Bool {
        consumedCalories > calorieGoal
    }

    private var ringProgress: Double {
        guard calorieGoal > 0 else { return 0 }
        return min(consumedCalories / calorieGoal, 1.0)
    }

    var body: some View {
        VStack(spacing: 18) {
            HStack {
                Text("Daily Summary")
                    .font(.headline)

                Spacer()

                Button(action: onEditGoals) {
                    Label("Goals", systemImage: "slider.horizontal.3")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color(.tertiarySystemFill), in: Capsule())
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 16) {
                SummaryStatColumn(
                    title: "Consumed",
                    value: "\(Int(consumedCalories.rounded()))",
                    unit: "kcal"
                )

                ZStack {
                    Circle()
                        .stroke(Color(.systemGray5), lineWidth: 14)

                    Circle()
                        .trim(from: 0, to: ringProgress)
                        .stroke(
                            isOverGoal ? Color.red : Color.teal,
                            style: StrokeStyle(lineWidth: 14, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .animation(.easeInOut(duration: 0.35), value: ringProgress)

                    VStack(spacing: 2) {
                        Text("\(Int(abs(remainingCalories).rounded()))")
                            .font(.system(size: 26, weight: .bold, design: .rounded))
                            .foregroundStyle(isOverGoal ? .red : .primary)
                            .monospacedDigit()

                        Text(isOverGoal ? "kcal over" : "kcal left")
                            .font(.caption)
                            .foregroundStyle(isOverGoal ? .red : .secondary)
                    }
                }
                .frame(width: 132, height: 132)

                SummaryStatColumn(
                    title: "Goal",
                    value: "\(Int(calorieGoal.rounded()))",
                    unit: "kcal"
                )
            }

            VStack(spacing: 12) {
                MacroProgressRow(
                    title: "Carbs",
                    consumed: consumedCarbs,
                    goal: carbsGoal,
                    color: .orange
                )
                MacroProgressRow(
                    title: "Protein",
                    consumed: consumedProtein,
                    goal: proteinGoal,
                    color: .blue
                )
                MacroProgressRow(
                    title: "Fat",
                    consumed: consumedFat,
                    goal: fatGoal,
                    color: .red
                )
            }
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

private struct SummaryStatColumn: View {
    let title: String
    let value: String
    let unit: String

    var body: some View {
        VStack(spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.title3.weight(.semibold))
                .monospacedDigit()
            Text(unit)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

private struct MacroProgressRow: View {
    let title: String
    let consumed: Double
    let goal: Double
    let color: Color

    private var progress: Double {
        guard goal > 0 else { return 0 }
        return min(consumed / goal, 1.0)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                    .font(.subheadline.weight(.medium))
                Spacer()
                Text("\(formatDiaryNumber(consumed))g / \(formatDiaryNumber(goal))g")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }

            Capsule()
                .fill(Color(.systemGray5))
                .frame(height: 8)
                .overlay(alignment: .leading) {
                    GeometryReader { geometry in
                        Capsule()
                            .fill(consumed > goal && goal > 0 ? Color.red : color)
                            .frame(width: geometry.size.width * progress, height: 8)
                            .animation(.easeInOut(duration: 0.3), value: progress)
                    }
                }
        }
    }
}

// MARK: - Meal Category Card

private struct MealCategoryCard: View {
    let category: MealCategory
    let items: [FoodItem]
    let onAdd: () -> Void
    let onTapItem: (FoodItem) -> Void
    let onDeleteItem: (FoodItem) -> Void

    private var subtotalCalories: Double {
        items.reduce(0) { $0 + $1.calories }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: category.systemImage)
                    .font(.title3)
                    .foregroundStyle(category.accentColor)
                    .frame(width: 28)

                VStack(alignment: .leading, spacing: 2) {
                    Text(category.rawValue)
                        .font(.headline)
                    Text("\(Int(subtotalCalories.rounded())) kcal")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }

                Spacer()

                Button(action: onAdd) {
                    Image(systemName: "plus.circle.fill")
                        .font(.title2)
                        .foregroundStyle(category.accentColor)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Add to \(category.rawValue)")
            }

            if items.isEmpty {
                Text("No foods logged yet")
                    .font(.subheadline)
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 4)
            } else {
                Divider()

                VStack(spacing: 10) {
                    ForEach(items) { item in
                        FoodItemRow(
                            item: item,
                            onTap: { onTapItem(item) },
                            onDelete: { onDeleteItem(item) }
                        )

                        if item.id != items.last?.id {
                            Divider()
                        }
                    }
                }
            }
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

private struct FoodItemRow: View {
    let item: FoodItem
    let onTap: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onTap) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(item.name)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                            Text("\(formatDiaryNumber(item.grams)) g")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Text("P: \(formatDiaryNumber(item.protein))g  C: \(formatDiaryNumber(item.carbs))g  F: \(formatDiaryNumber(item.fat))g")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Text("\(Int(item.calories.rounded())) kcal")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .monospacedDigit()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button(role: .destructive, action: onDelete) {
                Image(systemName: "trash")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(6)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Delete \(item.name)")
        }
    }
}

// MARK: - Sheets

private struct DatePickerSheet: View {
    @Binding var selectedDate: Date
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack {
                DatePicker(
                    "Diary Date",
                    selection: $selectedDate,
                    displayedComponents: .date
                )
                .datePickerStyle(.graphical)
                .padding()

                Spacer()
            }
            .navigationTitle("Select Date")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Today") {
                        selectedDate = Date()
                        dismiss()
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.medium])
    }
}

private struct GoalEditorSheet: View {
    @ObservedObject var mealStore: MealStore
    @Environment(\.dismiss) private var dismiss

    @State private var calories: Double
    @State private var protein: Double
    @State private var carbs: Double
    @State private var fat: Double

    init(mealStore: MealStore) {
        self.mealStore = mealStore
        _calories = State(initialValue: mealStore.calorieGoal)
        _protein = State(initialValue: mealStore.proteinGoal)
        _carbs = State(initialValue: mealStore.carbsGoal)
        _fat = State(initialValue: mealStore.fatGoal)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Daily Targets") {
                    GoalInputRow(title: "Calories", unit: "kcal", value: $calories)
                    GoalInputRow(title: "Protein", unit: "g", value: $protein)
                    GoalInputRow(title: "Carbs", unit: "g", value: $carbs)
                    GoalInputRow(title: "Fat", unit: "g", value: $fat)
                }

                Section {
                    Button("Reset to Defaults") {
                        calories = MealStore.DefaultGoals.calories
                        protein = MealStore.DefaultGoals.protein
                        carbs = MealStore.DefaultGoals.carbs
                        fat = MealStore.DefaultGoals.fat
                    }
                }
            }
            .navigationTitle("Daily Goals")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        mealStore.calorieGoal = max(0, calories)
                        mealStore.proteinGoal = max(0, protein)
                        mealStore.carbsGoal = max(0, carbs)
                        mealStore.fatGoal = max(0, fat)
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }
}

private struct GoalInputRow: View {
    let title: String
    let unit: String
    @Binding var value: Double

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            TextField(title, value: $value, format: .number)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(width: 90)
            Text(unit)
                .foregroundStyle(.secondary)
                .frame(width: 36, alignment: .leading)
        }
    }
}

private struct WeightEditorSheet: View {
    let item: FoodItem
    let onSave: (Double) -> Void
    let onDelete: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var grams: Double

    init(item: FoodItem, onSave: @escaping (Double) -> Void, onDelete: @escaping () -> Void) {
        self.item = item
        self.onSave = onSave
        self.onDelete = onDelete
        _grams = State(initialValue: item.grams)
    }

    private var previewCalories: Double { (grams / 100.0) * item.caloriesPer100g }
    private var previewProtein: Double { (grams / 100.0) * item.proteinPer100g }
    private var previewCarbs: Double { (grams / 100.0) * item.carbsPer100g }
    private var previewFat: Double { (grams / 100.0) * item.fatPer100g }

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                VStack(spacing: 4) {
                    Text(item.name)
                        .font(.title3.weight(.semibold))
                    Text("\(Int(previewCalories.rounded())) kcal")
                        .font(.headline)
                        .foregroundStyle(.teal)
                    Text("P: \(formatDiaryNumber(previewProtein))g  C: \(formatDiaryNumber(previewCarbs))g  F: \(formatDiaryNumber(previewFat))g")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                VStack(spacing: 8) {
                    HStack {
                        Text("Weight")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("\(formatDiaryNumber(grams)) g")
                            .font(.title3.weight(.bold))
                            .monospacedDigit()
                    }

                    Slider(value: $grams, in: 0...max(1000, ceil(item.grams)), step: 5)
                        .tint(.teal)
                }
                .padding()
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                Button(role: .destructive) {
                    onDelete()
                    dismiss()
                } label: {
                    Label("Delete Food", systemImage: "trash")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)

                Spacer()
            }
            .padding()
            .navigationTitle("Adjust Portion")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        onSave(grams)
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.height(340)])
    }
}

// MARK: - Formatting & Category Styling

private extension MealCategory {
    var systemImage: String {
        switch self {
        case .breakfast: return "sunrise.fill"
        case .lunch: return "sun.max.fill"
        case .dinner: return "moon.stars.fill"
        case .snack: return "leaf.fill"
        }
    }

    var accentColor: Color {
        switch self {
        case .breakfast: return .orange
        case .lunch: return .teal
        case .dinner: return .indigo
        case .snack: return .green
        }
    }
}

private func formatDiaryNumber(_ value: Double) -> String {
    let rounded = (value * 10).rounded() / 10
    if rounded.truncatingRemainder(dividingBy: 1) == 0 {
        return String(Int(rounded))
    }
    return String(format: "%.1f", rounded)
}
