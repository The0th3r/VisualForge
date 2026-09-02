import Foundation

enum AppSection: String, CaseIterable, Identifiable {
    case create
    case library
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .create: "Forge"
        case .library: "Library"
        case .settings: "Connections"
        }
    }

    var symbol: String {
        switch self {
        case .create: "flame.fill"
        case .library: "square.grid.2x2.fill"
        case .settings: "bolt.horizontal.circle.fill"
        }
    }
}

enum CanvasPreset: String, CaseIterable, Identifiable {
    case modelDefault
    case square
    case landscape
    case portrait
    case cinematic

    var id: String { rawValue }

    var title: String {
        switch self {
        case .modelDefault: "Model default"
        case .square: "Square"
        case .landscape: "Landscape"
        case .portrait: "Portrait"
        case .cinematic: "Cinematic"
        }
    }

    var dimensions: (width: Int, height: Int)? {
        switch self {
        case .modelDefault: nil
        case .square: (1024, 1024)
        case .landscape: (1344, 768)
        case .portrait: (768, 1344)
        case .cinematic: (1536, 640)
        }
    }

    var ratioLabel: String {
        switch self {
        case .modelDefault: "AUTO"
        case .square: "1:1"
        case .landscape: "7:4"
        case .portrait: "4:7"
        case .cinematic: "12:5"
        }
    }
}

struct GenerationDraft: Equatable {
    var prompt = ""
    var negativePrompt = ""
    var model = "seedream-3.0"
    var canvas: CanvasPreset = .modelDefault
    var usesSeed = false
    var seed = String(Int.random(in: 1...999_999_999))
    var advancedJSON = "{}"

    func request() throws -> GenerationRequest {
        let cleanPrompt = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanModel = model.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanPrompt.isEmpty else { throw ForgeError.missingPrompt }
        guard !cleanModel.isEmpty else { throw ForgeError.missingModel }

        var parameters = try JSONValue.object(from: advancedJSON)
        let protectedKeys: Set<String> = ["model", "prompt"]
        parameters = parameters.filter { !protectedKeys.contains($0.key) }

        let cleanNegative = negativePrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanNegative.isEmpty {
            parameters["negative_prompt"] = .string(cleanNegative)
        }
        if let dimensions = canvas.dimensions {
            parameters["width"] = .number(Double(dimensions.width))
            parameters["height"] = .number(Double(dimensions.height))
        }
        if usesSeed {
            guard let numericSeed = Int(seed.trimmingCharacters(in: .whitespacesAndNewlines)) else {
                throw ForgeError.invalidSeed
            }
            parameters["seed"] = .number(Double(numericSeed))
        }

        return GenerationRequest(
            model: cleanModel,
            prompt: cleanPrompt,
            negativePrompt: cleanNegative.isEmpty ? nil : cleanNegative,
            parameters: parameters
        )
    }
}

struct GenerationRequest: Sendable {
    let model: String
    let prompt: String
    let negativePrompt: String?
    let parameters: [String: JSONValue]
}

enum GenerationStatus: String, Codable, Sendable {
    case queued
    case submitting
    case generating
    case saving
    case complete
    case failed
    case cancelled

    var title: String {
        switch self {
        case .queued: "Queued"
        case .submitting: "Lighting the forge"
        case .generating: "Forging"
        case .saving: "Cooling & saving"
        case .complete: "Complete"
        case .failed: "Failed"
        case .cancelled: "Cancelled"
        }
    }

    var symbol: String {
        switch self {
        case .queued: "clock.fill"
        case .submitting: "arrow.up.circle.fill"
        case .generating: "flame.fill"
        case .saving: "arrow.down.circle.fill"
        case .complete: "checkmark.circle.fill"
        case .failed: "exclamationmark.triangle.fill"
        case .cancelled: "xmark.circle.fill"
        }
    }

    var isActive: Bool {
        [.queued, .submitting, .generating, .saving].contains(self)
    }
}

struct GenerationRecord: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    let createdAt: Date
    let provider: String
    let model: String
    let prompt: String
    let negativePrompt: String?
    let parameters: [String: JSONValue]
    var status: GenerationStatus
    var remotePredictionID: String?
    var remoteStatus: String?
    var localPaths: [String]
    var errorMessage: String?

    init(request: GenerationRequest, provider: String) {
        id = UUID()
        createdAt = Date()
        self.provider = provider
        model = request.model
        prompt = request.prompt
        negativePrompt = request.negativePrompt
        parameters = request.parameters
        status = .queued
        localPaths = []
    }

    var primaryPath: String? { localPaths.first }
}

enum PredictionPhase: Sendable, Equatable {
    case processing(String)
    case completed([String])
    case failed(String)
}

struct DownloadedOutput: Sendable {
    let data: Data
    let fileExtension: String
}

enum ForgeError: LocalizedError, Equatable {
    case missingPrompt
    case missingModel
    case missingAPIKey
    case invalidSeed
    case invalidAdvancedJSON
    case advancedJSONMustBeObject
    case invalidBaseURL
    case invalidPredictionPath
    case invalidResponse
    case missingPredictionID
    case missingOutputs
    case requestFailed(status: Int, message: String)
    case predictionFailed(String)
    case timedOut
    case invalidOutputURL
    case keychain(OSStatus)

    var errorDescription: String? {
        switch self {
        case .missingPrompt: "Write a prompt before starting the forge."
        case .missingModel: "Enter an Atlas Cloud model ID."
        case .missingAPIKey: "Add your Atlas Cloud API key in Connections."
        case .invalidSeed: "The seed must be a whole number."
        case .invalidAdvancedJSON: "Advanced parameters contain invalid JSON."
        case .advancedJSONMustBeObject: "Advanced parameters must be a JSON object."
        case .invalidBaseURL: "The provider base URL is invalid."
        case .invalidPredictionPath: "The prediction path must contain {id}."
        case .invalidResponse: "The provider returned an unreadable response."
        case .missingPredictionID: "The provider did not return a prediction ID."
        case .missingOutputs: "The generation completed without an image output."
        case .requestFailed(let status, let message): "Provider error \(status): \(message)"
        case .predictionFailed(let message): "Generation failed: \(message)"
        case .timedOut: "The generation timed out after ten minutes."
        case .invalidOutputURL: "The provider returned an invalid image URL."
        case .keychain(let status): "Keychain error (\(status))."
        }
    }
}
