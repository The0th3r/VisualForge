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
    var ratio: String? = nil
    var sizeLabel: String { ratio ?? billingTier }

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

enum ReferenceImageBilling: Equatable, Sendable {
    case variable
    case perEdit(String)
    case firstIncluded(additional: String)
    case each(String)
}

struct ReferenceImageCapability: Equatable, Sendable {
    let editModelID: String
    let editSummary: String
    let payloadParameter: String
    let minimumCount: Int
    let maximumCount: Int
    let supportedFormats: String
    let billing: ReferenceImageBilling
    let promptReferenceHint: String?
    let displayIndexOffset: Int
    let aspectRatioOptions: [PresetChoice]?
    let defaultAspectRatio: String?
    let backgroundOptions: [PresetChoice]
    let defaultBackground: String?
    var supportsTextBackground = false
    var requiresAlphaReference = true
}

struct ImagePricingTier: Equatable, Hashable, Sendable {
    let resolution: String
    let quality: String
    let centsPerImage: Int

    var priceLabel: String {
        String(format: "$%.2f", Double(centsPerImage) / 100)
    }
}

struct ImageModelCapabilities: Equatable, Sendable {
    let promptRecommendedWordLimit: Int?
    let promptMaximumCharacters: Int?
    let imageCountOptions: [Int]
    let defaultImageCount: Int?
    let aspectRatioOptions: [PresetChoice]
    let defaultAspectRatio: String?
    let resolutionOptions: [PresetChoice]
    let defaultResolution: String?
    let qualityOptions: [PresetChoice]
    let defaultQuality: String?
    let pricingTiers: [ImagePricingTier]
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
        if !imageCountOptions.isEmpty { keys.insert("num_images") }
        if !aspectRatioOptions.isEmpty { keys.insert("aspect_ratio") }
        if !resolutionOptions.isEmpty { keys.insert("resolution") }
        if !qualityOptions.isEmpty { keys.insert("quality") }
        if !sizeOptions.isEmpty { keys.insert("size") }
        if !outputFormats.isEmpty { keys.insert("output_format") }
        if !thinkingOptions.isEmpty { keys.insert("thinking") }
        if !promptOptimizationModes.isEmpty { keys.insert("prompt_optimization_mode") }
        if supportsBase64Output { keys.insert("enable_base64_output") }
        if supportsNegativePrompt { keys.insert("negative_prompt") }
        // Seed controls own this key even when the model does not accept it.
        keys.insert("seed")
        if let referenceImages {
            keys.insert(referenceImages.payloadParameter)
            if referenceImages.defaultBackground != nil {
                keys.insert("background")
            }
        }
        return keys
    }

    func price(resolution: String, quality: String) -> ImagePricingTier? {
        pricingTiers.first { $0.resolution == resolution && $0.quality == quality }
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

    var resolutionSummary: String {
        if let summary = studio?.summary { return summary }
        if let largest = capabilities.sizeOptions.first, largest.ratio != nil {
            return "Up to " + largest.megapixelsLabel
        }
        if !capabilities.resolutionOptions.isEmpty {
            return capabilities.resolutionOptions.map(\.title).joined(separator: " / ")
        }
        let tiers = capabilities.sizeOptions.reduce(into: [String]()) { result, option in
            let label = option.billingTier.replacingOccurrences(of: " tier", with: "")
            if !result.contains(label) { result.append(label) }
        }
        return tiers.sorted().joined(separator: " / ")
    }

    static let seedreamV5Pro = ImageModelPreset(
        id: "bytedance/seedream-v5.0-pro/text-to-image",
        displayName: "Seedream v5.0 Pro",
        maker: "ByteDance",
        summary: "Flagship generation and editing model with strong prompt adherence, typography, and photorealistic detail.",
        outputCount: 1,
        capabilities: ImageModelCapabilities(
            promptRecommendedWordLimit: 600,
            promptMaximumCharacters: nil,
            imageCountOptions: [],
            defaultImageCount: nil,
            aspectRatioOptions: [],
            defaultAspectRatio: nil,
            resolutionOptions: [],
            defaultResolution: nil,
            qualityOptions: [],
            defaultQuality: nil,
            pricingTiers: [],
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
                editSummary: "Edit up to 10 references with precise natural-language instructions, deep thinking, and optional marked regions.",
                payloadParameter: "images",
                minimumCount: 1,
                maximumCount: 10,
                supportedFormats: "JPEG, PNG, WEBP, BMP, TIFF, GIF, HEIC, HEIF",
                billing: .firstIncluded(additional: "$0.003 each"),
                promptReferenceHint: nil,
                displayIndexOffset: 1,
                aspectRatioOptions: nil,
                defaultAspectRatio: nil,
                backgroundOptions: [
                    .init(value: "opaque", title: "Opaque", detail: "Standard image"),
                    .init(value: "transparent", title: "Transparent", detail: "PNG with alpha")
                ],
                defaultBackground: "opaque"
            )
        )
    )

    static let seedreamV55 = ImageModelPreset(
        id: "bytedance/seedream-v5.5/text-to-image",
        displayName: "Seedream 5.5",
        maker: "ByteDance",
        summary: "Generate a single image with fine text, wide canvases and optional transparency.",
        outputCount: 1,
        capabilities: ImageModelCapabilities(
            promptRecommendedWordLimit: 600, promptMaximumCharacters: nil,
            imageCountOptions: [], defaultImageCount: nil,
            aspectRatioOptions: [], defaultAspectRatio: nil,
            resolutionOptions: [], defaultResolution: nil,
            qualityOptions: [], defaultQuality: nil, pricingTiers: [],
            sizeOptions: [
                .init(width: 2880, height: 2880, ratio: "1:1"),
                .init(width: 3264, height: 2448, ratio: "4:3"),
                .init(width: 2448, height: 3264, ratio: "3:4"),
                .init(width: 3840, height: 2160, ratio: "16:9"),
                .init(width: 2160, height: 3840, ratio: "9:16"),
                .init(width: 3504, height: 2336, ratio: "3:2"),
                .init(width: 2336, height: 3504, ratio: "2:3"),
                .init(width: 4368, height: 1872, ratio: "21:9"),
                .init(width: 2048, height: 2048, ratio: "1:1"),
                .init(width: 2368, height: 1776, ratio: "4:3"),
                .init(width: 1776, height: 2368, ratio: "3:4"),
                .init(width: 2816, height: 1584, ratio: "16:9"),
                .init(width: 1584, height: 2816, ratio: "9:16"),
                .init(width: 2496, height: 1664, ratio: "3:2"),
                .init(width: 1664, height: 2496, ratio: "2:3"),
                .init(width: 3136, height: 1344, ratio: "21:9"),
                .init(width: 1536, height: 1536, ratio: "1:1"),
                .init(width: 1792, height: 1344, ratio: "4:3"),
                .init(width: 1344, height: 1792, ratio: "3:4"),
                .init(width: 2048, height: 1152, ratio: "16:9"),
                .init(width: 1152, height: 2048, ratio: "9:16"),
                .init(width: 1872, height: 1248, ratio: "3:2"),
                .init(width: 1248, height: 1872, ratio: "2:3"),
                .init(width: 2352, height: 1008, ratio: "21:9"),
                .init(width: 1024, height: 1024, ratio: "1:1"),
                .init(width: 1152, height: 864, ratio: "4:3"),
                .init(width: 864, height: 1152, ratio: "3:4"),
                .init(width: 1424, height: 800, ratio: "16:9"),
                .init(width: 800, height: 1424, ratio: "9:16"),
                .init(width: 1248, height: 832, ratio: "3:2"),
                .init(width: 832, height: 1248, ratio: "2:3"),
                .init(width: 1568, height: 672, ratio: "21:9")
            ],
            defaultSize: "2048*2048",
            outputFormats: [
                .init(value: "png", title: "PNG", detail: "Supports transparency"),
                .init(value: "jpeg", title: "JPEG", detail: "Always opaque")
            ],
            defaultOutputFormat: "png",
            thinkingOptions: [], defaultThinking: nil,
            promptOptimizationModes: [], defaultPromptOptimizationMode: nil,
            supportsBase64Output: true, supportsNegativePrompt: false, supportsSeed: false,
            referenceImages: ReferenceImageCapability(
                editModelID: "bytedance/seedream-v5.5/edit",
                editSummary: "Edit up to 10 references. Choose a matching output ratio to preserve the original framing.",
                payloadParameter: "reference_images", minimumCount: 1, maximumCount: 10,
                supportedFormats: "JPEG, PNG, WEBP, BMP, TIFF, GIF, HEIC, HEIF · 30 MB each",
                billing: .perEdit("$0.0301"), promptReferenceHint: "Draw marks on a reference to indicate where to edit.",
                displayIndexOffset: 1, aspectRatioOptions: nil, defaultAspectRatio: nil,
                backgroundOptions: [
                    .init(value: "auto", title: "Auto", detail: "Model chooses"),
                    .init(value: "transparent", title: "Transparent", detail: "PNG with alpha"),
                    .init(value: "opaque", title: "Opaque", detail: "Solid background")
                ],
                defaultBackground: "auto", supportsTextBackground: true, requiresAlphaReference: false
            )
        )
    )

    private static let grokAspectRatios: [PresetChoice] = [
        .init(value: "1:1", title: "1:1", detail: "Square"),
        .init(value: "3:4", title: "3:4", detail: "Portrait"),
        .init(value: "4:3", title: "4:3", detail: "Landscape"),
        .init(value: "9:16", title: "9:16", detail: "Portrait"),
        .init(value: "16:9", title: "16:9", detail: "Landscape"),
        .init(value: "2:3", title: "2:3", detail: "Portrait"),
        .init(value: "3:2", title: "3:2", detail: "Landscape"),
        .init(value: "9:19.5", title: "9:19.5", detail: "Tall mobile"),
        .init(value: "19.5:9", title: "19.5:9", detail: "Wide mobile"),
        .init(value: "9:20", title: "9:20", detail: "Tall mobile"),
        .init(value: "20:9", title: "20:9", detail: "Wide mobile"),
        .init(value: "1:2", title: "1:2", detail: "Tall portrait"),
        .init(value: "2:1", title: "2:1", detail: "Wide landscape")
    ]

    static let grokImagineImage2 = ImageModelPreset(
        id: "xai/grok-imagine-image-2.0/text-to-image",
        displayName: "Grok Imagine Image 2.0",
        maker: "xAI",
        summary: "Polished text-to-image generation with selectable output count, 13 documented aspect ratios, 1K or 2K resolution, and low or medium quality.",
        outputCount: 1,
        capabilities: ImageModelCapabilities(
            promptRecommendedWordLimit: nil,
            promptMaximumCharacters: 8_000,
            imageCountOptions: [1, 2, 3, 4],
            defaultImageCount: 1,
            aspectRatioOptions: grokAspectRatios,
            defaultAspectRatio: "1:1",
            resolutionOptions: [
                .init(value: "1k", title: "1K", detail: "1024 × 1024 at 1:1"),
                .init(value: "2k", title: "2K", detail: "2048 × 2048 at 1:1")
            ],
            defaultResolution: "1k",
            qualityOptions: [
                .init(value: "low", title: "Low", detail: "~10s at 1K · roughly 8× faster"),
                .init(value: "medium", title: "Medium", detail: "Best output · ~84s at 1K")
            ],
            defaultQuality: "medium",
            pricingTiers: [
                .init(resolution: "1k", quality: "low", centsPerImage: 4),
                .init(resolution: "2k", quality: "low", centsPerImage: 6),
                .init(resolution: "1k", quality: "medium", centsPerImage: 6),
                .init(resolution: "2k", quality: "medium", centsPerImage: 8)
            ],
            sizeOptions: [],
            defaultSize: nil,
            outputFormats: [],
            defaultOutputFormat: nil,
            thinkingOptions: [],
            defaultThinking: nil,
            promptOptimizationModes: [],
            defaultPromptOptimizationMode: nil,
            supportsBase64Output: true,
            supportsNegativePrompt: false,
            supportsSeed: false,
            referenceImages: ReferenceImageCapability(
                editModelID: "xai/grok-imagine-image-2.0/edit",
                editSummary: "Edit up to three reference images with natural-language instructions at 1K or 2K resolution and low or medium quality.",
                payloadParameter: "image_urls",
                minimumCount: 1,
                maximumCount: 3,
                supportedFormats: "public URLs or local JPEG, PNG, WEBP, BMP, TIFF, GIF, HEIC, HEIF",
                billing: .each("$0.01"),
                promptReferenceHint: "For multiple inputs, cite the numbered images as <IMAGE_0>, <IMAGE_1>, and <IMAGE_2>.",
                displayIndexOffset: 0,
                aspectRatioOptions: [
                    .init(value: "auto", title: "Auto", detail: "Follow the first input")
                ] + grokAspectRatios,
                defaultAspectRatio: "auto",
                backgroundOptions: [],
                defaultBackground: nil
            )
        )
    )
}

enum ImageModelCatalog {
    static let customSelectionID = "__custom_model__"
    static let presets: [ImageModelPreset] = [.seedreamV55, .seedreamV5Pro, .grokImagineImage2] + StudioModel.allCases.map(\.preset)

    static func preset(id: String) -> ImageModelPreset? {
        presets.first { $0.matches(modelID: id) }
    }
}
