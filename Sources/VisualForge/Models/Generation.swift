import Foundation

enum AppSection: String, CaseIterable, Identifiable {
    case create
    case chat
    case characters
    case library
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .create: "Forge"
        case .chat: "Chat"
        case .characters: "Characters"
        case .library: "Library"
        case .settings: "Connections"
        }
    }

    var symbol: String {
        switch self {
        case .create: "flame.fill"
        case .chat: "bubble.left.and.bubble.right.fill"
        case .characters: "person.crop.rectangle.stack.fill"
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

enum SeedMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case providerDefault
    case random
    case fixed

    var id: String { rawValue }
    var title: String {
        switch self {
        case .providerDefault: "Model default"
        case .random: "Random"
        case .fixed: "Fixed"
        }
    }
}

enum GenerationSeed {
    // JSONValue represents numbers as Double. Reject values that lose integer precision.
    static let maximum = 9_007_199_254_740_991

    static func random() -> Int { Int.random(in: 0...2_147_483_647) }

    static func parse(_ text: String) -> Int? {
        guard let value = Int(text.trimmingCharacters(in: .whitespacesAndNewlines)),
              (0...maximum).contains(value) else { return nil }
        return value
    }

    static func value(from json: JSONValue?) -> Int? {
        switch json {
        case .number(let value):
            guard value.isFinite, value >= 0, value <= Double(maximum),
                  let integer = Int(exactly: value) else { return nil }
            return integer
        case .string(let value): return parse(value)
        default: return nil
        }
    }
}

struct GenerationDraft: Equatable {
    var studioOptions = StudioOptions()
    var layer: EditLayer?
    var activeLayer: EditLayer? {
        guard let layer, layer.sourceID == referenceImages.first?.id,
              selectedPreset?.studio?.layerKeys().contains(layer.key) == true else { return nil }
        return layer
    }
    var prompt = ""
    var negativePrompt = ""
    var model = ImageModelPreset.seedreamV5Pro.id
    var selectedPresetID = ImageModelPreset.seedreamV5Pro.id
    var canvas: CanvasPreset = .modelDefault
    var seedMode: SeedMode = .providerDefault
    var seed = String(GenerationSeed.random())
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

    var supportsSeedControl: Bool {
        let knownPreset = selectedPreset ?? ImageModelCatalog.preset(
            id: routedModelID.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        return knownPreset?.capabilities.supportsSeed ?? true
    }

    var seedValidationMessage: String? {
        guard supportsSeedControl, seedMode == .fixed,
              GenerationSeed.parse(seed) == nil else { return nil }
        return ForgeError.invalidSeed.localizedDescription
    }

    mutating func restoreSeed(from record: GenerationRecord) {
        seedMode = .providerDefault
        if supportsSeedControl, let value = record.reusableSeed {
            seedMode = .fixed
            seed = String(value)
        }
    }

    var isEditing: Bool {
        guard let editModelID = selectedPreset?.capabilities.referenceImages?.editModelID else { return false }
        return !referenceImages.isEmpty && routedModelID == editModelID
    }

    var canUseTransparentBackground: Bool {
        guard let capability = selectedPreset?.capabilities.referenceImages else { return false }
        return !capability.requiresAlphaReference
            || (referenceImages.count == 1 && referenceImages[0].canBeTransparentPNGReference)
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

    var outputCount: Int {
        guard let preset = selectedPreset else { return 1 }
        if preset.capabilities.imageCountOptions.contains(imageCount) {
            return imageCount
        }
        return preset.capabilities.defaultImageCount ?? preset.outputCount
    }

    mutating func setOutputFormat(_ value: String) {
        outputFormat = value
        if value != "png", background == "transparent" {
            background = "opaque"
        }
    }

    mutating func setBackground(_ value: String) {
        if value == "transparent" {
            guard canUseTransparentBackground else { return }
            outputFormat = "png"
        }
        background = value
    }

    mutating func selectPreset(_ id: String) {
        if id != selectedPresetID {
            studioOptions = StudioOptions()
            layer = nil
        }
        guard let preset = ImageModelCatalog.preset(id: id) else {
            selectedPresetID = id
            return
        }
        selectedPresetID = preset.id
        model = preset.id
        seedMode = preset.capabilities.supportsSeed ? .random : .providerDefault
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

    func request(randomSeed: () -> Int = GenerationSeed.random) throws -> GenerationRequest {
        let cleanPrompt = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanModel = routedModelID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanPrompt.isEmpty else { throw ForgeError.missingPrompt }
        guard !cleanModel.isEmpty else { throw ForgeError.missingModel }
        if let maximum = selectedPreset?.capabilities.promptMaximumCharacters,
           cleanPrompt.count > maximum {
            throw ForgeError.promptTooLong(maximum: maximum)
        }

        var parameters = try JSONValue.object(from: advancedJSON)
        var protectedKeys: Set<String> = ["model", "prompt", "seed"]
        protectedKeys.formUnion(selectedPreset?.capabilities.managedParameterKeys ?? [])
        if let studio = selectedPreset?.studio { protectedKeys.formUnion(studio.managed) }
        if selectedPreset == .seedreamV55 {
            protectedKeys.formUnion(["images", "image_urls", "thinking", "prompt_optimization_mode",
                                     "enable_sync_mode", "num_images", "negative_prompt"])
        }
        parameters = parameters.filter { !protectedKeys.contains($0.key) }

        var cleanNegative: String?
        if let preset = selectedPreset {
            let capabilities = preset.capabilities
            if let defaultImageCount = capabilities.defaultImageCount {
                let selectedCount = capabilities.imageCountOptions.contains(imageCount)
                    ? imageCount
                    : defaultImageCount
                parameters[preset.studio == nil ? "num_images" : "n"] = .number(Double(selectedCount))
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
            if let studio = preset.studio {
                parameters.merge(try studioOptions.parameters(studio, edit: isEditing)) { _, new in new }
            }
            if let imageCapability = capabilities.referenceImages,
               imageCapability.supportsTextBackground || !referenceImages.isEmpty {
                guard referenceImages.count <= imageCapability.maximumCount else {
                    throw ForgeError.tooManyReferenceImages(maximum: imageCapability.maximumCount)
                }
                if let defaultBackground = imageCapability.defaultBackground {
                    let selectedBackground = imageCapability.backgroundOptions.contains { $0.value == background }
                        ? background
                        : defaultBackground
                    if selectedBackground == "transparent" {
                        guard outputFormat == "png" else { throw ForgeError.transparentBackgroundRequiresPNGOutput }
                        guard canUseTransparentBackground else {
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
        }

        let effectiveSeedMode = supportsSeedControl ? seedMode : .providerDefault
        switch effectiveSeedMode {
        case .providerDefault: break
        case .random:
            // Resolve once per submission and keep that exact number in the saved recipe.
            let value = randomSeed()
            guard (0...GenerationSeed.maximum).contains(value) else { throw ForgeError.invalidSeed }
            parameters["seed"] = .number(Double(value))
        case .fixed:
            guard let value = GenerationSeed.parse(seed) else { throw ForgeError.invalidSeed }
            parameters["seed"] = .number(Double(value))
        }

        if selectedPreset?.studio == .wan, let value = GenerationSeed.value(from: parameters["seed"]), value > 2147483647 {
            throw ForgeError.invalidOption("Wan seeds must be between 0 and 2147483647.")
        }
        return GenerationRequest(
            model: cleanModel,
            prompt: cleanPrompt,
            negativePrompt: cleanNegative,
            parameters: parameters,
            referenceImages: selectedPreset?.capabilities.referenceImages == nil ? [] : referenceImages,
            referenceImageParameter: selectedPreset?.capabilities.referenceImages?.payloadParameter,
            seedMode: effectiveSeedMode, layer: activeLayer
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
    let seedMode: SeedMode
    var layer: EditLayer? = nil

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
    var conversationID: UUID?
    var chatSettings: ChatSettings?
    var characterID: UUID?
    var characterFolder: String?
    var characterName: String?
    var characterStep: CharacterStep?
    var spriteSheet: SpriteSheet?
    let id: UUID
    let createdAt: Date
    let provider: String
    let model: String
    let prompt: String
    let negativePrompt: String?
    let parameters: [String: JSONValue]
    let referenceImages: [ReferenceImage]?
    let seedMode: SeedMode?
    var layer: EditLayer?
    var reportedSeed: Int?
    var outputSeeds: [Int?]?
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
        seedMode = request.seedMode
        layer = request.layer
        status = .queued
        localPaths = []
    }

    var primaryPath: String? { localPaths.first }

    var requestedSeed: Int? { GenerationSeed.value(from: parameters["seed"]) }

    // Reusing a recipe targets the first displayed image, including provider-reported seeds.
    var reusableSeed: Int? { outputSeeds?.first.flatMap { $0 } ?? reportedSeed ?? requestedSeed }
}

enum PredictionPhase: Sendable, Equatable {
    case processing(String)
    case completed([String], seed: Int? = nil, outputSeeds: [Int?] = [])
    case failed(String)
}

struct DownloadedOutput: Sendable {
    let data: Data
    let fileExtension: String
}

enum ForgeError: LocalizedError, Equatable {
    case invalidOption(String)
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
        case .invalidOption(let message): message
        case .promptTooLong(let maximum): "This model accepts prompts up to \(maximum) characters."
        case .missingModel: "Enter an Atlas Cloud model ID."
        case .missingAPIKey: "Add your Atlas Cloud API key in Connections."
        case .invalidSeed: "Enter a whole number from 0 to 9007199254740991, within your model's supported seed range."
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

// Keep generated prompts, reference files and approval state out of the saved settings.
struct ModelSettings: Codable, Equatable, Sendable {
    let studioOptions: StudioOptions
    let negativePrompt: String
    let seedMode: SeedMode
    let seed: String
    let imageCount: Int
    let aspectRatio: String
    let resolution: String
    let quality: String
    let size: String
    let outputFormat: String
    let thinking: String
    let promptOptimizationMode: String
    let enableBase64Output: Bool
    let background: String
    let advancedJSON: String

    init(_ draft: GenerationDraft) {
        studioOptions = draft.studioOptions
        negativePrompt = draft.negativePrompt
        seedMode = draft.seedMode
        seed = draft.seed
        imageCount = draft.imageCount
        aspectRatio = draft.aspectRatio
        resolution = draft.resolution
        quality = draft.quality
        size = draft.size
        outputFormat = draft.outputFormat
        thinking = draft.thinking
        promptOptimizationMode = draft.promptOptimizationMode
        enableBase64Output = draft.enableBase64Output
        background = draft.background
        advancedJSON = draft.advancedJSON
    }

    func apply(to draft: inout GenerationDraft) {
        draft.studioOptions = studioOptions
        draft.negativePrompt = negativePrompt
        draft.seedMode = seedMode
        draft.seed = seed
        draft.imageCount = imageCount
        draft.aspectRatio = aspectRatio
        draft.resolution = resolution
        draft.quality = quality
        draft.size = size
        draft.outputFormat = outputFormat
        draft.thinking = thinking
        draft.promptOptimizationMode = promptOptimizationMode
        draft.enableBase64Output = enableBase64Output
        draft.background = background
        draft.advancedJSON = advancedJSON
    }
}
