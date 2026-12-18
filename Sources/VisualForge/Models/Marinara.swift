import Foundation

struct SpriteSheet: Codable, Equatable, Sendable {
    enum Kind: String, CaseIterable, Codable {
        case faces = "Portrait expressions"
        case poses = "Full-body poses"
        case emotions = "Full-body expressions"
        case talking = "Talking head"
    }

    static let models = ImageChat.models.filter {
        $0.id == ImageModelPreset.seedreamV55.id || $0.studio == .nano || $0.studio?.isGPTImage26 == true
    }
    static let counts = [1, 6, 9, 12, 16]
    static let feelings = ("neutral happy angry sad relaxed surprised curiosity admiration amusement desire " +
        "embarrassment excitement gratitude optimism pride annoyance disapproval disgust disappointment " +
        "grief nervousness remorse approval caring love relief confusion fear realization").components(separatedBy: " ")
    var kind: Kind = .faces
    var count = 6
    var custom = ""
    var columns: Int { kind == .talking ? 3 : [1: 1, 6: 2, 9: 3, 12: 3, 16: 4][count] ?? 1 }
    var rows: Int { kind == .talking ? 1 : count / columns }
    var grid: String { "\(columns) × \(rows)" }

    var defaults: [String] {
        let poses = "idle walk run battle_stance attack defend casting hurt jump thinking cheer victory wave sit kneel point"
        let faces = "neutral happy sad angry surprised scared disgusted thinking laughing crying blushing smirk embarrassed determined confused sleepy"
        let list: String
        switch (kind, count) {
        case (.poses, 6): list = "idle walk battle_stance casting defend victory"
        case (.poses, 9): list = "idle walk run battle_stance attack defend casting hurt victory"
        case (.poses, _): list = poses
        case (_, 6): list = "neutral happy sad angry surprised smirk"
        case (_, 12): list = "neutral happy sad angry surprised scared disgusted thinking laughing crying determined confused"
        default: list = faces
        }
        return Array(list.components(separatedBy: " ").prefix(count))
    }

    var labels: [String] {
        custom.isEmpty ? defaults : custom.components(separatedBy: ",").map {
            $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().replacingOccurrences(of: " ", with: "_")
        }
    }

    func validatedNames() throws -> [String] {
        if kind == .talking {
            guard Self.feelings.contains(custom) else { throw ForgeError.invalidOption("Choose an expression.") }
            return [custom, custom + "_blink", custom + "_talk"]
        }
        let names = labels
        guard Self.counts.contains(count), names.count == count, Set(names).count == count,
              names.allSatisfy({ !$0.hasPrefix("full_") && $0.range(of: "^[a-z0-9]+(_[a-z0-9]+)*$", options: .regularExpression) != nil && $0.count <= 155 })
        else { throw ForgeError.invalidOption("Enter \(count) different comma-separated labels using letters A–Z, numbers and spaces. Full-body prefixes are added automatically.") }
        return names.map { kind == .faces ? $0 : "full_" + $0 }
    }

    var instruction: String {
        if kind == .talking {
            return """
            Create one transparent PNG strip with three equal cells, three columns and one row. Show the same centered \(custom) face and shoulders three times. Match position, size, angle, pose, hairstyle, lighting and clothing exactly. Only eyes and mouth change.
            Left: open eyes, closed lips. Middle: both eyes closed in a blink, closed lips. Right: open eyes, mouth open saying ah. Leave transparent padding around each cutout. Real alpha, no background, checkerboard, text, lines or overlap.
            """
        }
        let framing = kind == .faces ? "Face and shoulders only, consistent head size and eye line." :
            "Entire body including hair and feet in frame." + (kind == .emotions ? " Keep the pose identical and change only facial expression." : "")
        return """
        Generate a transparent PNG sprite sheet of \(count) \(kind.rawValue.lowercased()), exactly \(columns) columns by \(rows) rows of equal cells. \(framing)
        One centered cutout per cell with clear transparent padding on every side. Consistent scale, identity, outfit and lighting. No overlaps, grid lines, captions, shadows, background or checkerboard. Use real alpha transparency.
        Left to right, then top to bottom: \(labels.joined(separator: ", ").replacingOccurrences(of: "_", with: " ")).
        """
    }

    func configure(_ draft: inout GenerationDraft) {
        draft.outputFormat = "png"
        draft.background = "transparent"
        let sizes: (seedream: String, nano: String, gpt: String)
        switch (kind, count) {
        case (.talking, _): sizes = ("4368*1872", "21:9", "2560x1088")
        case (_, 6): sizes = ("2336*3504", "2:3", "1024x1536")
        case (_, 12): sizes = ("2448*3264", "3:4", "2160x2880")
        default: sizes = ("2880*2880", "1:1", "2048x2048")
        }
        draft.size = sizes.seedream
        if let studio = draft.selectedPreset?.studio {
            draft.studioOptions.values["background"] = .string("transparent")
            if studio == .nano {
                draft.studioOptions.values["resolution"] = draft.studioOptions.values["resolution"] ?? .string("2k")
                draft.studioOptions.values["aspect_ratio"] = .string(sizes.nano)
            } else {
                draft.studioOptions.values["output_format"] = .string("png")
                draft.studioOptions.values["size"] = .string(sizes.gpt)
            }
        }
    }
}
