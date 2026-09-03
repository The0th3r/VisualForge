import Foundation

struct PresetChoice: Identifiable, Equatable, Hashable, Sendable {
    let value: String
    let title: String
    let detail: String

    var id: String { value }
}

struct ImageSizeOption: Identifiable, Equatable, Hashable, Sendable {
    let width: Int
    let height: Int

    var id: String { apiValue }
    var apiValue: String { "\(width)*\(height)" }
    var dimensionsLabel: String { "\(width) × \(height)" }
    var megapixelsLabel: String {
        String(format: "%.2f MP", Double(width * height) / 1_000_000)
    }
    var billingTier: String { width * height <= 2_360_000 ? "1.5K tier" : "2K tier" }
    var orientation: String {
        if width == height { return "Square" }
        return width > height ? "Landscape" : "Portrait"
    }
}

struct ReferenceImageCapability: Equatable, Sendable {
    let editModelID: String
    let minimumCount: Int
    let maximumCount: Int
    let supportedFormats: String
    let additionalImagePrice: String
    let backgroundOptions: [PresetChoice]
    let defaultBackground: String
}

struct ImageModelCapabilities: Equatable, Sendable {
    let promptRecommendedWordLimit: Int?
    let sizeOptions: [ImageSizeOption]
    let defaultSize: String?
    let outputFormats: [PresetChoice]
    let defaultOutputFormat: String?
    let thinkingOptions: [PresetChoice]
    let defaultThinking: String?
    let promptOptimizationModes: [PresetChoice]
    let defaultPromptOptimizationMode: String?
    let supportsBase64Output: Bool
    let supportsNegativePrompt: Bool
    let supportsSeed: Bool
    let referenceImages: ReferenceImageCapability?

    var managedParameterKeys: Set<String> {
        var keys: Set<String> = []
        if !sizeOptions.isEmpty { keys.insert("size") }
        if !outputFormats.isEmpty { keys.insert("output_format") }
        if !thinkingOptions.isEmpty { keys.insert("thinking") }
        if !promptOptimizationModes.isEmpty { keys.insert("prompt_optimization_mode") }
        if supportsBase64Output { keys.insert("enable_base64_output") }
        if supportsNegativePrompt { keys.insert("negative_prompt") }
        if supportsSeed { keys.insert("seed") }
        if referenceImages != nil {
            keys.insert("images")
            keys.insert("background")
        }
        return keys
    }
}

struct ImageModelPreset: Identifiable, Equatable, Sendable {
    let id: String
    let displayName: String
    let maker: String
    let summary: String
    let outputCount: Int
    let capabilities: ImageModelCapabilities

    func modelID(referenceCount: Int) -> String {
        guard referenceCount > 0, let editModelID = capabilities.referenceImages?.editModelID else { return id }
        return editModelID
    }

    func matches(modelID: String) -> Bool {
        id == modelID || capabilities.referenceImages?.editModelID == modelID
    }

    static let seedreamV5Pro = ImageModelPreset(
        id: "bytedance/seedream-v5.0-pro/text-to-image",
        displayName: "Seedream v5.0 Pro",
        maker: "ByteDance",
        summary: "Flagship generation and editing model with strong prompt adherence, typography, and photorealistic detail.",
        outputCount: 1,
        capabilities: ImageModelCapabilities(
            promptRecommendedWordLimit: 600,
            sizeOptions: [
                .init(width: 2048, height: 2048),
                .init(width: 2304, height: 1728),
                .init(width: 1728, height: 2304),
                .init(width: 2720, height: 1530),
                .init(width: 1530, height: 2720),
                .init(width: 2496, height: 1664),
                .init(width: 1664, height: 2496),
                .init(width: 1024, height: 1024),
                .init(width: 1536, height: 1536),
                .init(width: 1776, height: 1328),
                .init(width: 1328, height: 1776),
                .init(width: 2048, height: 1152),
                .init(width: 1152, height: 2048)
            ],
            defaultSize: "2048*2048",
            outputFormats: [
                .init(value: "jpeg", title: "JPEG", detail: "Smaller files"),
                .init(value: "png", title: "PNG", detail: "Lossless output")
            ],
            defaultOutputFormat: "jpeg",
            thinkingOptions: [
                .init(value: "enabled", title: "Enabled", detail: "Deeper prompt optimization"),
                .init(value: "disabled", title: "Disabled", detail: "Faster generation")
            ],
            defaultThinking: "enabled",
            promptOptimizationModes: [
                .init(value: "standard", title: "Standard", detail: "Higher quality"),
                .init(value: "fast", title: "Fast", detail: "Lower latency")
            ],
            defaultPromptOptimizationMode: "standard",
            supportsBase64Output: true,
            supportsNegativePrompt: false,
            supportsSeed: false,
            referenceImages: ReferenceImageCapability(
                editModelID: "bytedance/seedream-v5.0-pro/edit",
                minimumCount: 1,
                maximumCount: 10,
                supportedFormats: "JPEG, PNG, WEBP, BMP, TIFF, GIF, HEIC, HEIF",
                additionalImagePrice: "$0.003 each",
                backgroundOptions: [
                    .init(value: "opaque", title: "Opaque", detail: "Standard image"),
                    .init(value: "transparent", title: "Transparent", detail: "PNG with alpha")
                ],
                defaultBackground: "opaque"
            )
        )
    )
}

enum ImageModelCatalog {
    static let customSelectionID = "__custom_model__"
    static let presets: [ImageModelPreset] = [.seedreamV5Pro]

    static func preset(id: String) -> ImageModelPreset? {
        presets.first { $0.matches(modelID: id) }
    }
}
