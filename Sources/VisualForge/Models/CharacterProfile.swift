import Foundation

enum CharacterStep: String, Codable, CaseIterable, Identifiable {
    case identity = "Identity"
    case portrait = "Portrait"
    case figure = "Full body"
    case sheet = "Turnaround"
    case scene = "Scene"
    case avatar = "Avatar"
    case reference = "Character reference"
    case sprites = "Sprites"
    var marinara: Bool { [.avatar, .reference, .sprites].contains(self) }
    var id: String { rawValue }

    var instruction: String {
        switch self {
        case .identity: ""
        case .portrait: "Create a head-and-shoulders portrait, facing forward with a neutral expression. Show the entire head against a plain backdrop with soft even light."
        case .figure: "Show the same character from head to toe in a relaxed standing pose. Keep both feet visible and arms slightly apart against a plain backdrop."
        case .sheet: "Create a character turnaround with front, side and back views aligned at the same scale on a plain background. Keep the outfit identical in all three views."
        case .avatar: "Create a polished square avatar using the full-body reference. Center a single face and shoulders, with the entire head inside a circular safe area. Focus sharply on the eyes. Use natural light, realistic skin and fabric detail, and a quiet background. Preserve hairstyle, clothing and distinguishing features."
        case .reference: "Create a landscape production character design sheet using the turnaround as the canonical reference. Arrange one large full-body hero view, neutral front and back views, face and costume close-ups, important accessories and a compact color palette on a clean neutral background. Show only this character. Keep every body fully in frame. Match face, proportions, hairstyle, outfit construction, colors, accessories and distinguishing features across views. Use even natural lighting and sharp material detail."
        case .sprites: "Follow the full-body reference for the character's appearance."
        case .scene: "Show this character in a cinematic environment with natural movement and atmospheric lighting."
        }
    }

    var sources: [CharacterStep] {
        switch self {
        case .identity, .portrait: []
        case .figure: [.portrait]
        case .avatar, .sprites: [.figure]
        case .reference: [.sheet]
        case .sheet, .scene: [.portrait, .figure]
        }
    }
}

enum CharacterTrait: String, Codable, CaseIterable {
    case face = "Face and identity"
    case body = "Body proportions"
    case hair = "Hairstyle and color"
    case marks = "Distinguishing features"
    case wardrobe = "Clothing and accessories"
    case expression = "Facial expression"
    case pose = "Pose"
    case environment = "Environment"

    static let defaults: Set<Self> = [.face, .body, .hair, .marks, .wardrobe]
}

enum CharacterPromptPart: String, Codable, CaseIterable {
    case concept = "Concept"
    case hair = "Hair"
    case head = "Head"
    case body = "Body"
    case legacy = "Combined appearance"

    var field: WritableKeyPath<CharacterProfile, String> {
        switch self {
        case .concept: \.concept
        case .hair: \.hair
        case .head: \.head
        case .body: \.body
        case .legacy: \.features
        }
    }
}

struct CharacterProfile: Identifiable, Codable, Equatable {
    var id = UUID()
    var name = ""
    var concept = ""
    var features = ""
    // Optional storage keeps profiles created before the split readable.
    private var hairText: String?
    private var headText: String?
    private var bodyText: String?
    var hair: String {
        get { hairText ?? "" }
        set { hairText = newValue }
    }
    var head: String {
        get { headText ?? "" }
        set { headText = newValue }
    }
    var body: String {
        get { bodyText ?? "" }
        set { bodyText = newValue }
    }
    private var enabledParts: [CharacterStep: Set<CharacterPromptPart>]?

    var defaultParts: Set<CharacterPromptPart> {
        var parts: Set<CharacterPromptPart> = [.concept]
        // Keep legacy descriptions active until all three replacement sections are present.
        if [hair, head, body].contains(where: { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
            parts.insert(.legacy)
        }
        switch step {
        case .portrait, .avatar: parts.formUnion([.hair, .head])
        case .figure, .sheet: parts.insert(.body)
        case .sprites:
            if sheetSettings.kind == .faces || sheetSettings.kind == .talking {
                parts.formUnion([.hair, .head])
            } else { parts.insert(.body) }
        default: parts.formUnion([.hair, .head, .body])
        }
        return parts
    }

    var promptParts: Set<CharacterPromptPart> {
        get { enabledParts?[step] ?? defaultParts }
        set {
            if enabledParts == nil { enabledParts = [:] }
            enabledParts?[step] = newValue
        }
    }

    mutating func resetParts() { enabledParts?[step] = nil }

    var identityLines: [String] {
        CharacterPromptPart.allCases.compactMap { part in
            let text = self[keyPath: part.field].trimmingCharacters(in: .whitespacesAndNewlines)
            guard promptParts.contains(part), !text.isEmpty else { return nil }
            return part == .concept || part == .legacy ? text : part.rawValue + ": " + text
        }
    }
    var wardrobe = ""
    var style = "Photorealistic"
    var modelID = ImageModelPreset.seedreamV55.id
    var marinaraID: String?
    var personaID: String?
    var exportToPersona: Bool?
    var cinematicDossier: Bool?
    var isDossier: Bool { step == .reference && cinematicDossier == true }
    private var dossierModelID: String?
    private var dossierDirection: String?
    private var addedImages: [CharacterStep: [ReferenceImage]]?
    var extras: [ReferenceImage] {
        get { addedImages?[step] ?? [] }
        set {
            if addedImages == nil { addedImages = [:] }
            addedImages?[step] = newValue
        }
    }

    static let layoutURL: URL? = {
        #if SWIFT_PACKAGE
        let packaged = Bundle.main.resourceURL?.appendingPathComponent("VisualForge_VisualForge.bundle")
        let bundle = packaged.flatMap { Bundle(url: $0) } ?? Bundle.module
        return bundle.url(forResource: "Dossier-Layout", withExtension: "png")
        #else
        return URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Resources/Dossier-Layout.png")
        #endif
    }()

    func referenceLabel(_ index: Int) -> String {
        activeModel == ImageModelPreset.grokImagineImage2.id ? "<IMAGE_\(index)>" : "Reference \(index + 1)"
    }

    var referenceCount: Int { sources.count + extras.count + (isDossier ? 1 : 0) }
    var referenceNames: [String] {
        sources.map(\.rawValue) + extras.map(\.displayName) + (isDossier ? ["Dossier layout"] : [])
    }
    var referenceIssue: String? {
        let limit = models.first { $0.id == activeModel }?.capabilities.referenceImages?.maximumCount ?? 0
        if referenceCount > limit { return "Remove \(referenceCount - limit) reference(s) or choose a model with more slots." }
        if isDossier && !(Self.layoutURL.map { ReferenceImage.isAvailable($0.path) } ?? false) {
            return "The dossier layout is missing. Reinstall Visual Forge."
        }
        if let missing = extras.first(where: { $0.source != .localFile || !ReferenceImage.isAvailable($0.value) }) {
            return "Remove or replace the missing reference \(missing.displayName)."
        }
        return nil
    }

    var direction: String {
        get { (isDossier ? dossierDirection : directions[step]) ?? defaultDirection }
        set {
            if isDossier { dossierDirection = newValue }
            else { directions[step] = newValue }
        }
    }

    mutating func resetDirection() {
        if isDossier { dossierDirection = nil } else { directions[step] = nil }
    }

    var spriteModelID: String?
    var spriteSheet: SpriteSheet?
    var sheetSettings: SpriteSheet {
        get { spriteSheet ?? SpriteSheet() }
        set { spriteSheet = newValue }
    }
    var activeModel: String {
        get { isDossier ? (dossierModelID ?? StudioModel.sunburst.rawValue) : step == .sprites ? (spriteModelID ?? ImageModelPreset.seedreamV55.id) : modelID }
        set {
            if isDossier { dossierModelID = newValue } else if step == .sprites { spriteModelID = newValue } else { modelID = newValue }
        }
    }
    var models: [ImageModelPreset] {
        if isDossier { return ImageChat.models.filter { ($0.capabilities.referenceImages?.maximumCount ?? 0) >= 4 } }
        return step == .sprites ? SpriteSheet.models : ImageChat.models
    }
    var step: CharacterStep = .identity
    var consistency: Set<CharacterTrait>?
    var locks: Set<CharacterTrait> {
        get { consistency ?? CharacterTrait.defaults }
        set { consistency = newValue }
    }

    var availableTraits: [CharacterTrait] {
        CharacterTrait.allCases.filter { trait in
            switch trait {
            case .expression: !isDossier && step != .sprites || sheetSettings.kind == .poses
            case .pose: step != .sheet && step != .reference && !(step == .sprites && sheetSettings.kind == .poses)
            case .environment: step == .scene
            default: true
            }
        }
    }

    // Include a close-up for face details on edits otherwise based on a wider shot.
    var sources: [CharacterStep] {
        if isDossier { return [.portrait, .figure, .sheet] }
        var stages = step.sources
        if consistency != nil, !locks.isDisjoint(with: [.face, .hair, .marks]),
           !stages.isEmpty, !stages.contains(.portrait), approved[.portrait] != nil {
            stages.append(.portrait)
        }
        return stages
    }
    var directions: [CharacterStep: String] = [:]
    var approved: [CharacterStep: UUID] = [:]
    var approvedOutputs: [CharacterStep: Int]?
    private var settings: [String: ModelSettings]?
    var settingsKey: String { (isDossier ? "Dossier" : step.rawValue) + "/" + activeModel }
    var hasCustomSettings: Bool { settings?[settingsKey] != nil }

    mutating func saveSettings(_ draft: GenerationDraft) {
        guard draft.selectedPresetID == activeModel else { return }
        if settings == nil { settings = [:] }
        let key = settingsKey
        settings?[key] = ModelSettings(draft)
    }

    mutating func resetSettings() {
        let key = settingsKey
        settings?[key] = nil
    }

    var title: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    func folderName(in records: [GenerationRecord]) -> String {
        if let prior = records.first(where: { $0.characterID == id && $0.characterName == title })?.characterFolder {
            return prior
        }
        let base = Self.safeFolderName(title)
        let taken = Set(records.compactMap { record in
            record.characterID == id ? nil : record.characterFolder?.lowercased()
        })
        var candidate = base
        var number = 1
        while taken.contains(candidate.lowercased()) {
            number += 1
            candidate = "\(base) (\(number))"
        }
        return candidate
    }

    static func safeFolderName(_ name: String) -> String {
        let separators = CharacterSet(charactersIn: "/:\\").union(.controlCharacters)
        let clean = name.components(separatedBy: separators).joined(separator: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".")))
        var result = ""
        for character in clean {
            guard result.utf8.count + character.utf8.count <= 200 else { break }
            result.append(character)
        }
        return result.isEmpty ? "Unnamed character" : result
    }
    var ready: Bool {
        !title.isEmpty && [concept, features, hair, head, body].contains { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    var defaultDirection: String {
        if isDossier {
            return """
            Create a single finished 16:9 cinematic character dossier for the named character. Fill the canvas edge to edge. Use the final reference image exclusively as a layout map. Match its region sizes, hierarchy, alignment and panel count. Replace every silhouette, blank line, grey swatch and placeholder with finished artwork or accurate text. Choose a natural, dynamic hero pose suited to the character. Derive anatomy, colors, styling and wardrobe entirely from the character references.

            Use the approved portrait for facial identity and hair, the full-body image for proportions and outfit, and the turnaround for side and rear details, wherever supplied. Show the same character throughout. Preserve asymmetric details on the correct anatomical side. Keep all standing figures fully visible from head to toe.

            Left third — Set the character’s name prominently in silver serif lettering. Add short factual labels from the supplied notes, defining visual traits and a labeled color palette sampled from the character. Place one large expressive full-length hero beside the text, clear of the lettering.

            Center — Align four neutral standing views at identical scale on one baseline in this order: front, back, facing right, facing left. Beneath, show a signature item from four perspectives: front, side, material close-up and in use. If no equipment is present, use a distinctive existing accessory or garment.

            Right third — Fill the 2×2 grid with tight facial close-ups showing a relaxed smile, anger, delight and quiet concentration. Below, fill the 3/3/4 detail rows with specific close-ups of recognizable features, clothing, accessories and textures. Adapt subjects to this character. Finish with a visual breakdown of actual costume layers leading to the assembled outfit.

            Use a continuous charcoal studio backdrop, soft directional lighting, realistic materials, fine silver rules and restrained captions. Keep captions short and legible. Omit unknown facts and unused labels. No invented lore, extra characters, dummy text, empty panels or mannequin placeholders.
            """
        }
        var instruction = step.instruction
        if consistency != nil {
            if step == .avatar { instruction = instruction.replacingOccurrences(of: " Preserve hairstyle, clothing and distinguishing features.", with: "") }
            if locks.contains(.expression) { instruction = instruction.replacingOccurrences(of: " with a neutral expression", with: "") }
            if locks.contains(.pose) {
                instruction = instruction.replacingOccurrences(of: " in a relaxed standing pose", with: "")
                    .replacingOccurrences(of: " and arms slightly apart", with: "")
                    .replacingOccurrences(of: "natural movement and ", with: "")
            }
        }
        return instruction
    }

    var prompt: String {
        var lines = ["Character: \(title)."] + identityLines + [locks.contains(.wardrobe) ? wardrobe : "", style]
        if !isDossier && consistency == nil && !step.sources.isEmpty {
            lines.append("Preserve the identity and facial features of the first reference." +
                         (step.sources.count > 1 ? " Match the proportions and clothing of the second reference." : ""))
        }
        lines.append(direction)
        if isDossier {
            lines.append("Reference 1 defines the face and hair, 2 the body and wardrobe, and 3 the turnaround. Reference \(referenceCount) controls layout only. Ignore its anatomy, pose, colors and placeholder text.")
        }
        for index in extras.indices {
            lines.append("\(referenceLabel(sources.count + index)) is additional visual guidance. Follow Direction for its role and prioritize approved character images for identity.")
        }
        if consistency != nil {
            if !isDossier && !sources.isEmpty {
                lines.append(sources.enumerated().map { "\(referenceLabel($0.offset)) is the approved \($0.element.rawValue.lowercased())." }.joined(separator: " "))
            }
            let fixed = availableTraits.filter { locks.contains($0) }.map { $0.rawValue.lowercased() }
            let flexible = availableTraits.filter { !locks.contains($0) }.map { $0.rawValue.lowercased() }
            if !fixed.isEmpty {
                lines.append("Keep these traits consistent with the character description and available references: " + fixed.joined(separator: ", ") + ".")
            }
            if !flexible.isEmpty {
                lines.append("Allow the shot direction to change these traits even if earlier descriptions or references differ: " + flexible.joined(separator: ", ") + ".")
            }
        }
        if step == .sprites { lines.append(sheetSettings.instruction) }
        if !isDossier { lines.append("Do not print the character name or captions.") }
        return lines.filter { !$0.isEmpty }.joined(separator: "\n")
    }

    func approvedRecord(_ stage: CharacterStep, in records: [GenerationRecord]) -> GenerationRecord? {
        guard let chosen = approved[stage] else { return nil }
        return records.first { $0.id == chosen && $0.characterID == id && $0.characterStep == stage && $0.status == .complete }
    }

    func approvedPath(_ stage: CharacterStep, in records: [GenerationRecord]) -> String? {
        let index = approvedOutputs?[stage] ?? 0
        guard let item = approvedRecord(stage, in: records), item.localPaths.indices.contains(index) else { return nil }
        return item.localPaths[index]
    }

    mutating func approve(_ record: GenerationRecord, output: Int = 0) {
        guard record.characterID == id, record.characterStep == step, record.status == .complete,
              record.localPaths.indices.contains(output) else { return }
        if approved[step] != record.id || (approvedOutputs?[step] ?? 0) != output {
            var changed: Set<CharacterStep> = [step]
            for stage in CharacterStep.allCases where !changed.isDisjoint(with: stage.sources) {
                approved[stage] = nil
                approvedOutputs?[stage] = nil
                changed.insert(stage)
            }
            approved[step] = record.id
            if approvedOutputs == nil { approvedOutputs = [:] }
            approvedOutputs?[step] = output
        }
        switch step {
        case .portrait: step = .figure
        case .figure: step = .sheet
        case .sheet: step = .scene
        default: break
        }
    }

    func request(records: [GenerationRecord]) throws -> GenerationRequest {
        guard ready, step != .identity else { throw ForgeError.invalidOption("Add a name and a description in Identity.") }
        guard !direction.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ForgeError.invalidOption("Describe the shot in Direction before generating.")
        }
        guard models.contains(where: { $0.id == activeModel }) else {
            throw ForgeError.invalidOption("Choose an available character model.")
        }
        if let referenceIssue { throw ForgeError.invalidOption(referenceIssue) }
        let draft = generationDraft(records: records)
        for stage in sources {
            guard let path = approvedPath(stage, in: records), FileManager.default.isReadableFile(atPath: path) else {
                throw ForgeError.invalidOption("Choose an available \(stage.rawValue.lowercased()) image first.")
            }
        }
        if step == .sprites { _ = try sheetSettings.validatedNames() }
        return try draft.request()
    }

    func editDraft(source: ReferenceImage, modelID: String) -> GenerationDraft {
        var draft = ImageChat(presetID: modelID, source: source).draft
        if step == .sprites { sheetSettings.configure(&draft) }
        return draft
    }

    func editRequest(_ edit: GenerationDraft) throws -> GenerationRequest {
        guard step != .identity, models.contains(where: { $0.id == edit.selectedPresetID }),
              edit.isEditing, let first = edit.referenceImages.first,
              first.source == .localFile, ReferenceImage.isAvailable(first.value) else {
            throw ForgeError.referenceImageUnavailable
        }
        guard !edit.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ForgeError.invalidOption("Describe the edit first.")
        }
        var draft = edit
        if step == .sprites {
            _ = try sheetSettings.validatedNames()
            sheetSettings.configure(&draft)
            draft.prompt += "\nPreserve the exact sprite grid, cell order, padding and transparent background."
        }
        return try draft.request()
    }

    func generationDraft(records: [GenerationRecord]) -> GenerationDraft {
        var draft = GenerationDraft()
        draft.selectPreset(activeModel)
        draft.prompt = prompt
        draft.referenceImages = sources.compactMap { stage in
            approvedPath(stage, in: records).map { ReferenceImage(localURL: URL(fileURLWithPath: $0)) }
        }
        draft.referenceImages += extras
        if isDossier, let url = Self.layoutURL {
            draft.referenceImages.append(ReferenceImage(localURL: url))
        }
        let wide = step == .sheet || step == .scene || step == .reference
        let ratio = step == .avatar ? "1:1" : wide ? "16:9" : "2:3"
        draft.aspectRatio = ratio
        draft.size = step == .avatar ? "2048*2048" : wide ? "2048*1152" : "1664*2496"
        if draft.selectedPreset?.studio == .nano { draft.studioOptions.values["aspect_ratio"] = .string(ratio) }
        if draft.selectedPreset?.studio?.isGPTImage26 == true {
            draft.studioOptions.values["size"] = .string(step == .avatar ? "1024x1024" : wide ? "1536x1024" : "1024x1536")
        }
        if isDossier, draft.selectedPreset?.studio?.isGPTImage26 == true {
            draft.studioOptions.values["size"] = .string("3840x2160")
            draft.studioOptions.values["quality"] = .string("xhigh")
        }
        settings?[settingsKey]?.apply(to: &draft)
        if step == .sprites { sheetSettings.configure(&draft) }
        if draft.background == "transparent" && !draft.canUseTransparentBackground {
            draft.background = "opaque"
        }
        return draft
    }
}
