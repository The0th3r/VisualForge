import Foundation
import ImageIO

struct ChatSettings: Codable, Equatable, Sendable {
    let options: ModelSettings
    let matchSource: Bool
}

struct ImageChat {
    static let models = ImageModelCatalog.presets.filter { $0.capabilities.referenceImages != nil }
    let id: UUID
    var presetID: String
    var source: ReferenceImage? {
        didSet { dimensions = Self.readDimensions(source) }
    }
    private(set) var dimensions: ImageSizeOption?
    private var settings: [String: ChatSettings] = [:]
    var settingsKey: String { presetID + (source == nil ? "/text" : "/edit") }
    var currentSettings: ChatSettings? { settings[settingsKey] }
    var matchSource: Bool {
        get { source != nil && (currentSettings?.matchSource ?? true) }
        set {
            // Preserve the last manual canvas when matching is temporarily switched on.
            let options = currentSettings?.options ?? ModelSettings(draft)
            settings[settingsKey] = ChatSettings(options: options, matchSource: newValue)
        }
    }

    mutating func resetSettings() {
        let key = settingsKey
        settings[key] = nil
    }

    init(id: UUID = UUID(), presetID: String = ImageModelPreset.seedreamV55.id, source: ReferenceImage? = nil) {
        self.id = id
        self.presetID = Self.models.first(where: { $0.matches(modelID: presetID) })?.id ?? ImageModelPreset.seedreamV55.id
        self.source = source
        dimensions = Self.readDimensions(source)
    }

    // Library records are newest first. Failed turns must never replace a good result.
    static func resume(id: UUID, records: [GenerationRecord]) -> ImageChat {
        let turns = records.filter { $0.conversationID == id }
        guard let last = turns.first else { return ImageChat(id: id) }
        let source: ReferenceImage?
        if last.status == .complete, let path = last.primaryPath {
            source = ReferenceImage(localURL: URL(fileURLWithPath: path))
        } else {
            source = last.referenceImages?.first
        }
        var chat = ImageChat(id: id, presetID: last.model, source: source)
        for turn in turns.reversed() {
            guard let preset = ImageModelCatalog.preset(id: turn.model) else { continue }
            let key = preset.id + (turn.referenceImages?.isEmpty == false ? "/edit" : "/text")
            chat.settings[key] = turn.chatSettings
        }
        return chat
    }

    var draft: GenerationDraft {
        get {
            var draft = GenerationDraft()
            draft.selectPreset(presetID)
            if let source {
                draft.referenceImages = [source]
                draft.resetAspectRatioForCurrentRoute()
            }
            currentSettings?.options.apply(to: &draft)
            if matchSource { matchDimensions(&draft) }
            if draft.background == "transparent" && !draft.canUseTransparentBackground {
                draft.background = "opaque"
            }
            return draft
        }
        set {
            guard newValue.selectedPresetID == presetID, newValue.referenceImages.first == source else { return }
            let key = settingsKey
            let match = matchSource
            var options = newValue
            if match, let saved = currentSettings?.options {
                options.size = saved.size
                options.resolution = saved.resolution
                options.aspectRatio = saved.aspectRatio
                for field in ["size", "aspect_ratio", "resolution"] {
                    options.studioOptions.values[field] = saved.studioOptions.values[field]
                }
            }
            settings[key] = ChatSettings(options: ModelSettings(options), matchSource: match)
        }
    }

    func request(message: String) throws -> GenerationRequest {
        var requestDraft = draft
        guard requestDraft.selectedPreset?.capabilities.referenceImages != nil else {
            throw ForgeError.invalidOption("Choose an editing model for this image.")
        }
        requestDraft.prompt = message
        return try requestDraft.request()
    }

    private static func readDimensions(_ source: ReferenceImage?) -> ImageSizeOption? {
        guard let source, source.source == .localFile,
              let image = CGImageSourceCreateWithURL(URL(fileURLWithPath: source.value) as CFURL, nil),
              let info = CGImageSourceCopyPropertiesAtIndex(image, 0, nil) as? [CFString: Any],
              let w = info[kCGImagePropertyPixelWidth] as? Int,
              let h = info[kCGImagePropertyPixelHeight] as? Int, w > 0, h > 0 else { return nil }
        let rotated = (info[kCGImagePropertyOrientation] as? Int ?? 1) >= 5
        return ImageSizeOption(width: rotated ? h : w, height: rotated ? w : h)
    }

    private func matchDimensions(_ draft: inout GenerationDraft) {
        guard let preset = draft.selectedPreset else { return }
        guard let dimensions else {
            draft.size = preset.capabilities.defaultSize ?? ""
            draft.resolution = preset.capabilities.defaultResolution ?? ""
            draft.resetAspectRatioForCurrentRoute()
            for field in ["size", "resolution", "aspect_ratio"] { draft.studioOptions.values[field] = nil }
            if preset.studio?.isGPTImage26 == true { draft.studioOptions.values["size"] = .string("auto") }
            return
        }
        let w = Double(dimensions.width), h = Double(dimensions.height)
        let pixels = w * h
        func score(_ size: ImageSizeOption) -> Double {
            let ratio = Double(size.width) / Double(size.height)
            return abs(log(ratio / (w/h))) + 0.01 * abs(log(Double(size.width * size.height) / pixels))
        }
        func tier(_ choices: [String]) -> String? {
            // Compare pixel area to the model's square resolution tiers.
            let target = sqrt(pixels) / 1024
            func distance(_ choice: String) -> Double {
                abs(log((Double(choice.dropLast()) ?? 1) / target))
            }
            return choices.min { distance($0) < distance($1) }
        }
        if let studio = preset.studio {
            let fields = studio.fields(edit: true)
            if studio.isGPTImage26 {
                let sizes = fields.first { $0.id == "size" }?.choices ?? []
                let canvases = sizes.compactMap { choice -> ImageSizeOption? in
                    let parts = choice.split(separator: "x").compactMap { Int($0) }
                    guard parts.count == 2 else { return nil }
                    return ImageSizeOption(width: parts[0], height: parts[1])
                }
                if let best = canvases.min(by: { score($0) < score($1) }) {
                    draft.studioOptions.values["size"] = .string("\(best.width)x\(best.height)")
                }
            } else {
                let key = studio == .wan ? "size" : "resolution"
                if let field = fields.first(where: { $0.id == key }), let value = tier(field.choices) {
                    draft.studioOptions.values[key] = .string(value)
                }
                if studio == .nano { draft.studioOptions.values["aspect_ratio"] = .string("auto") }
            }
        } else if let best = preset.capabilities.sizeOptions.min(by: { score($0) < score($1) }) {
            draft.size = best.apiValue
        } else if let value = tier(preset.capabilities.resolutionOptions.map(\.value)) {
            draft.resetAspectRatioForCurrentRoute()
            draft.resolution = value
        }
    }

    var sizeSummary: String {
        let options = draft
        guard let preset = options.selectedPreset else { return "" }
        if let studio = preset.studio {
            return studio.fields(edit: options.isEditing)
                .filter { ["size", "aspect_ratio", "resolution"].contains($0.id) }
                .map { options.studioOptions.choice($0).uppercased().replacingOccurrences(of: "X", with: " × ") }
                .joined(separator: " · ")
        }
        if !preset.capabilities.sizeOptions.isEmpty { return options.size.replacingOccurrences(of: "*", with: " × ") }
        return options.aspectRatio.uppercased() + " · " + options.resolution.uppercased()
    }
}
