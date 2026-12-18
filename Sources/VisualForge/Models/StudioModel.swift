import Foundation

struct UpscaleOptions {
    static let model = "topazlabs/standard-v2/image-upscale"
    var factor = 2.0
    var subject = "all"
    var adjustments: [String: Double] = [:]
    var face = false
    var strength = 0.8
    var creativity = 0.0
    var format = "png"

    func request(path: String) -> GenerationRequest {
        var parameters: [String: JSONValue] = [
            "upscale_factor": .number(factor), "subject_detection": .string(subject),
            "face_enhancement": .bool(face), "output_format": .string(format)
        ]
        if face {
            parameters["face_enhancement_strength"] = .number(strength)
            parameters["face_enhancement_creativity"] = .number(creativity)
        }
        for (key, value) in adjustments { parameters[key] = .number(value) }
        let source = ReferenceImage(localURL: URL(fileURLWithPath: path))
        return GenerationRequest(model: Self.model, prompt: "Topaz \(factor)× · \(source.displayName)",
            negativePrompt: nil, parameters: parameters, referenceImages: [source],
            referenceImageParameter: "image", seedMode: .providerDefault)
    }
}

extension ImageModelPreset {
    var studio: StudioModel? { StudioModel(rawValue: id) }
}

enum StudioModel: String, CaseIterable {
    case wan = "alibaba/wan-2.7/text-to-image"
    case turbo = "z-image/turbo"
    case nano = "google/nano-banana-3/text-to-image"
    case flare = "openai/gpt-image-2.6-flare/text-to-image"
    case sunburst = "openai/gpt-image-2.6-sunburst/text-to-image"

    var isGPTImage26: Bool { self == .flare || self == .sunburst }

    var summary: String {
        switch self {
        case .wan: "1K / 2K"
        case .turbo: "512–2048 px"
        case .nano: "1K–8K"
        case .flare, .sunburst: "Up to 4K"
        }
    }

    var preset: ImageModelPreset {
        let info: (String, String, String, Int)
        switch self {
        case .wan: info = ("Wan 2.7", "Alibaba", "Seeded generation and editing. The first image is the primary subject.", 9)
        case .turbo: info = ("Z-Image Turbo", "Z-Image", "Fast seeded drafts with optional prompt rewriting.", 0)
        case .nano: info = ("Nano Banana 3", "Google", "1K and 2K are native. 4K and 8K are upscaled.", 14)
        case .flare, .sunburst: info = (self == .flare ? "GPT Image 2.6 Flare" : "GPT Image 2.6 Sunburst", "OpenAI", "Control rendering quality and planning separately. Higher quality costs more.", 16)
        }
        let count = self == .wan ? 4 : isGPTImage26 ? 10 : 1
        let references = info.3 == 0 ? nil : ReferenceImageCapability(
            editModelID: String(rawValue.dropLast("text-to-image".count)) + (self == .wan ? "image-edit" : "edit"),
            editSummary: info.2, payloadParameter: self == .nano ? "reference_images" : "images",
            minimumCount: 1, maximumCount: info.3,
            supportedFormats: self == .nano ? "PNG, JPEG, WebP, HEIC, HEIF · 7 MB each" : "Local images or public URLs",
            billing: self == .wan ? .perEdit("$0.03") : .variable,
            promptReferenceHint: self == .wan ? nil : "Use the pencil on the first image to draw an edit mask.",
            displayIndexOffset: 1, aspectRatioOptions: nil, defaultAspectRatio: nil,
            backgroundOptions: [], defaultBackground: nil)
        return ImageModelPreset(id: rawValue, displayName: info.0, maker: info.1, summary: info.2, outputCount: 1,
            capabilities: ImageModelCapabilities(
                promptRecommendedWordLimit: nil, promptMaximumCharacters: self == .wan ? 5000 : isGPTImage26 ? 32000 : nil,
                imageCountOptions: count > 1 ? Array(1...count) : [], defaultImageCount: count > 1 ? 1 : nil,
                aspectRatioOptions: [], defaultAspectRatio: nil, resolutionOptions: [], defaultResolution: nil,
                qualityOptions: [], defaultQuality: nil, pricingTiers: [], sizeOptions: [], defaultSize: nil,
                outputFormats: [], defaultOutputFormat: nil, thinkingOptions: [], defaultThinking: nil,
                promptOptimizationModes: [], defaultPromptOptimizationMode: nil,
                supportsBase64Output: !isGPTImage26, supportsNegativePrompt: false,
                supportsSeed: self == .wan || self == .turbo, referenceImages: references))
    }

    struct Field: Identifiable {
        let id: String
        let title: String
        let choices: [String]
        init(_ key: String, _ label: String, _ values: String) {
            id = key
            title = label
            choices = values.components(separatedBy: " ")
        }
    }

    func fields(edit: Bool) -> [Field] {
        let background = Field("background", "Background", "auto transparent opaque")
        switch self {
        case .wan: return [.init("size", "Resolution", "2K 1K")]
        case .turbo: return []
        case .nano:
            var fields: [Field] = [
                .init("aspect_ratio", "Aspect ratio", "auto 1:1 3:2 2:3 3:4 4:3 4:5 5:4 9:16 16:9 21:9 4:1 1:4 8:1 1:8"),
                .init("resolution", "Resolution", "1k 2k 4k 8k"),
                .init("thinking_level", "Thinking", "default minimal medium high"), background
            ]
            if edit { fields.append(.init("media_resolution", "Reference detail", "default low medium high")) }
            return fields
        case .flare, .sunburst:
            return [
                .init("size", "Output size", "1024x1024 auto 1024x768 768x1024 1024x1536 1536x1024 2048x2048 2048x1152 1152x2048 2560x1088 1088x2560 2880x2160 2160x2880 3840x2160 2160x3840" + (self == .flare && !edit ? " 1024x1280" : "")),
                .init("quality", "Quality", "medium auto low high xhigh max"),
                .init("complexity", "Complexity", "high low medium"),
                background, .init("output_format", "Format", "png jpeg webp")
            ]
        }
    }

    var switches: [Field] {
        switch self {
        case .wan: [.init("thinking_mode", "Thinking", "true")]
        case .turbo: [.init("prompt_extend", "Rewrite prompt", "false")]
        case .nano: [.init("enable_web_search", "Web search", "false"), .init("enable_image_search", "Image search", "false")]
        case .flare, .sunburst: []
        }
    }

    var managed: Set<String> {
        Set((fields(edit: true) + switches).map(\.id)).union([
            "seed", "n", "size", "color_palette", "mask", "markup", "mask_image", "images", "image_urls",
            "reference_images", "enable_sync_mode", "enable_base64_output", "num_images"
        ])
    }

    func layerKeys() -> [String] {
        switch self {
        case .nano: ["mask_image"]
        case .flare, .sunburst: ["mask", "markup"]
        default: []
        }
    }
}

struct EditLayer: Codable, Equatable, Sendable {
    let sourceID: UUID
    let key: String
    let file: ReferenceImage
}

struct StudioOptions: Codable, Equatable {
    var values: [String: JSONValue] = [:]
    var width = 1024
    var height = 1536
    var palette = ""

    func choice(_ field: StudioModel.Field) -> String {
        if case .string(let value) = values[field.id], field.choices.contains(value) { return value }
        return field.choices[0]
    }

    func flag(_ field: StudioModel.Field) -> Bool {
        if case .bool(let value) = values[field.id] { return value }
        return field.choices[0] == "true"
    }

    func parameters(_ studio: StudioModel, edit: Bool) throws -> [String: JSONValue] {
        var result: [String: JSONValue] = [:]
        for field in studio.fields(edit: edit) { result[field.id] = .string(choice(field)) }
        for field in studio.switches { result[field.id] = .bool(flag(field)) }
        if studio == .turbo {
            guard (512...2048).contains(width), (512...2048).contains(height) else {
                throw ForgeError.invalidOption("Width and height must each be 512–2048 pixels.")
            }
            result["size"] = .string("\(width)*\(height)")
        }
        if studio == .wan, !edit, !palette.isEmpty {
            let entries = palette.components(separatedBy: ",")
            let error = ForgeError.invalidOption("Enter 3–10 colors as #RRGGBB and a percentage each, totaling 100.")
            guard (3...10).contains(entries.count) else { throw error }
            var sum = 0
            let colors: [JSONValue] = try entries.map { item in
                let parts = item.split(whereSeparator: \.isWhitespace).map(String.init)
                guard parts.count == 2, parts[0].range(of: "^#[a-fA-F0-9]{6}$", options: .regularExpression) != nil,
                      let percent = Int(parts[1]), (1...100).contains(percent) else { throw error }
                sum += percent
                return .object(["hex": .string(parts[0]), "ratio": .string("\(percent).00%")])
            }
            guard sum == 100 else { throw error }
            result["color_palette"] = .array(colors)
        }
        if result["background"] == .string("transparent"), result["output_format"] == .string("jpeg") {
            throw ForgeError.transparentBackgroundRequiresPNGOutput
        }
        return result
    }

    mutating func restore(_ parameters: [String: JSONValue]) {
        values = parameters
        if case .string(let size) = parameters["size"] {
            let parts = size.split(separator: "*").compactMap { Int($0) }
            if parts.count == 2 { width = parts[0]; height = parts[1] }
        }
        if case .array(let colors) = parameters["color_palette"] {
            palette = colors.compactMap { color -> String? in
                guard case .object(let entry) = color, case .string(let hex) = entry["hex"],
                      case .string(let ratio) = entry["ratio"] else { return nil }
                return hex + " " + ratio.replacingOccurrences(of: ".00%", with: "")
            }.joined(separator: ", ")
        }
    }
}
