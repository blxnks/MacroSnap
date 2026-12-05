import SwiftUI
import Charts

struct MacroChartView: View {
    @EnvironmentObject var mealStore: MealStore
    
    var body: some View {
        NavigationStack {
            List {
                Section("Today's Summary") {
                    let today = mealStore.todayMeals
                    let totalCals = today.flatMap { $0.items }.reduce(0) { $0 + $1.totalCalories }
                    Text("\(Int(totalCals)) kcal")
                        .font(.title)
                        .bold()
                }
                
                Section("Macros (Last 7 Days)") {
                    Chart {
                        ForEach(0..<7, id: \.self) { i in
                            // Mock data for the chart
                            BarMark(x: .value("Day", i), y: .value("Protein", Double.random(in: 50...150)), label: .value("Type", "Protein"))
                                .foregroundStyle(.blue)
                            BarMark(x: .value("Day", i), y: .value("Carbs", Double.random(in: 50...150)), label: .value("Type", "Carbs"))
                                .foregroundStyle(.orange)
                            BarMark(x: .value("Day", i), y: .value("Fat", Double.random(in: 50...150)), label: .value("Type", "Fat"))
                                .foregroundStyle(.red)
                        }
                    }
                    .frame(height: 200)
                    .padding(.vertical)
                }
                
                Section("Logged Meals") {
                    ForEach(mealStore.todayMeals) { meal in
                        VStack(alignment: .leading) {
                            Text(meal.items.map { $0.name }.joined(separator: ", "))
                                .font(.headline)
                            Text("\(meal.items.count) items")
                                .font(.caption)
                        }
                    }
                }
            }
            .navigationTitle("Macros & Chart")
        }
    }
}
