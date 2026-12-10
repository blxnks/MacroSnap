import Foundation
import UIKit

enum FoodAnalyzerError: LocalizedError {
    case missingAPIKey
    case invalidImage
    case invalidURL
    case httpError(statusCode: Int, message: String?)
    case emptyResponse
    case decodingFailed
    case productNotFound(barcode: String)

    var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return "Please enter your Gemini API key to analyze meal photos."
        case .invalidImage:
            return "Could not prepare the selected image for analysis."
        case .invalidURL:
            return "Could not construct the request URL."
        case .httpError(let statusCode, let message):
            if let message, !message.isEmpty {
                return "Request failed (\(statusCode)): \(message)"
            }
            return "Request failed with HTTP status \(statusCode)."
        case .emptyResponse:
            return "No food items were detected in the photo."
        case .decodingFailed:
            return "Could not parse the nutrition response."
        case .productNotFound(let barcode):
            return "No product found for barcode \(barcode)."
        }
    }
}

final class FoodAnalyzer {
    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    // MARK: - Gemini Vision Analysis

    func analyzeFood(image: UIImage, apiKey: String) async throws -> [FoodItem] {
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedKey.isEmpty else {
            throw FoodAnalyzerError.missingAPIKey
        }

        guard let jpegData = prepareJPEGData(from: image) else {
            throw FoodAnalyzerError.invalidImage
        }

        guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent") else {
            throw FoodAnalyzerError.invalidURL
        }

        let prompt = """
        Identify every distinct food item visible in this meal photo. Estimate each item's portion weight in grams and provide accurate nutritional values per 100g (caloriesPer100g, proteinPer100g, carbsPer100g, fatPer100g). Return only a JSON array matching the schema.
        """

        let payload = GeminiRequest(
            contents: [
                .init(parts: [
                    .init(text: prompt, inlineData: nil),
                    .init(
                        text: nil,
                        inlineData: .init(
                            mimeType: "image/jpeg",
                            data: jpegData.base64EncodedString()
                        )
                    )
                ])
            ],
            generationConfig: .init(
                responseMimeType: "application/json",
                responseSchema: .foodArraySchema
            )
        )

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(trimmedKey, forHTTPHeaderField: "x-goog-api-key")
        request.httpBody = try JSONEncoder().encode(payload)

        let (data, response) = try await session.data(for: request)

        if let httpResponse = response as? HTTPURLResponse, !(200...299).contains(httpResponse.statusCode) {
            let apiError = try? JSONDecoder().decode(GeminiErrorEnvelope.self, from: data)
            throw FoodAnalyzerError.httpError(
                statusCode: httpResponse.statusCode,
                message: apiError?.error.message
            )
        }

        let envelope = try JSONDecoder().decode(GeminiResponse.self, from: data)
        guard let rawJSONText = envelope.candidates?
            .first?
            .content?
            .parts?
            .compactMap(\.text)
            .joined()
            .trimmingCharacters(in: .whitespacesAndNewlines),
            !rawJSONText.isEmpty else {
            throw FoodAnalyzerError.emptyResponse
        }

        let cleanedJSON = stripMarkdownCodeFences(rawJSONText)
        guard let jsonData = cleanedJSON.data(using: .utf8) else {
            throw FoodAnalyzerError.decodingFailed
        }

        let detectedDTOs = try JSONDecoder().decode([GeminiFoodDTO].self, from: jsonData)
        let items = detectedDTOs.map { dto in
            FoodItem(
                name: dto.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Food Item" : dto.name,
                grams: max(1, dto.grams),
                caloriesPer100g: max(0, dto.caloriesPer100g),
                proteinPer100g: max(0, dto.proteinPer100g),
                carbsPer100g: max(0, dto.carbsPer100g),
                fatPer100g: max(0, dto.fatPer100g)
            )
        }

        guard !items.isEmpty else {
            throw FoodAnalyzerError.emptyResponse
        }
        return items
    }

    // MARK: - Open Food Facts Barcode Lookup

    func lookupBarcode(_ rawBarcode: String) async throws -> FoodItem {
        let barcode = rawBarcode.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !barcode.isEmpty,
              let encoded = barcode.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
              let url = URL(string: "https://world.openfoodfacts.org/api/v2/product/\(encoded).json") else {
            throw FoodAnalyzerError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("MacroSnap/1.0 (iOS)", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await session.data(for: request)

        if let httpResponse = response as? HTTPURLResponse, !(200...299).contains(httpResponse.statusCode) {
            if httpResponse.statusCode == 404 {
                throw FoodAnalyzerError.productNotFound(barcode: barcode)
            }
            throw FoodAnalyzerError.httpError(statusCode: httpResponse.statusCode, message: nil)
        }

        let decoded = try JSONDecoder().decode(OpenFoodFactsResponse.self, from: data)
        guard decoded.status == 1, let product = decoded.product else {
            throw FoodAnalyzerError.productNotFound(barcode: barcode)
        }

        let resolvedName = [product.productName, product.productNameEn, product.genericName]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty } ?? "Product \(barcode)"

        let nutriments = product.nutriments
        let calories = nutriments?.resolvedCaloriesPer100g ?? 0
        let protein = max(0, nutriments?.proteins100g ?? 0)
        let carbs = max(0, nutriments?.carbohydrates100g ?? 0)
        let fat = max(0, nutriments?.fat100g ?? 0)

        return FoodItem(
            name: resolvedName,
            grams: 100,
            caloriesPer100g: max(0, calories),
            proteinPer100g: protein,
            carbsPer100g: carbs,
            fatPer100g: fat
        )
    }

    // MARK: - Helpers

    private func prepareJPEGData(from image: UIImage) -> Data? {
        let maxDimension: CGFloat = 1024
        let size = image.size
        let longestSide = max(size.width, size.height)

        let targetImage: UIImage
        if longestSide > maxDimension, longestSide > 0 {
            let scale = maxDimension / longestSide
            let newSize = CGSize(width: size.width * scale, height: size.height * scale)
            let renderer = UIGraphicsImageRenderer(size: newSize)
            targetImage = renderer.image { _ in
                image.draw(in: CGRect(origin: .zero, size: newSize))
            }
        } else {
            targetImage = image
        }

        return targetImage.jpegData(compressionQuality: 0.8)
    }

    private func stripMarkdownCodeFences(_ text: String) -> String {
        var result = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if result.hasPrefix("```") {
            if let firstNewline = result.firstIndex(of: "\n") {
                result = String(result[result.index(after: firstNewline)...])
            }
            if result.hasSuffix("```") {
                result = String(result.dropLast(3))
            }
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

// MARK: - Gemini DTOs

private struct GeminiRequest: Encodable {
    struct Content: Encodable {
        let parts: [Part]
    }

    struct Part: Encodable {
        let text: String?
        let inlineData: InlineData?

        enum CodingKeys: String, CodingKey {
            case text
            case inlineData = "inline_data"
        }
    }

    struct InlineData: Encodable {
        let mimeType: String
        let data: String

        enum CodingKeys: String, CodingKey {
            case mimeType = "mime_type"
            case data
        }
    }

    struct GenerationConfig: Encodable {
        let responseMimeType: String
        let responseSchema: Schema
    }

    struct Schema: Encodable {
        let type: String
        let items: ItemSchema?

        struct ItemSchema: Encodable {
            let type: String
            let properties: [String: PropertySchema]
            let required: [String]
        }

        struct PropertySchema: Encodable {
            let type: String
        }

        static let foodArraySchema = Schema(
            type: "ARRAY",
            items: ItemSchema(
                type: "OBJECT",
                properties: [
                    "name": PropertySchema(type: "STRING"),
                    "grams": PropertySchema(type: "NUMBER"),
                    "caloriesPer100g": PropertySchema(type: "NUMBER"),
                    "proteinPer100g": PropertySchema(type: "NUMBER"),
                    "carbsPer100g": PropertySchema(type: "NUMBER"),
                    "fatPer100g": PropertySchema(type: "NUMBER")
                ],
                required: [
                    "name",
                    "grams",
                    "caloriesPer100g",
                    "proteinPer100g",
                    "carbsPer100g",
                    "fatPer100g"
                ]
            )
        )
    }

    let contents: [Content]
    let generationConfig: GenerationConfig
}

private struct GeminiResponse: Decodable {
    struct Candidate: Decodable {
        struct Content: Decodable {
            struct Part: Decodable {
                let text: String?
            }
            let parts: [Part]?
        }
        let content: Content?
    }
    let candidates: [Candidate]?
}

private struct GeminiErrorEnvelope: Decodable {
    struct APIError: Decodable {
        let message: String?
    }
    let error: APIError
}

private struct GeminiFoodDTO: Decodable {
    let name: String
    let grams: Double
    let caloriesPer100g: Double
    let proteinPer100g: Double
    let carbsPer100g: Double
    let fatPer100g: Double
}

// MARK: - Open Food Facts DTOs

private struct OpenFoodFactsResponse: Decodable {
    let status: Int?
    let product: Product?

    struct Product: Decodable {
        let productName: String?
        let productNameEn: String?
        let genericName: String?
        let nutriments: Nutriments?

        enum CodingKeys: String, CodingKey {
            case productName = "product_name"
            case productNameEn = "product_name_en"
            case genericName = "generic_name"
            case nutriments
        }
    }

    struct Nutriments: Decodable {
        let energyKcal100g: Double?
        let energyKcal: Double?
        let energy100g: Double?
        let proteins100g: Double?
        let carbohydrates100g: Double?
        let fat100g: Double?

        var resolvedCaloriesPer100g: Double {
            if let kcal = energyKcal100g {
                return kcal
            }
            if let kcal = energyKcal {
                return kcal
            }
            if let kj = energy100g {
                return kj / 4.184
            }
            return 0
        }

        enum CodingKeys: String, CodingKey {
            case energyKcal100g = "energy-kcal_100g"
            case energyKcal = "energy-kcal"
            case energy100g = "energy_100g"
            case proteins100g = "proteins_100g"
            case carbohydrates100g = "carbohydrates_100g"
            case fat100g = "fat_100g"
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            energyKcal100g = Self.decodeFlexibleDouble(from: container, forKey: .energyKcal100g)
            energyKcal = Self.decodeFlexibleDouble(from: container, forKey: .energyKcal)
            energy100g = Self.decodeFlexibleDouble(from: container, forKey: .energy100g)
            proteins100g = Self.decodeFlexibleDouble(from: container, forKey: .proteins100g)
            carbohydrates100g = Self.decodeFlexibleDouble(from: container, forKey: .carbohydrates100g)
            fat100g = Self.decodeFlexibleDouble(from: container, forKey: .fat100g)
        }

        private static func decodeFlexibleDouble(
            from container: KeyedDecodingContainer<CodingKeys>,
            forKey key: CodingKeys
        ) -> Double? {
            if let doubleValue = try? container.decode(Double.self, forKey: key) {
                return doubleValue
            }
            if let intValue = try? container.decode(Int.self, forKey: key) {
                return Double(intValue)
            }
            if let stringValue = try? container.decode(String.self, forKey: key) {
                return Double(stringValue)
            }
            return nil
        }
    }
}
