import SwiftUI
import Charts

struct MacroChartView: View {
    @EnvironmentObject var mealStore: MealStore

    private let calendar = Calendar.current

    private var lastSevenDays: [Date] {
        let today = calendar.startOfDay(for: Date())
        return (-6...0).compactMap { offset in
            calendar.date(byAdding: .day, value: offset, to: today)
        }
    }

    private var chartData: [DailyMacroDatum] {
        lastSevenDays.flatMap { date in
            [
                DailyMacroDatum(date: date, macro: "Protein", grams: mealStore.totalProtein(for: date)),
                DailyMacroDatum(date: date, macro: "Carbs", grams: mealStore.totalCarbs(for: date)),
                DailyMacroDatum(date: date, macro: "Fat", grams: mealStore.totalFat(for: date))
            ]
        }
    }

    private var maxDailyMacroTotal: Double {
        let highest = lastSevenDays.map { date in
            mealStore.totalProtein(for: date) + mealStore.totalCarbs(for: date) + mealStore.totalFat(for: date)
        }.max() ?? 0
        let goalTotal = mealStore.proteinGoal + mealStore.carbsGoal + mealStore.fatGoal
        return max(highest, goalTotal, 100)
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Macros (Last 7 Days)") {
                    Chart(chartData) { datum in
                        BarMark(
                            x: .value("Date", datum.date, unit: .day),
                            y: .value("Grams", datum.grams)
                        )
                        .foregroundStyle(by: .value("Macro", datum.macro))
                    }
                    .chartForegroundStyleScale([
                        "Protein": Color.blue,
                        "Carbs": Color.orange,
                        "Fat": Color.red
                    ])
                    .chartYScale(domain: 0...maxDailyMacroTotal)
                    .chartXAxis {
                        AxisMarks(values: .stride(by: .day)) { _ in
                            AxisGridLine()
                            AxisValueLabel(format: .dateTime.month(.defaultDigits).day(), centered: true)
                        }
                    }
                    .frame(height: 220)
                    .padding(.vertical, 8)
                }

                Section("Daily Breakdown") {
                    ForEach(lastSevenDays.reversed(), id: \.self) { date in
                        let cals = mealStore.totalCalories(for: date)
                        let protein = mealStore.totalProtein(for: date)
                        let carbs = mealStore.totalCarbs(for: date)
                        let fat = mealStore.totalFat(for: date)

                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(dayLabel(for: date))
                                    .font(.headline)
                                Text("P: \(Int(protein.rounded()))g  C: \(Int(carbs.rounded()))g  F: \(Int(fat.rounded()))g")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer()

                            Text("\(Int(cals.rounded())) kcal")
                                .font(.subheadline.weight(.semibold))
                                .monospacedDigit()
                        }
                    }
                }
            }
            .navigationTitle("Macro Trends")
        }
    }

    private func dayLabel(for date: Date) -> String {
        if calendar.isDateInToday(date) {
            return "Today"
        } else if calendar.isDateInYesterday(date) {
            return "Yesterday"
        }
        return date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }
}

private struct DailyMacroDatum: Identifiable {
    let date: Date
    let macro: String
    let grams: Double

    var id: String { "\(date.timeIntervalSince1970)-\(macro)" }
}
