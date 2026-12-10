import SwiftUI
import UIKit
import PhotosUI
import VisionKit
import AVFoundation

enum FoodLoggingMode: String, CaseIterable, Identifiable {
    case aiPhoto = "AI Photo"
    case barcode = "Barcode"
    case manualScale = "Manual / Scale"

    var id: String { rawValue }
}

struct FoodScannerView: View {
    @EnvironmentObject var mealStore: MealStore
    @Environment(\.dismiss) private var dismiss

    let targetDate: Date
    let isPresentedModally: Bool

    @State private var selectedCategory: MealCategory
    @State private var selectedMode: FoodLoggingMode = .aiPhoto
    @State private var showAPIKeySheet = false

    private let analyzer = FoodAnalyzer()

    init(
        initialCategory: MealCategory = .snack,
        targetDate: Date = Date(),
        isPresentedModally: Bool = false
    ) {
        self.targetDate = targetDate
        self.isPresentedModally = isPresentedModally
        _selectedCategory = State(initialValue: initialCategory)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                VStack(spacing: 10) {
                    Picker("Meal", selection: $selectedCategory) {
                        ForEach(MealCategory.allCases) { category in
                            Text(category.rawValue).tag(category)
                        }
                    }
                    .pickerStyle(.segmented)

                    Picker("Mode", selection: $selectedMode) {
                        ForEach(FoodLoggingMode.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                }
                .padding(.horizontal)
                .padding(.top, 8)

                switch selectedMode {
                case .aiPhoto:
                    AIPhotoLoggingView(
                        analyzer: analyzer,
                        selectedCategory: selectedCategory,
                        onSaveItems: logItemsAndFinish
                    )
                case .barcode:
                    BarcodeLoggingView(
                        analyzer: analyzer,
                        selectedCategory: selectedCategory,
                        onSaveItem: { item in
                            logItemsAndFinish([item])
                        }
                    )
                case .manualScale:
                    ManualScaleLoggingView(
                        selectedCategory: selectedCategory,
                        onSaveItem: { item in
                            logItemsAndFinish([item])
                        }
                    )
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Log Food")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if isPresentedModally {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                    }
                }

                if selectedMode == .aiPhoto {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            showAPIKeySheet = true
                        } label: {
                            Image(systemName: "key.fill")
                        }
                        .accessibilityLabel("Gemini API Key Settings")
                    }
                }
            }
            .sheet(isPresented: $showAPIKeySheet) {
                GeminiAPIKeySheet()
            }
        }
    }

    private func logItemsAndFinish(_ items: [FoodItem]) {
        guard !items.isEmpty else { return }
        mealStore.addItems(items, to: selectedCategory, on: targetDate)
        if isPresentedModally {
            dismiss()
        }
    }
}

// MARK: - 1. AI Photo Mode

private struct AIPhotoLoggingView: View {
    let analyzer: FoodAnalyzer
    let selectedCategory: MealCategory
    let onSaveItems: ([FoodItem]) -> Void

    @AppStorage("geminiAPIKey") private var geminiAPIKey: String = ""
    @State private var draftKey: String = ""

    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var selectedImage: UIImage?
    @State private var showCameraPicker = false
    @State private var isAnalyzing = false
    @State private var errorMessage: String?
    @State private var detectedItems: [FoodItem] = []

    private var hasAPIKey: Bool {
        !geminiAPIKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                if !hasAPIKey {
                    APIKeyPromptCard(draftKey: $draftKey) {
                        geminiAPIKey = draftKey.trimmingCharacters(in: .whitespacesAndNewlines)
                        draftKey = ""
                        errorMessage = nil
                    }
                }

                photoCaptureCard

                if isAnalyzing {
                    HStack(spacing: 12) {
                        ProgressView()
                        Text("Analyzing meal with Gemini...")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }

                if let errorMessage {
                    ErrorBanner(message: errorMessage)
                }

                if !detectedItems.isEmpty {
                    reviewItemsCard
                }
            }
            .padding()
        }
        .sheet(isPresented: $showCameraPicker) {
            CameraImagePicker { image in
                selectedImage = image
                analyze(image: image)
            }
        }
        .onChange(of: selectedPhotoItem) {
            guard let item = selectedPhotoItem else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let image = UIImage(data: data) {
                    selectedImage = image
                    analyze(image: image)
                }
            }
        }
    }

    private var photoCaptureCard: some View {
        VStack(spacing: 14) {
            if let selectedImage {
                Image(uiImage: selectedImage)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity)
                    .frame(height: 190)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "sparkles")
                        .font(.largeTitle)
                        .foregroundStyle(.teal)
                    Text("Snap or choose a meal photo")
                        .font(.headline)
                    Text("Gemini detects foods, portion grams, and macros.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
            }

            HStack(spacing: 12) {
                if UIImagePickerController.isSourceTypeAvailable(.camera) {
                    Button {
                        showCameraPicker = true
                    } label: {
                        Label("Camera", systemImage: "camera.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.teal)
                    .disabled(isAnalyzing)
                }

                PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                    Label("Photo Library", systemImage: "photo.on.rectangle")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(isAnalyzing)
            }
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var reviewItemsCard: some View {
        let totalCalories = detectedItems.reduce(0) { $0 + $1.calories }

        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Detected Items")
                    .font(.headline)
                Spacer()
                Text("\(Int(totalCalories.rounded())) kcal")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.teal)
                    .monospacedDigit()
            }

            ForEach($detectedItems) { $item in
                DetectedFoodReviewRow(
                    item: $item,
                    onRemove: {
                        detectedItems.removeAll { $0.id == item.id }
                    }
                )

                if item.id != detectedItems.last?.id {
                    Divider()
                }
            }

            Button {
                onSaveItems(detectedItems)
                detectedItems.removeAll()
                selectedImage = nil
                selectedPhotoItem = nil
            } label: {
                Text("Add to \(selectedCategory.rawValue)")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(.teal)
            .padding(.top, 4)
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func analyze(image: UIImage) {
        guard hasAPIKey else {
            errorMessage = FoodAnalyzerError.missingAPIKey.localizedDescription
            return
        }

        errorMessage = nil
        isAnalyzing = true

        Task {
            do {
                let items = try await analyzer.analyzeFood(image: image, apiKey: geminiAPIKey)
                detectedItems = items
            } catch {
                errorMessage = error.localizedDescription
            }
            isAnalyzing = false
        }
    }
}

private struct DetectedFoodReviewRow: View {
    @Binding var item: FoodItem
    let onRemove: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(item.name)
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(Int(item.calories.rounded())) kcal")
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                Button(role: .destructive, action: onRemove) {
                    Image(systemName: "trash")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Remove \(item.name)")
            }

            HStack(spacing: 8) {
                Text("P: \(formatScannerNumber(item.protein))g  C: \(formatScannerNumber(item.carbs))g  F: \(formatScannerNumber(item.fat))g")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Spacer()

                HStack(spacing: 6) {
                    Button("-10g") {
                        item.grams = max(0, item.grams - 10)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    TextField("g", value: $item.grams, format: .number)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.center)
                        .frame(width: 56)
                        .textFieldStyle(.roundedBorder)

                    Text("g")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Button("+10g") {
                        item.grams += 10
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
        }
    }
}

private struct APIKeyPromptCard: View {
    @Binding var draftKey: String
    let onSave: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Gemini API Key Required", systemImage: "key.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.orange)

            Text("Enter your Google Gemini API key to enable AI photo analysis. Stored locally on device.")
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack {
                SecureField("Paste Gemini API key", text: $draftKey)
                    .textFieldStyle(.roundedBorder)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()

                Button("Save", action: onSave)
                    .buttonStyle(.borderedProminent)
                    .tint(.teal)
                    .disabled(draftKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

private struct GeminiAPIKeySheet: View {
    @AppStorage("geminiAPIKey") private var geminiAPIKey: String = ""
    @Environment(\.dismiss) private var dismiss
    @State private var draftKey: String = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Google Gemini API Key") {
                    SecureField("API Key", text: $draftKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }

                if !geminiAPIKey.isEmpty {
                    Section {
                        Button("Clear Saved Key", role: .destructive) {
                            geminiAPIKey = ""
                            draftKey = ""
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle("AI Settings")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                draftKey = geminiAPIKey
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        geminiAPIKey = draftKey.trimmingCharacters(in: .whitespacesAndNewlines)
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }
}

// MARK: - 2. Barcode Mode

private struct BarcodeLoggingView: View {
    let analyzer: FoodAnalyzer
    let selectedCategory: MealCategory
    let onSaveItem: (FoodItem) -> Void

    @State private var barcodeInput: String = ""
    @State private var showLiveScanner = false
    @State private var isLookingUp = false
    @State private var errorMessage: String?
    @State private var scannedItem: FoodItem?

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Scan or Enter Barcode")
                        .font(.headline)

                    HStack(spacing: 8) {
                        TextField("UPC / EAN barcode", text: $barcodeInput)
                            .keyboardType(.numberPad)
                            .textFieldStyle(.roundedBorder)

                        Button("Look Up") {
                            lookup(barcode: barcodeInput)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.teal)
                        .disabled(barcodeInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isLookingUp)
                    }

                    if DataScannerViewController.isSupported {
                        Button {
                            requestCameraAndOpenScanner()
                        } label: {
                            Label("Scan Barcode with Camera", systemImage: "barcode.viewfinder")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    } else {
                        Text("Live barcode camera scanning is unavailable on this device. Enter a UPC/EAN code above.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(16)
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                if isLookingUp {
                    HStack(spacing: 12) {
                        ProgressView()
                        Text("Looking up product in Open Food Facts...")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }

                if let errorMessage {
                    ErrorBanner(message: errorMessage)
                }

                if let item = Binding($scannedItem) {
                    ScannedProductCard(
                        item: item,
                        selectedCategory: selectedCategory,
                        onSave: {
                            onSaveItem(item.wrappedValue)
                            scannedItem = nil
                            barcodeInput = ""
                        }
                    )
                }
            }
            .padding()
        }
        .sheet(isPresented: $showLiveScanner) {
            BarcodeScannerSheet { code in
                barcodeInput = code
                lookup(barcode: code)
            }
        }
    }

    private func requestCameraAndOpenScanner() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            showLiveScanner = true
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                DispatchQueue.main.async {
                    if granted {
                        showLiveScanner = true
                    } else {
                        errorMessage = "Camera permission is required to scan barcodes."
                    }
                }
            }
        case .denied, .restricted:
            errorMessage = "Enable camera access in Settings or enter the barcode manually."
        @unknown default:
            errorMessage = "Camera access is unavailable."
        }
    }

    private func lookup(barcode: String) {
        errorMessage = nil
        isLookingUp = true

        Task {
            do {
                let item = try await analyzer.lookupBarcode(barcode)
                scannedItem = item
            } catch {
                scannedItem = nil
                errorMessage = error.localizedDescription
            }
            isLookingUp = false
        }
    }
}

private struct ScannedProductCard: View {
    @Binding var item: FoodItem
    let selectedCategory: MealCategory
    let onSave: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.name)
                        .font(.headline)
                    Text("Per 100g: \(Int(item.caloriesPer100g.rounded())) kcal · P \(formatScannerNumber(item.proteinPer100g))g · C \(formatScannerNumber(item.carbsPer100g))g · F \(formatScannerNumber(item.fatPer100g))g")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }

            Divider()

            WeightInputSection(grams: $item.grams)

            MacroPreviewBar(
                calories: item.calories,
                protein: item.protein,
                carbs: item.carbs,
                fat: item.fat
            )

            Button {
                onSave()
            } label: {
                Text("Add to \(selectedCategory.rawValue)")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(.teal)
            .disabled(item.grams <= 0)
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

// MARK: - 3. Manual / Scale Mode

private struct ManualScaleLoggingView: View {
    @EnvironmentObject var mealStore: MealStore

    let selectedCategory: MealCategory
    let onSaveItem: (FoodItem) -> Void

    @State private var name: String = ""
    @State private var grams: Double = 100
    @State private var caloriesPer100g: Double = 0
    @State private var proteinPer100g: Double = 0
    @State private var carbsPer100g: Double = 0
    @State private var fatPer100g: Double = 0

    private var recentFoods: [FoodItem] {
        mealStore.recentFoods()
    }

    private var sortedDatabaseFoods: [(name: String, cal: Double, pro: Double, carb: Double, fat: Double)] {
        MealStore.foodDatabase
            .map { (name: $0.key, cal: $0.value.cal, pro: $0.value.pro, carb: $0.value.carb, fat: $0.value.fat) }
            .sorted { $0.name < $1.name }
    }

    private var previewItem: FoodItem {
        FoodItem(
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            grams: max(0, grams),
            caloriesPer100g: max(0, caloriesPer100g),
            proteinPer100g: max(0, proteinPer100g),
            carbsPer100g: max(0, carbsPer100g),
            fatPer100g: max(0, fatPer100g)
        )
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Food Name")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        TextField("e.g., Chicken Breast", text: $name)
                            .textFieldStyle(.roundedBorder)
                    }

                    WeightInputSection(grams: $grams)

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                        MacroField(title: "Calories / 100g", value: $caloriesPer100g)
                        MacroField(title: "Protein / 100g", value: $proteinPer100g)
                        MacroField(title: "Carbs / 100g", value: $carbsPer100g)
                        MacroField(title: "Fat / 100g", value: $fatPer100g)
                    }

                    MacroPreviewBar(
                        calories: previewItem.calories,
                        protein: previewItem.protein,
                        carbs: previewItem.carbs,
                        fat: previewItem.fat
                    )

                    Button {
                        onSaveItem(previewItem)
                        resetForm()
                    } label: {
                        Text("Add to \(selectedCategory.rawValue)")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.teal)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || grams <= 0)
                }
                .padding(16)
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                if !recentFoods.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("Recent Foods")
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                            Text("Logs at \(formatScannerNumber(max(0, grams))) g")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }

                        ForEach(recentFoods) { recent in
                            HStack(spacing: 10) {
                                Button {
                                    populateForm(from: recent)
                                } label: {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(recent.name)
                                            .font(.subheadline.weight(.medium))
                                            .foregroundStyle(.primary)
                                        Text("\(Int(recent.caloriesPer100g.rounded())) kcal / 100g · P \(formatScannerNumber(recent.proteinPer100g))g · C \(formatScannerNumber(recent.carbsPer100g))g · F \(formatScannerNumber(recent.fatPer100g))g")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)

                                Button {
                                    let relogged = FoodItem(
                                        name: recent.name,
                                        grams: max(1, grams),
                                        caloriesPer100g: recent.caloriesPer100g,
                                        proteinPer100g: recent.proteinPer100g,
                                        carbsPer100g: recent.carbsPer100g,
                                        fatPer100g: recent.fatPer100g
                                    )
                                    onSaveItem(relogged)
                                } label: {
                                    Label("Log", systemImage: "plus.circle.fill")
                                        .font(.caption.weight(.semibold))
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(.teal)
                                .controlSize(.small)
                                .disabled(grams <= 0)
                            }

                            if recent.id != recentFoods.last?.id {
                                Divider()
                            }
                        }
                    }
                    .padding(16)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("Common Foods (per 100g)")
                        .font(.subheadline.weight(.semibold))

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(sortedDatabaseFoods, id: \.name) { preset in
                                Button(preset.name) {
                                    name = preset.name
                                    caloriesPer100g = preset.cal
                                    proteinPer100g = preset.pro
                                    carbsPer100g = preset.carb
                                    fatPer100g = preset.fat
                                }
                                .buttonStyle(.bordered)
                                .tint(name == preset.name ? .teal : .secondary)
                                .controlSize(.small)
                            }
                        }
                    }
                }
                .padding(16)
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            .padding()
        }
    }

    private func populateForm(from item: FoodItem) {
        name = item.name
        caloriesPer100g = item.caloriesPer100g
        proteinPer100g = item.proteinPer100g
        carbsPer100g = item.carbsPer100g
        fatPer100g = item.fatPer100g
    }

    private func resetForm() {
        name = ""
        grams = 100
        caloriesPer100g = 0
        proteinPer100g = 0
        carbsPer100g = 0
        fatPer100g = 0
    }
}

private struct MacroField: View {
    let title: String
    @Binding var value: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            TextField("0", value: $value, format: .number)
                .keyboardType(.decimalPad)
                .textFieldStyle(.roundedBorder)
        }
    }
}

// MARK: - Shared UI Helpers

private struct WeightInputSection: View {
    @Binding var grams: Double

    private let presets: [Double] = [50, 100, 150, 200]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Scale Weight")
                    .font(.subheadline.weight(.medium))
                Spacer()
                Button("-10g") {
                    grams = max(0, grams - 10)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                TextField("Grams", value: $grams, format: .number)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.center)
                    .frame(width: 72)
                    .textFieldStyle(.roundedBorder)

                Text("g")
                    .foregroundStyle(.secondary)

                Button("+10g") {
                    grams += 10
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            HStack(spacing: 8) {
                ForEach(presets, id: \.self) { preset in
                    Button("\(Int(preset))g") {
                        grams = preset
                    }
                    .buttonStyle(.bordered)
                    .tint(grams == preset ? .teal : .secondary)
                    .controlSize(.mini)
                }
            }
        }
    }
}

private struct MacroPreviewBar: View {
    let calories: Double
    let protein: Double
    let carbs: Double
    let fat: Double

    var body: some View {
        HStack {
            Text("\(Int(calories.rounded())) kcal")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.teal)
                .monospacedDigit()
            Spacer()
            Text("P: \(formatScannerNumber(protein))g  C: \(formatScannerNumber(carbs))g  F: \(formatScannerNumber(fat))g")
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

private struct ErrorBanner: View {
    let message: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            Text(message)
                .font(.caption)
                .foregroundStyle(.primary)
            Spacer()
        }
        .padding(12)
        .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

// MARK: - Camera & Barcode Scanner Representables

private struct CameraImagePicker: UIViewControllerRepresentable {
    let onImagePicked: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeCoordinator() -> Coordinator {
        Coordinator(onImagePicked: onImagePicked, dismiss: dismiss)
    }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        private let onImagePicked: (UIImage) -> Void
        private let dismiss: DismissAction

        init(onImagePicked: @escaping (UIImage) -> Void, dismiss: DismissAction) {
            self.onImagePicked = onImagePicked
            self.dismiss = dismiss
        }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            if let image = info[.originalImage] as? UIImage {
                onImagePicked(image)
            }
            dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            dismiss()
        }
    }
}

private struct BarcodeScannerSheet: View {
    let onBarcodeScanned: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                BarcodeDataScannerRepresentable(onBarcodeScanned: onBarcodeScanned)
                    .ignoresSafeArea()

                Text("Point camera at a UPC or EAN barcode")
                    .font(.subheadline.weight(.medium))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.ultraThinMaterial, in: Capsule())
                    .padding(.bottom, 24)
            }
            .navigationTitle("Scan Barcode")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
}

private struct BarcodeDataScannerRepresentable: UIViewControllerRepresentable {
    let onBarcodeScanned: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeCoordinator() -> Coordinator {
        Coordinator(onBarcodeScanned: onBarcodeScanned, dismiss: dismiss)
    }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode()],
            qualityLevel: .balanced,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: false,
            isPinchToZoomEnabled: true,
            isGuidanceEnabled: true,
            isHighlightingEnabled: true
        )
        scanner.delegate = context.coordinator
        return scanner
    }

    func updateUIViewController(_ uiViewController: DataScannerViewController, context: Context) {
        if DataScannerViewController.isSupported,
           DataScannerViewController.isAvailable,
           !uiViewController.isScanning {
            try? uiViewController.startScanning()
        }
    }

    static func dismantleUIViewController(_ uiViewController: DataScannerViewController, coordinator: Coordinator) {
        uiViewController.stopScanning()
    }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        private let onBarcodeScanned: (String) -> Void
        private let dismiss: DismissAction
        private var didEmit = false

        init(onBarcodeScanned: @escaping (String) -> Void, dismiss: DismissAction) {
            self.onBarcodeScanned = onBarcodeScanned
            self.dismiss = dismiss
        }

        func dataScanner(
            _ dataScanner: DataScannerViewController,
            didAdd addedItems: [RecognizedItem],
            allItems: [RecognizedItem]
        ) {
            emitFirstBarcode(from: addedItems)
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didTapOn item: RecognizedItem) {
            emitFirstBarcode(from: [item])
        }

        private func emitFirstBarcode(from items: [RecognizedItem]) {
            guard !didEmit else { return }
            for item in items {
                if case let .barcode(barcode) = item,
                   let value = barcode.payloadStringValue?.trimmingCharacters(in: .whitespacesAndNewlines),
                   !value.isEmpty {
                    didEmit = true
                    onBarcodeScanned(value)
                    dismiss()
                    return
                }
            }
        }
    }
}

private func formatScannerNumber(_ value: Double) -> String {
    let rounded = (value * 10).rounded() / 10
    if rounded.truncatingRemainder(dividingBy: 1) == 0 {
        return String(Int(rounded))
    }
    return String(format: "%.1f", rounded)
}
