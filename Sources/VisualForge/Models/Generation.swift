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
    var model = ImageModelPreset.seedreamV5Pro.id
    var selectedPresetID = ImageModelPreset.seedreamV5Pro.id
    var canvas: CanvasPreset = .modelDefault
    var usesSeed = false
    var seed = String(Int.random(in: 1...999_999_999))
    var imageCount = ImageModelPreset.seedreamV5Pro.capabilities.defaultImageCount ?? 1
    var aspectRatio = ImageModelPreset.seedreamV5Pro.capabilities.defaultAspectRatio ?? ""
    var resolution = ImageModelPreset.seedreamV5Pro.capabilities.defaultResolution ?? ""
    var quality = ImageModelPreset.seedreamV5Pro.capabilities.defaultQuality ?? ""
    var size = ImageModelPreset.seedreamV5Pro.capabilities.defaultSize ?? ""
    var outputFormat = ImageModelPreset.seedreamV5Pro.capabilities.defaultOutputFormat ?? ""
    var thinking = ImageModelPreset.seedreamV5Pro.capabilities.defaultThinking ?? ""
    var promptOptimizationMode = ImageModelPreset.seedreamV5Pro.capabilities.defaultPromptOptimizationMode ?? ""
    var enableBase64Output = false
    var referenceImages: [ReferenceImage] = []
    var background = ImageModelPreset.seedreamV5Pro.capabilities.referenceImages?.defaultBackground ?? "opaque"
    var advancedJSON = "{}"

    var selectedPreset: ImageModelPreset? {
        ImageModelCatalog.preset(id: selectedPresetID)
    }

    var routedModelID: String {
        selectedPreset?.modelID(referenceCount: referenceImages.count) ?? model
    }

    var isEditing: Bool {
        guard let editModelID = selectedPreset?.capabilities.referenceImages?.editModelID else { return false }
        return !referenceImages.isEmpty && routedModelID == editModelID
    }

    var routedAspectRatioOptions: [PresetChoice] {
        guard let preset = selectedPreset else { return [] }
        if isEditing, let editOptions = preset.capabilities.referenceImages?.aspectRatioOptions {
            return editOptions
        }
        return preset.capabilities.aspectRatioOptions
    }

    var routedDefaultAspectRatio: String? {
        guard let preset = selectedPreset else { return nil }
        if isEditing, let editDefault = preset.capabilities.referenceImages?.defaultAspectRatio {
            return editDefault
        }
        return preset.capabilities.defaultAspectRatio
    }

    mutating func resetAspectRatioForCurrentRoute() {
        if let routedDefaultAspectRatio {
            aspectRatio = routedDefaultAspectRatio
        }
    }

    mutating func selectPreset(_ id: String) {
        guard let preset = ImageModelCatalog.preset(id: id) else {
            selectedPresetID = id
            return
        }
        selectedPresetID = preset.id
        model = preset.id
        imageCount = preset.capabilities.defaultImageCount ?? 1
        aspectRatio = preset.capabilities.defaultAspectRatio ?? ""
        resolution = preset.capabilities.defaultResolution ?? ""
        quality = preset.capabilities.defaultQuality ?? ""
        size = preset.capabilities.defaultSize ?? ""
        outputFormat = preset.capabilities.defaultOutputFormat ?? ""
        thinking = preset.capabilities.defaultThinking ?? ""
        promptOptimizationMode = preset.capabilities.defaultPromptOptimizationMode ?? ""
        enableBase64Output = false
        background = preset.capabilities.referenceImages?.defaultBackground ?? "opaque"
        if let referenceCapability = preset.capabilities.referenceImages {
            if referenceImages.count > referenceCapability.maximumCount {
                referenceImages = Array(referenceImages.prefix(referenceCapability.maximumCount))
            }
            if !referenceImages.isEmpty {
                resetAspectRatioForCurrentRoute()
            }
        } else {
            referenceImages.removeAll()
        }
    }

    func request() throws -> GenerationRequest {
        let cleanPrompt = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanModel = routedModelID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanPrompt.isEmpty else { throw ForgeError.missingPrompt }
        guard !cleanModel.isEmpty else { throw ForgeError.missingModel }
        if let maximum = selectedPreset?.capabilities.promptMaximumCharacters,
           cleanPrompt.count > maximum {
            throw ForgeError.promptTooLong(maximum: maximum)
        }

        var parameters = try JSONValue.object(from: advancedJSON)
        var protectedKeys: Set<String> = ["model", "prompt"]
        protectedKeys.formUnion(selectedPreset?.capabilities.managedParameterKeys ?? [])
        parameters = parameters.filter { !protectedKeys.contains($0.key) }

        var cleanNegative: String?
        if let preset = selectedPreset {
            let capabilities = preset.capabilities
            if let defaultImageCount = capabilities.defaultImageCount {
                let selectedCount = capabilities.imageCountOptions.contains(imageCount)
                    ? imageCount
                    : defaultImageCount
                parameters["num_images"] = .number(Double(selectedCount))
            }
            if let defaultAspectRatio = routedDefaultAspectRatio {
                let selectedRatio = routedAspectRatioOptions.contains { $0.value == aspectRatio }
                    ? aspectRatio
                    : defaultAspectRatio
                parameters["aspect_ratio"] = .string(selectedRatio)
            }
            if let defaultResolution = capabilities.defaultResolution {
                let selectedResolution = capabilities.resolutionOptions.contains { $0.value == resolution }
                    ? resolution
                    : defaultResolution
                parameters["resolution"] = .string(selectedResolution)
            }
            if let defaultQuality = capabilities.defaultQuality {
                let selectedQuality = capabilities.qualityOptions.contains { $0.value == quality }
                    ? quality
                    : defaultQuality
                parameters["quality"] = .string(selectedQuality)
            }
            if let defaultSize = capabilities.defaultSize {
                let selectedSize = capabilities.sizeOptions.contains { $0.apiValue == size } ? size : defaultSize
                parameters["size"] = .string(selectedSize)
            }
            if let defaultFormat = capabilities.defaultOutputFormat {
                let selectedFormat = capabilities.outputFormats.contains { $0.value == outputFormat }
                    ? outputFormat
                    : defaultFormat
                parameters["output_format"] = .string(selectedFormat)
            }
            if let defaultThinking = capabilities.defaultThinking {
                let selectedThinking = capabilities.thinkingOptions.contains { $0.value == thinking }
                    ? thinking
                    : defaultThinking
                parameters["thinking"] = .string(selectedThinking)
            }
            if let defaultMode = capabilities.defaultPromptOptimizationMode {
                let selectedMode = capabilities.promptOptimizationModes.contains { $0.value == promptOptimizationMode }
                    ? promptOptimizationMode
                    : defaultMode
                parameters["prompt_optimization_mode"] = .string(selectedMode)
            }
            if capabilities.supportsBase64Output {
                parameters["enable_base64_output"] = .bool(enableBase64Output)
            }
            if let imageCapability = capabilities.referenceImages, !referenceImages.isEmpty {
                guard referenceImages.count <= imageCapability.maximumCount else {
                    throw ForgeError.tooManyReferenceImages(maximum: imageCapability.maximumCount)
                }
                if let defaultBackground = imageCapability.defaultBackground {
                    let selectedBackground = imageCapability.backgroundOptions.contains { $0.value == background }
                        ? background
                        : defaultBackground
                    if selectedBackground == "transparent" {
                        guard outputFormat == "png" else { throw ForgeError.transparentBackgroundRequiresPNGOutput }
                        guard referenceImages.count == 1, referenceImages[0].canBeTransparentPNGReference else {
                            throw ForgeError.transparentBackgroundRequiresSinglePNG
                        }
                    }
                    parameters["background"] = .string(selectedBackground)
                }
            }
            if capabilities.supportsNegativePrompt {
                let negative = negativePrompt.trimmingCharacters(in: .whitespacesAndNewlines)
                cleanNegative = negative.isEmpty ? nil : negative
                if let cleanNegative {
                    parameters["negative_prompt"] = .string(cleanNegative)
                }
            }
            if capabilities.supportsSeed, usesSeed {
                guard let numericSeed = Int(seed.trimmingCharacters(in: .whitespacesAndNewlines)) else {
                    throw ForgeError.invalidSeed
                }
                parameters["seed"] = .number(Double(numericSeed))
            }
        } else {
            let negative = negativePrompt.trimmingCharacters(in: .whitespacesAndNewlines)
            cleanNegative = negative.isEmpty ? nil : negative
            if let cleanNegative {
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
        }

        return GenerationRequest(
            model: cleanModel,
            prompt: cleanPrompt,
            negativePrompt: cleanNegative,
            parameters: parameters,
            referenceImages: selectedPreset?.capabilities.referenceImages == nil ? [] : referenceImages,
            referenceImageParameter: selectedPreset?.capabilities.referenceImages?.payloadParameter
        )
    }
}

struct GenerationRequest: Sendable {
    let model: String
    let prompt: String
    let negativePrompt: String?
    let parameters: [String: JSONValue]
    let referenceImages: [ReferenceImage]
    let referenceImageParameter: String?

    var preferredOutputFileExtension: String? {
        guard case .string(let value) = parameters["output_format"] else { return nil }
        switch value.lowercased() {
        case "jpeg", "jpg": return "jpg"
        case "png": return "png"
        default: return nil
        }
    }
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
    let referenceImages: [ReferenceImage]?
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
        referenceImages = request.referenceImages.isEmpty ? nil : request.referenceImages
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
    case promptTooLong(maximum: Int)
    case missingModel
    case missingAPIKey
    case invalidSeed
    case invalidReferenceImageURL
    case referenceImageUnavailable
    case unsupportedReferenceImage(String)
    case unreadableReferenceImage(String)
    case tooManyReferenceImages(maximum: Int)
    case transparentBackgroundRequiresPNGOutput
    case transparentBackgroundRequiresSinglePNG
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
    case markupRenderingFailed
    case keychain(OSStatus)

    var errorDescription: String? {
        switch self {
        case .missingPrompt: "Write a prompt before starting the forge."
        case .promptTooLong(let maximum): "This model accepts prompts up to \(maximum) characters."
        case .missingModel: "Enter an Atlas Cloud model ID."
        case .missingAPIKey: "Add your Atlas Cloud API key in Connections."
        case .invalidSeed: "The seed must be a whole number."
        case .invalidReferenceImageURL: "Enter a valid HTTP or HTTPS image URL."
        case .referenceImageUnavailable: "This reference image is no longer in the current draft."
        case .unsupportedReferenceImage(let name): "\(name) is not a supported reference-image format."
        case .unreadableReferenceImage(let name): "Visual Forge could not read the reference image \(name)."
        case .tooManyReferenceImages(let maximum): "This model accepts at most \(maximum) reference images."
        case .transparentBackgroundRequiresPNGOutput: "Transparent background requires PNG output."
        case .transparentBackgroundRequiresSinglePNG: "Transparent background requires exactly one PNG reference image with an alpha channel."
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
        case .markupRenderingFailed: "Visual Forge could not render the marked reference image."
        case .keychain(let status): "Keychain error (\(status))."
        }
    }
}
