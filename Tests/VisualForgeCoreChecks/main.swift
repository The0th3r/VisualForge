import AppKit
import Foundation
import ImageIO

@main
enum VisualForgeCoreChecks {
    static func main() async throws {
        try checkSubmissionEnvelope()
        try checkPredictionOutputs()
        try checkProviderFailure()
        try checkAdvancedParameterProtection()
        try checkSeedRequests()
        try checkReportedSeeds()
        try await checkSeedPersistence()
        try checkSeedreamPresetRequest()
        try checkSeedream55()
        try checkStudio()
        try checkImageChat()
        try checkChatSettings()
        try checkCharacters()
        try checkGrokImaginePresetRequest()
        try checkGrokImagineAutoRouting()
        try checkSeedreamAutoRouting()
        try checkLocalReferenceEncoding()
        try checkTransparentBackgroundRules()
        try checkSeedreamSizeCatalog()
        try checkRawBase64Output()
        checkFilenameSafety()
        try checkDeletionCandidates()
        try checkMarkupGeometry()
        try checkMarkupTransforms()
        try checkMarkupRendering()
        try await checkLibraryPersistence()
        print("Visual Forge core checks passed")
    }

    private static func checkSubmissionEnvelope() throws {
        let data = Data(#"{"data":{"id":"prediction-123"}}"#.utf8)
        let predictionID = try AtlasCloudClient.decodeSubmission(data: data)
        try require(
            predictionID == "prediction-123",
            "documented submission envelope"
        )
    }

    private static func checkPredictionOutputs() throws {
        let data = Data(#"{"data":{"status":"completed","outputs":["https://cdn.example/one.webp",{"url":"https://cdn.example/two.png"}]}}"#.utf8)
        let phase = try AtlasCloudClient.decodePrediction(data: data)
        try require(
            phase == .completed(["https://cdn.example/one.webp", "https://cdn.example/two.png"]),
            "mixed prediction output formats"
        )
    }

    private static func checkProviderFailure() throws {
        let data = Data(#"{"data":{"status":"failed","error":{"message":"content rejected"}}}"#.utf8)
        let phase = try AtlasCloudClient.decodePrediction(data: data)
        try require(
            phase == .failed("content rejected"),
            "provider failure message"
        )
    }

    private static func checkAdvancedParameterProtection() throws {
        var draft = GenerationDraft()
        draft.selectPreset(ImageModelCatalog.customSelectionID)
        draft.prompt = "A forged glass sculpture"
        draft.model = "seedream-3.0"
        draft.advancedJSON = #"{"model":"wrong","prompt":"wrong","guidance_scale":7.5}"#
        let request = try draft.request()
        try require(request.model == "seedream-3.0", "model protection")
        try require(request.prompt == "A forged glass sculpture", "prompt protection")
        try require(request.parameters["model"] == nil, "model filtered from advanced JSON")
        try require(request.parameters["prompt"] == nil, "prompt filtered from advanced JSON")
        try require(request.parameters["guidance_scale"] == .number(7.5), "custom parameter preserved")
    }

    private static func checkSeedreamPresetRequest() throws {
        var draft = GenerationDraft()
        draft.prompt = "Editorial photograph with precise display typography"
        draft.negativePrompt = "This capability is not documented for the preset"
        draft.canvas = .cinematic
        draft.seedMode = .fixed
        draft.seed = "42"
        draft.size = "2720*1530"
        draft.outputFormat = "png"
        draft.thinking = "disabled"
        draft.promptOptimizationMode = "fast"
        draft.enableBase64Output = true
        draft.advancedJSON = #"{"size":"wrong","output_format":"wrong","thinking":"wrong","prompt_optimization_mode":"wrong","enable_base64_output":false,"custom_flag":"kept"}"#

        let request = try draft.request()
        try require(request.model == ImageModelPreset.seedreamV5Pro.id, "Seedream model ID")
        try require(request.negativePrompt == nil, "unsupported negative prompt omitted")
        try require(request.parameters["negative_prompt"] == nil, "negative prompt parameter omitted")
        try require(request.parameters["seed"] == nil, "unsupported seed omitted")
        try require(request.parameters["width"] == nil, "generic width omitted")
        try require(request.parameters["height"] == nil, "generic height omitted")
        try require(request.parameters["size"] == .string("2720*1530"), "Seedream size")
        try require(request.parameters["output_format"] == .string("png"), "Seedream format")
        try require(request.parameters["thinking"] == .string("disabled"), "Seedream thinking")
        try require(request.parameters["prompt_optimization_mode"] == .string("fast"), "Seedream optimization")
        try require(request.parameters["enable_base64_output"] == .bool(true), "Seedream Base64 output")
        try require(request.parameters["custom_flag"] == .string("kept"), "additional JSON preserved")
        try require(request.preferredOutputFileExtension == "png", "preferred output extension")
    }

    private static func checkCharacters() throws {
        var profile = CharacterProfile()
        try require(!profile.ready, "blank character")
        profile.name = "Mira"
        profile.features = "Copper hair"
        profile.step = .portrait
        let portrait = try profile.request(records: [])
        try require(portrait.referenceImages.isEmpty && portrait.prompt.contains("Mira"), "named portrait")
        func result(_ request: GenerationRequest, _ step: CharacterStep) -> GenerationRecord {
            var record = GenerationRecord(request: request, provider: "Atlas")
            record.characterID = profile.id
            record.characterStep = step
            record.localPaths = [#filePath]
            record.status = .complete
            return record
        }
        var split = profile
        split.features = "Original description"
        try require(split.prompt.contains("Original description"), "legacy appearance included before split")
        split.hair = "Silver braids"
        split.head = "Green irises"
        split.body = "Tall athletic frame"
        split.concept = "Border scout"
        try require(split.prompt.contains("Silver braids") && split.prompt.contains("Green irises")
                    && !split.prompt.contains("Tall athletic frame"), "portrait sections")
        split.step = .figure
        try require(split.prompt.contains("Tall athletic frame") && !split.prompt.contains("Green irises")
                    && !split.prompt.contains("Silver braids"), "full body uses portrait for head")
        split.promptParts = [.body, .hair]
        let roundTrip = try JSONDecoder().decode(CharacterProfile.self, from: JSONEncoder().encode(split))
        try require(roundTrip.prompt.contains("Silver braids") && !roundTrip.prompt.contains("Original description")
                    && !roundTrip.prompt.contains("Border scout") && roundTrip.features == split.features, "saved per-step switches")
        split.step = .sheet
        try require(!split.prompt.contains("Silver braids") && split.prompt.contains("Tall athletic frame")
                    && !split.prompt.contains("Original description"), "turnaround independent defaults")
        split.step = .figure
        split.resetParts()
        try require(split.promptParts == split.defaultParts, "restore prompt sections")
        var configured = profile
        configured.activeModel = ImageModelPreset.grokImagineImage2.id
        var options = configured.generationDraft(records: [])
        options.aspectRatio = "3:4"
        options.imageCount = 3
        options.quality = "low"
        options.resolution = "2k"
        options.enableBase64Output = true
        configured.saveSettings(options)
        configured = try JSONDecoder().decode(CharacterProfile.self, from: JSONEncoder().encode(configured))
        let batch = try configured.request(records: [])
        try require(batch.parameters["num_images"] == .number(3) && batch.parameters["quality"] == .string("low")
            && batch.parameters["aspect_ratio"] == .string("3:4") && batch.parameters["resolution"] == .string("2k")
            && batch.parameters["enable_base64_output"] == .bool(true), "character settings saved and submitted")
        var outputs = result(batch, .portrait)
        outputs.localPaths = ["/missing", #filePath, "/not-selected"]
        configured.approve(outputs, output: 1)
        let followUp = try configured.request(records: [outputs])
        try require(followUp.referenceImages.first?.value == #filePath && followUp.parameters["num_images"] == .number(1),
                    "selected batch image drives next step with independent defaults")
        configured.step = .portrait
        configured.activeModel = StudioModel.wan.rawValue
        options = configured.generationDraft(records: [])
        options.seedMode = .fixed
        options.seed = "1234"
        options.studioOptions.values["size"] = .string("1K")
        options.advancedJSON = #"{"custom_flag":true}"#
        configured.saveSettings(options)
        let seeded = try configured.request(records: [])
        try require(seeded.parameters["seed"] == .number(1234) && seeded.parameters["size"] == .string("1K")
                    && seeded.parameters["custom_flag"] == .bool(true), "fixed character seed and studio settings")
        configured.activeModel = ImageModelPreset.grokImagineImage2.id
        try require(configured.generationDraft(records: []).outputCount == 3, "restore per model settings")
        configured.resetSettings()
        try require(configured.generationDraft(records: []).outputCount == 1, "reset settings")
        var face = result(portrait, .portrait)
        face.characterID = UUID()
        profile.approve(face)
        try require(profile.approved.isEmpty, "reject another character")
        face.characterID = profile.id
        profile.approve(face)
        let body = try profile.request(records: [face])
        try require(profile.step == .figure && body.referenceImages.count == 1 && body.model.hasSuffix("/edit"), "approved portrait drives figure")
        let figure = result(body, .figure)
        profile.approve(figure)
        profile.directions[.sheet] = "Three matching views"
        let restored = try JSONDecoder().decode(CharacterProfile.self, from: JSONEncoder().encode(profile))
        try require(restored == profile, "character profile round trip")
        let sheet = try restored.request(records: [face, figure])
        try require(sheet.referenceImages.count == 2 && sheet.prompt.contains("Three matching views"), "turnaround references and instructions")
        let turnaround = result(sheet, .sheet)
        profile.approve(turnaround)
        profile.step = .avatar
        let avatar = try profile.request(records: [figure])
        try require(avatar.parameters["size"] == .string("2048*2048") && avatar.referenceImages.count == 1, "square avatar from figure")
        var locked = profile
        locked.wardrobe = "Silver tunic"
        locked.locks = [.face, .body, .hair]
        let lockedAvatar = try locked.request(records: [face, figure])
        try require(lockedAvatar.referenceImages.count == 2 && lockedAvatar.prompt.contains("face and identity")
                    && !lockedAvatar.prompt.contains("Silver tunic"), "face lock adds portrait and allows wardrobe change")
        locked.locks = [.wardrobe]
        let outfit = try locked.request(records: [figure])
        try require(outfit.referenceImages.count == 1 && outfit.prompt.contains("Silver tunic"), "wardrobe lock")
        locked.step = .sprites
        try require(!locked.availableTraits.contains(.expression) && !locked.availableTraits.contains(.environment), "sprite constraints")
        let persisted = try JSONDecoder().decode(CharacterProfile.self, from: JSONEncoder().encode(locked))
        try require(persisted == locked, "locks survive restart")
        profile.step = .reference
        let reference = try profile.request(records: [turnaround])
        try require(reference.referenceImages.count == 1 && reference.prompt.contains("color palette"), "sheet from turnaround")
        var dossier = profile
        dossier.cinematicDossier = true
        let records = [face, figure, turnaround]
        let full = try dossier.request(records: records)
        try require(full.model == "openai/gpt-image-2.6-sunburst/edit" && full.parameters["quality"] == .string("xhigh")
            && full.parameters["size"] == .string("3840x2160") && full.referenceImages.count == 4
            && full.referenceImages.last?.displayName == "Dossier-Layout.png"
            && full.prompt.contains("Reference 4 controls layout only") && !full.prompt.contains("Do not print"),
            "one-shot dossier layout, labels and settings")
        let extra = ReferenceImage(localURL: URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Sources/VisualForge/Resources/Brand/favicon.png"))
        dossier.extras = [extra]
        dossier = try JSONDecoder().decode(CharacterProfile.self, from: JSONEncoder().encode(dossier))
        let augmented = try dossier.request(records: records)
        try require(augmented.referenceImages[3] == extra && augmented.prompt.contains("Reference 5 controls layout only"), "extras before layout")
        dossier.direction = "Dossier only"
        dossier.cinematicDossier = false
        try require(dossier.activeModel == profile.activeModel && dossier.direction == profile.direction, "standard sheet preserved")
        dossier.step = .portrait
        try require(dossier.extras.isEmpty, "references isolated by step")
        dossier.extras = [extra]
        let guided = try dossier.request(records: [])
        try require(guided.model.hasSuffix("/edit") && guided.referenceImages == [extra], "guided initial portrait")
        dossier.activeModel = ImageModelPreset.grokImagineImage2.id
        dossier.extras = Array(repeating: extra, count: 4)
        try require((try? dossier.request(records: [])) == nil, "model limit prevents silent truncation")
        dossier.extras = [ReferenceImage(localURL: URL(fileURLWithPath: "/missing.png"))]
        try require((try? dossier.request(records: [])) == nil, "missing character reference")
        profile.step = .sprites
        try require(profile.models.count == 4, "sprite models")
        var sprites = profile
        sprites.activeModel = StudioModel.sunburst.rawValue
        var spriteOptions = sprites.generationDraft(records: [figure])
        spriteOptions.studioOptions.values["quality"] = .string("high")
        spriteOptions.studioOptions.values["background"] = .string("opaque")
        spriteOptions.studioOptions.values["output_format"] = .string("jpeg")
        sprites.saveSettings(spriteOptions)
        sprites.sheetSettings = SpriteSheet(count: 12)
        let grid = try sprites.request(records: [figure])
        try require(grid.parameters["quality"] == .string("high") && grid.parameters["background"] == .string("transparent")
            && grid.parameters["size"] == .string("2160x2880") && grid.parameters["output_format"] == .string("png"),
            "sprite settings preserve transparency and follow layout")
        for model in profile.models {
            profile.activeModel = model.id
            for kind in SpriteSheet.Kind.allCases {
                for count in SpriteSheet.counts {
                    profile.sheetSettings = SpriteSheet(kind: kind, count: count, custom: kind == .talking ? "happy" : "")
                    let request = try profile.request(records: [figure])
                    try require(request.parameters["background"] == .string("transparent"), "transparent \(model.id)")
                    try require(model.studio == .nano || request.parameters["output_format"] == .string("png"), "sprite PNG")
                    let labels = try profile.sheetSettings.validatedNames()
                    try require(labels.count == profile.sheetSettings.columns * profile.sheetSettings.rows, "grid matches labels")
                    if kind == .talking { try require(labels == ["happy", "happy_blink", "happy_talk"], "talking variants") }
                }
            }
        }
        profile.activeModel = ImageModelPreset.grokImagineImage2.id
        do {
            _ = try profile.request(records: [figure])
            throw CheckFailure(label: "reject unsupported sprite model")
        } catch ForgeError.invalidOption(_) {}
        var sprite = result(avatar, .sprites)
        sprite.spriteSheet = SpriteSheet(kind: .poses)
        try checkSpriteCells(sprite)
        do {
            _ = try restored.request(records: [figure])
            throw CheckFailure(label: "missing portrait should block submission")
        } catch ForgeError.invalidOption(_) {}
        profile.step = .portrait
        profile.approve(result(portrait, .portrait))
        try require(profile.approved[.figure] == nil, "replacing face clears figure approval")
    }

    private static func checkImageChat() throws {
        let chat = ImageChat()
        let first = try chat.request(message: "A brass lamp")
        try require(first.model == ImageModelPreset.seedreamV55.id && first.referenceImages.isEmpty, "chat begins on text route")
        var saved = GenerationRecord(request: first, provider: "Atlas")
        saved.conversationID = chat.id
        saved.status = .complete
        saved.localPaths = ["/tmp/lamp.png"]
        let data = try JSONEncoder().encode([saved])
        let decoded = try JSONDecoder().decode([GenerationRecord].self, from: data)
        var resumed = ImageChat.resume(id: chat.id, records: decoded)
        try require(resumed.source?.value == saved.primaryPath, "resume on saved output")
        let next = try resumed.request(message: "Make it blue")
        try require(next.model == "bytedance/seedream-v5.5/edit" && next.prompt == "Make it blue" && next.referenceImages.count == 1, "follow-up edit")
        var failed = GenerationRecord(request: next, provider: "Atlas")
        failed.conversationID = chat.id
        failed.status = .failed
        let recovered = ImageChat.resume(id: chat.id, records: [failed, saved])
        try require(recovered.source == resumed.source, "failed edit preserves previous source")
        let other = ImageChat.resume(id: UUID(), records: decoded)
        try require(other.source == nil, "independent chat")
        for preset in ImageChat.models {
            resumed.presetID = preset.id
            let edit = try resumed.request(message: "Polish it")
            try require(edit.model == preset.capabilities.referenceImages?.editModelID, "chat uses model edit route")
            try require(edit.referenceImageParameter == preset.capabilities.referenceImages?.payloadParameter, "chat reference key")
        }
        resumed.source = nil
        let fresh = try resumed.request(message: "A new scene")
        try require(fresh.referenceImages.isEmpty && fresh.model == resumed.presetID, "detach for fresh generation")
    }

    private static func checkChatSettings() throws {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".jpg")
        defer { try? FileManager.default.removeItem(at: path) }
        let context = CGContext(data: nil, width: 2048, height: 1152, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        func writeImage(orientation: Int) throws {
            let file = CGImageDestinationCreateWithURL(path as CFURL, "public.jpeg" as CFString, 1, nil)!
            CGImageDestinationAddImage(file, context.makeImage()!, [kCGImagePropertyOrientation: orientation] as CFDictionary)
            try require(CGImageDestinationFinalize(file), "chat source fixture")
        }
        try writeImage(orientation: 1)
        var chat = ImageChat(source: ReferenceImage(localURL: path))
        for model in ImageChat.models {
            chat.presetID = model.id
            let parameters = try chat.request(message: "Edit").parameters
            switch model.studio {
            case .flare, .sunburst:
                try require(parameters["size"] == .string("2048x1152"), "GPT matches source canvas")
            case .wan:
                try require(parameters["size"] == .string("2K"), "Wan closest tier")
            case .nano:
                try require(parameters["resolution"] == .string("2k") && parameters["aspect_ratio"] == .string("auto"), "Nano matches tier")
            default:
                if model == .grokImagineImage2 {
                    try require(parameters["resolution"] == .string("2k") && parameters["aspect_ratio"] == .string("auto"), "Grok matches tier")
                } else {
                    try require(parameters["size"] == .string("2048*1152"), "Seedream exact source")
                }
            }
        }
        chat.presetID = ImageModelPreset.grokImagineImage2.id
        chat.matchSource = false
        chat.draft.resolution = "1k"
        chat.draft.aspectRatio = "3:4"
        chat.draft.imageCount = 3
        chat.matchSource = true
        chat.draft.quality = "low"
        try require(chat.draft.resolution == "2k", "temporary matching")
        chat.matchSource = false
        let request = try chat.request(message: "Edit")
        try require(request.parameters["aspect_ratio"] == .string("3:4") && request.parameters["resolution"] == .string("1k")
                    && request.parameters["num_images"] == .number(3) && request.parameters["quality"] == .string("low"), "manual edit settings")
        var saved = GenerationRecord(request: request, provider: "Atlas")
        saved.chatSettings = chat.currentSettings
        saved.conversationID = chat.id
        saved.status = .complete
        saved.localPaths = [path.path]
        let records = try JSONDecoder().decode([GenerationRecord].self, from: JSONEncoder().encode([saved]))
        let resumed = ImageChat.resume(id: chat.id, records: records)
        try require(!resumed.matchSource && resumed.draft.aspectRatio == "3:4", "history restores manual settings")
        chat.source = nil
        try require(chat.draft.aspectRatio == "1:1" && chat.draft.imageCount == 1, "separate generation settings")
        try writeImage(orientation: 6)
        chat.source = ReferenceImage(localURL: path)
        chat.presetID = StudioModel.sunburst.rawValue
        let rotated = try chat.request(message: "Edit")
        try require(rotated.parameters["size"] == .string("1152x2048"), "source orientation")
        chat.matchSource = false
        chat.draft.studioOptions.values["size"] = .string("1536x1024")
        let manual = try chat.request(message: "Edit")
        try require(manual.parameters["size"] == .string("1536x1024"), "manual GPT dimensions")
        chat.resetSettings()
        try require(chat.matchSource && chat.sizeSummary == "1152 × 2048", "reset restores matching")
    }

    private static func checkStudio() throws {
        var sunburst = ImageChat(presetID: StudioModel.sunburst.rawValue)
        let generated = try sunburst.request(message: "A paper lantern")
        try require(generated.model == "openai/gpt-image-2.6-sunburst/text-to-image", "Sunburst text ID")
        try require(generated.parameters["size"] == .string("1024x1024") && generated.parameters["quality"] == .string("medium"), "Sunburst defaults")
        sunburst.source = ReferenceImage(remoteURL: try ReferenceImage.validatedRemoteURL("https://example.com/input.png"))
        let edited = try sunburst.request(message: "Make the lantern red")
        try require(edited.model == "openai/gpt-image-2.6-sunburst/edit" && edited.parameters["size"] == .string("auto"), "Sunburst chat edit")
        try require(ImageModelCatalog.preset(id: edited.model)?.studio == .sunburst, "Sunburst recipe lookup")
        let sizes = StudioModel.sunburst.fields(edit: false).first { $0.id == "size" }
        try require(sizes?.choices.contains("1024x1280") == false, "Flare-only size excluded")
        var draft = GenerationDraft()
        draft.prompt = "An ink illustration"
        let ref = ReferenceImage(remoteURL: try ReferenceImage.validatedRemoteURL("https://example.com/input.png"))
        draft.selectPreset(StudioModel.wan.rawValue)
        draft.seedMode = .fixed
        draft.seed = "47"
        draft.imageCount = 3
        draft.studioOptions.palette = "#FF0000 40, #00FF00 40, #0000FF 20"
        let wan = try draft.request()
        var restored = StudioOptions()
        restored.restore(wan.parameters)
        try require(restored.palette == draft.studioOptions.palette, "Wan palette round trip")
        try require(wan.parameters["seed"] == .number(47) && wan.parameters["n"] == .number(3) && wan.parameters["color_palette"] != nil, "Wan seeded palette")
        draft.referenceImages = [ref]
        let edit = try draft.request()
        try require(edit.model == "alibaba/wan-2.7/image-edit" && edit.parameters["color_palette"] == nil && edit.parameters["thinking_mode"] == .bool(true), "Wan edit route")
        draft.selectPreset(StudioModel.turbo.rawValue)
        let turbo = try draft.request(randomSeed: { 89 })
        try require(turbo.referenceImages.isEmpty && turbo.parameters["size"] == .string("1024*1536") && turbo.parameters["seed"] == .number(89), "Turbo text only")
        for studio in [StudioModel.nano, .flare, .sunburst] {
            draft.selectPreset(studio.rawValue)
            draft.advancedJSON = #"{"mask":"wrong","markup":"wrong","mask_image":"wrong"}"#
            let text = try draft.request()
            try require(text.parameters["media_resolution"] == nil && text.parameters["seed"] == nil, "text-only defaults")
            draft.referenceImages = [ref]
            for key in studio.layerKeys() {
                draft.layer = EditLayer(sourceID: ref.id, key: key, file: ref)
                let request = try draft.request()
                let payload = try AtlasCloudClient.payload(for: request)
                try require(payload[key] as? String == ref.value && ["mask","markup","mask_image"].compactMap { payload[$0] }.count == 1, "exclusive layer")
                try require(payload[studio == .nano ? "reference_images" : "images"] as? [String] == [ref.value], "preserved original")
                let record = GenerationRecord(request: request, provider: "Atlas")
                let loaded = try JSONDecoder().decode(GenerationRecord.self, from: JSONEncoder().encode(record))
                try require(loaded.layer == draft.layer, "layer survives recipe reload")
            }
            draft.referenceImages = []
            let cleared = try draft.request()
            try require(cleared.layer == nil && cleared.model == studio.rawValue, "no stale mask")
        }
        let upscale = UpscaleOptions().request(path: "/tmp/example.png")
        let payload = try AtlasCloudClient.payload(for: upscale, uploaded: ref.value)
        try require(payload["image"] as? String == ref.value && payload["prompt"] == nil && payload["face_enhancement"] as? Bool == false && payload["sharpen"] == nil, "Topaz single input and automatic defaults")
    }

    private static func checkSeedream55() throws {
        var draft = GenerationDraft()
        draft.selectPreset(ImageModelPreset.seedreamV55.id)
        draft.prompt = "An ink illustration"
        draft.advancedJSON = #"{"images":["wrong"],"reference_images":["wrong"],"thinking":"enabled","enable_sync_mode":true}"#
        let initial = try draft.request()
        try require(initial.model == "bytedance/seedream-v5.5/text-to-image", "5.5 generation route")
        try require(initial.parameters == [
            "size": .string("2048*2048"), "output_format": .string("png"),
            "background": .string("auto"), "enable_base64_output": .bool(false)
        ], "5.5 defaults and isolation from other models")
        let sizes = ImageModelPreset.seedreamV55.capabilities.sizeOptions
        try require(Set(sizes.map(\.apiValue)).count == 32, "5.5 canvas count")
        draft.size = "4368*1872"
        draft.background = "transparent"
        let transparent = try draft.request()
        try require(transparent.parameters["background"] == .string("transparent"), "transparent generation")
        let ref = ReferenceImage(remoteURL: try ReferenceImage.validatedRemoteURL("https://example.com/ref.jpg"))
        draft.referenceImages = Array(repeating: ref, count: 10)
        let edit = try draft.request()
        let payload = try AtlasCloudClient.payload(for: edit)
        try require(edit.model == "bytedance/seedream-v5.5/edit" && ImageModelCatalog.preset(id: edit.model) == .seedreamV55, "5.5 edit and recipe lookup")
        try require((payload["reference_images"] as? [String])?.count == 10 && payload["images"] == nil, "5.5 edit references")
        try require(edit.parameters == transparent.parameters && payload["size"] as? String == "4368*1872", "transparent multi-JPEG edit keeps size")
        draft.referenceImages.append(ref)
        do {
            _ = try draft.request()
            throw CheckFailure(label: "5.5 excess references")
        } catch ForgeError.tooManyReferenceImages(maximum: 10) {}
        draft.referenceImages = []
        draft.outputFormat = "jpeg"
        do {
            _ = try draft.request()
            throw CheckFailure(label: "5.5 transparent JPEG")
        } catch ForgeError.transparentBackgroundRequiresPNGOutput {}
        draft.background = "opaque"
        let jpeg = try draft.request()
        try require(jpeg.model == initial.model && jpeg.preferredOutputFileExtension == "jpg", "5.5 returns to generation")
    }

    private static func checkSeedreamSizeCatalog() throws {
        let sizes = ImageModelPreset.seedreamV5Pro.capabilities.sizeOptions
        try require(sizes.count == 13, "all documented Seedream sizes")
        try require(Set(sizes.map(\.apiValue)).count == 13, "unique Seedream sizes")
        for size in sizes {
            let pixels = size.width * size.height
            let ratio = Double(size.width) / Double(size.height)
            try require((1_048_576...4_194_304).contains(pixels), "Seedream pixel bounds")
            try require((1.0 / 16.0...16.0).contains(ratio), "Seedream aspect-ratio bounds")
        }
    }

    private static func checkSeedRequests() throws {
        var draft = GenerationDraft()
        draft.selectPreset(ImageModelCatalog.customSelectionID)
        draft.model = "custom/seed-capable-model"
        draft.prompt = "A glass sculpture"
        draft.advancedJSON = #"{"seed":-1,"guidance_scale":7.5}"#
        var draws = 0
        let nextSeed: () -> Int = { draws += 1; return 100 + draws }

        let automatic = try draft.request(randomSeed: nextSeed)
        try require(automatic.parameters["seed"] == nil, "model default omits seed, including JSON override")
        try require(draws == 0, "model default never draws a seed")
        draft.seedMode = .fixed
        for value in ["0", " 42\n", "9007199254740991"] {
            draft.seed = value
            let request = try draft.request(randomSeed: nextSeed)
            let payload = try AtlasCloudClient.payload(for: request)
            let encoded = try JSONSerialization.data(withJSONObject: payload)
            let decoded = try JSONDecoder().decode([String: JSONValue].self, from: encoded)
            try require(GenerationSeed.value(from: decoded["seed"]) == GenerationSeed.parse(value), "exact fixed seed survives wire encoding")
            try require(request.parameters["guidance_scale"] == .number(7.5), "unrelated advanced parameter preserved")
        }
        try require(draws == 0, "fixed seed never draws a replacement")
        for invalid in ["", "abc", "1.5", "-1", "9007199254740992", "999999999999999999999999"] {
            draft.seed = invalid
            try require(draft.seedValidationMessage != nil, "invalid fixed seed shown inline")
            do {
                _ = try draft.request()
                throw CheckFailure(label: "invalid fixed seed rejected")
            } catch ForgeError.invalidSeed {}
        }
        draft.seedMode = .random
        let first = try draft.request(randomSeed: nextSeed)
        let second = try draft.request(randomSeed: nextSeed)
        try require(first.parameters["seed"] == .number(101), "random seed resolved for first request")
        try require(second.parameters["seed"] == .number(102), "random seed resolved independently for next request")
        _ = try AtlasCloudClient.payload(for: first)
        try require(draws == 2, "serializing or saving a request does not redraw its seed")
        let record = GenerationRecord(request: first, provider: "Atlas Cloud")
        draft.restoreSeed(from: record)
        try require(draft.seedMode == .fixed && draft.seed == "101", "reuse random recipe as the recorded fixed seed")
        let reused = try draft.request(randomSeed: nextSeed)
        try require(reused.parameters == first.parameters, "reused recipe sends original random seed")

        for preset in ImageModelCatalog.presets where !preset.capabilities.supportsSeed {
            draft.selectPreset(preset.id)
            for mode in SeedMode.allCases {
                draft.seedMode = mode
                draft.seed = "invalid but unsupported"
                for count in [0, 1] {
                    draft.referenceImages = count == 0 ? [] : [ReferenceImage(remoteURL: URL(string: "https://example.com/reference.png")!)]
                    let request = try draft.request(randomSeed: nextSeed)
                    try require(request.parameters["seed"] == nil, "unsupported seed omitted for text and edit routes")
                    try require(request.seedMode == .providerDefault, "unsupported mode not claimed in metadata")
                }
            }
            draft.selectPreset(ImageModelCatalog.customSelectionID)
            draft.model = preset.id
            draft.seedMode = .fixed
            try require(!draft.supportsSeedControl, "known model capability applies in custom mode")
            let request = try draft.request()
            try require(request.parameters["seed"] == nil, "custom mode cannot send unsupported known seed")
        }
    }

    private static func checkReportedSeeds() throws {
        let response = Data(#"{"data":{"status":"succeeded","seed":456,"outputs":[{"url":"https://example.com/1.png","seed":0},"https://example.com/2.png",{"image_url":"https://example.com/3.png","seed":"789"}]}}"#.utf8)
        let phase = try AtlasCloudClient.decodePrediction(data: response)
        try require(phase == .completed(
            ["https://example.com/1.png", "https://example.com/2.png", "https://example.com/3.png"],
            seed: 456,
            outputSeeds: [0, nil, 789]
        ), "provider seeds remain aligned with mixed output formats")
        for invalid in ["true", "-1", "12.5", "9007199254740992", "null", #""unknown""#] {
            let data = Data("{\"status\":\"completed\",\"seed\":\(invalid),\"outputs\":[\"https://example.com/1.png\"]}".utf8)
            let result = try AtlasCloudClient.decodePrediction(data: data)
            try require(result == .completed(["https://example.com/1.png"]), "invalid reported seeds stay unavailable")
        }
    }

    private static func checkSeedPersistence() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("VisualForgeSeeds-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = LocalLibraryStore(baseDirectory: folder)
        var draft = GenerationDraft()
        draft.selectPreset(ImageModelCatalog.customSelectionID)
        draft.model = "custom/seed-capable-model"
        draft.prompt = "Seed persistence"
        draft.seedMode = .random
        var record = GenerationRecord(request: try draft.request(randomSeed: { 123 }), provider: "Atlas Cloud")
        record.reportedSeed = 456
        record.outputSeeds = [789, nil]
        record.localPaths = [folder.appendingPathComponent("1.png").path, folder.appendingPathComponent("2.png").path]
        record.status = .complete
        try await store.save([record], revision: 1)
        try await store.saveMetadata(for: record)
        let loaded = await store.load()
        try require(loaded.first?.requestedSeed == 123, "request seed survives library reload")
        try require(loaded.first?.seedMode == .random, "seed mode survives library reload")
        try require(loaded.first?.reportedSeed == 456 && loaded.first?.outputSeeds == [789, nil], "reported seeds survive library reload")
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        for filename in ["1.json", "2.json"] {
            let data = try Data(contentsOf: folder.appendingPathComponent(filename))
            let saved = try decoder.decode(GenerationRecord.self, from: data)
            try require(saved.requestedSeed == 123 && saved.outputSeeds == [789, nil], "each image has seed metadata")
        }
        draft.restoreSeed(from: record)
        try require(draft.seed == "789", "reuse prefers the first image's reported seed")

        // Simulate a pre-feature library entry with no newly introduced fields.
        let encoder = JSONEncoder()
        var legacy = try JSONSerialization.jsonObject(with: encoder.encode(record)) as! [String: Any]
        for key in ["seedMode", "reportedSeed", "outputSeeds"] { legacy.removeValue(forKey: key) }
        let oldRecord = try JSONDecoder().decode(GenerationRecord.self, from: JSONSerialization.data(withJSONObject: legacy))
        try require(oldRecord.seedMode == nil && oldRecord.requestedSeed == 123, "old entries retain their existing seed parameter")
        legacy["parameters"] = [:] as [String: Any]
        let seedless = try JSONDecoder().decode(GenerationRecord.self, from: JSONSerialization.data(withJSONObject: legacy))
        try require(seedless.reusableSeed == nil, "old seedless images never acquire an invented seed")
    }

    private static func checkSpriteCells(_ record: GenerationRecord) throws {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        defer { try? FileManager.default.removeItem(at: path) }
        var record = record
        record.localPaths = [path.path]
        let ctx = CGContext(data: nil, width: 40, height: 60, bitsPerComponent: 8, bytesPerRow: 160,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        func save() throws {
            let bytes = NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!
            try bytes.write(to: path)
        }
        for i in 0..<6 {
            ctx.setFillColor(red: i == 0 ? 1 : 0, green: 0, blue: 0, alpha: 1)
            ctx.fill(CGRect(x: i%2*20+5, y: 45-i/2*20, width: 10, height: 10))
        }
        try save()
        let cells = try MarinaraAsset.prepare(record)
        try require(cells.count == 6 && cells.first?.label == "full_idle" && cells.last?.label == "full_victory", "pose names")
        let first = NSBitmapImageRep(data: cells[0].png)!
        try require(first.pixelsWide == 20 && first.pixelsHigh == 20 && first.colorAt(x: 10, y: 10)!.redComponent > 0.9, "top left crop")
        ctx.fill(CGRect(x: 0, y: 0, width: 40, height: 60))
        try save()
        do {
            _ = try MarinaraAsset.prepare(record)
            throw CheckFailure(label: "reject opaque sprites")
        } catch ForgeError.invalidOption(_) {}
        for persona in [true, false] {
            let client = MarinaraClient(id: "test-123", port: 7860, persona: persona)
            let req = try client.request(client.character)
            try require(req.url?.path == (persona ? "/api/characters/personas/test-123" : "/api/characters/test-123"), "owner path")
            try require(req.value(forHTTPHeaderField: "x-marinara-csrf") == "1", "Marinara header")
        }
    }

    private static func checkGrokImaginePresetRequest() throws {
        let preset = ImageModelPreset.grokImagineImage2
        try require(ImageModelCatalog.preset(id: preset.id) == preset, "Grok preset catalog entry")
        try require(preset.capabilities.promptMaximumCharacters == 8_000, "Grok prompt character limit")
        try require(preset.capabilities.imageCountOptions == [1, 2, 3, 4], "Grok image count options")
        try require(preset.capabilities.aspectRatioOptions.map(\.value) == [
            "1:1", "3:4", "4:3", "9:16", "16:9", "2:3", "3:2",
            "9:19.5", "19.5:9", "9:20", "20:9", "1:2", "2:1"
        ], "Grok documented aspect ratios")
        try require(
            preset.capabilities.price(resolution: "2k", quality: "medium")?.centsPerImage == 8,
            "Grok price matrix"
        )

        var draft = GenerationDraft()
        draft.selectPreset(preset.id)

        draft.prompt = "A collage of London landmarks in a stenciled street-art style."
        draft.imageCount = 4
        draft.aspectRatio = "19.5:9"
        draft.resolution = "2k"
        draft.quality = "low"
        draft.enableBase64Output = true
        draft.advancedJSON = #"{"num_images":99,"aspect_ratio":"wrong","resolution":"wrong","quality":"wrong","enable_base64_output":false,"custom_flag":"kept"}"#

        let request = try draft.request()
        try require(request.model == preset.id, "Grok model ID")
        try require(request.parameters["num_images"] == .number(4), "Grok image count")
        try require(request.parameters["aspect_ratio"] == .string("19.5:9"), "Grok aspect ratio")
        try require(request.parameters["resolution"] == .string("2k"), "Grok resolution")
        try require(request.parameters["quality"] == .string("low"), "Grok quality")
        try require(request.parameters["enable_base64_output"] == .bool(true), "Grok Base64 output")
        try require(request.parameters["custom_flag"] == .string("kept"), "Grok additional JSON preserved")
        try require(request.parameters["size"] == nil, "Seedream size omitted for Grok")
        try require(request.parameters["output_format"] == nil, "Seedream output format omitted for Grok")
        try require(request.parameters["thinking"] == nil, "Seedream thinking omitted for Grok")
        try require(request.parameters["prompt_optimization_mode"] == nil, "Seedream optimization omitted for Grok")
        try require(request.referenceImages.isEmpty, "text-only Grok request has no references")

        draft.imageCount = 99
        draft.aspectRatio = "invalid"
        draft.resolution = "invalid"
        draft.quality = "invalid"
        let defaults = try draft.request()
        try require(defaults.parameters["num_images"] == .number(1), "Grok image count fallback")
        try require(defaults.parameters["aspect_ratio"] == .string("1:1"), "Grok aspect-ratio fallback")
        try require(defaults.parameters["resolution"] == .string("1k"), "Grok resolution fallback")
        try require(defaults.parameters["quality"] == .string("medium"), "Grok quality fallback")

        draft.prompt = String(repeating: "a", count: 8_001)
        do {
            _ = try draft.request()
            throw CheckFailure(label: "Grok oversized prompt should be rejected")
        } catch ForgeError.promptTooLong(maximum: 8_000) {
            // Expected.
        }
    }

    private static func checkGrokImagineAutoRouting() throws {
        let preset = ImageModelPreset.grokImagineImage2
        guard let editCapability = preset.capabilities.referenceImages else {
            throw CheckFailure(label: "Grok edit capability missing")
        }
        try require(editCapability.editModelID == "xai/grok-imagine-image-2.0/edit", "Grok edit model ID")
        try require(editCapability.payloadParameter == "image_urls", "Grok edit image parameter")
        try require(editCapability.minimumCount == 1, "Grok minimum reference count")
        try require(editCapability.maximumCount == 3, "Grok maximum reference count")
        try require(editCapability.displayIndexOffset == 0, "Grok prompt reference numbering")

        var draft = GenerationDraft()
        draft.selectPreset(preset.id)
        draft.prompt = "Use <IMAGE_0> as the subject and <IMAGE_1> as the setting."
        draft.referenceImages = [
            ReferenceImage(remoteURL: try ReferenceImage.validatedRemoteURL("https://example.com/subject.png")),
            ReferenceImage(remoteURL: try ReferenceImage.validatedRemoteURL("https://example.com/setting.png"))
        ]
        draft.resetAspectRatioForCurrentRoute()
        draft.advancedJSON = #"{"image_urls":["wrong"],"background":"wrong","custom_flag":"kept"}"#

        try require(draft.isEditing, "Grok edit route selected")
        try require(draft.routedAspectRatioOptions.count == 14, "Grok edit aspect ratios include auto")
        try require(draft.aspectRatio == "auto", "Grok edit aspect ratio defaults to auto")

        let request = try draft.request()
        try require(request.model == editCapability.editModelID, "automatic Grok edit model route")
        try require(request.referenceImages.count == 2, "Grok edit references attached")
        try require(request.referenceImageParameter == "image_urls", "Grok edit request image parameter")
        try require(request.parameters["aspect_ratio"] == .string("auto"), "Grok edit auto aspect ratio")
        try require(request.parameters["background"] == .string("wrong"), "unmanaged Grok background preserved")
        try require(request.parameters["custom_flag"] == .string("kept"), "Grok edit custom parameter preserved")

        let payload = try AtlasCloudClient.payload(for: request)
        try require(payload["images"] == nil, "Seedream image key omitted for Grok edit")
        try require(
            payload["image_urls"] as? [String] == [
                "https://example.com/subject.png",
                "https://example.com/setting.png"
            ],
            "Grok edit image_urls payload"
        )

        draft.referenceImages.append(
            ReferenceImage(remoteURL: try ReferenceImage.validatedRemoteURL("https://example.com/third.png"))
        )
        _ = try draft.request()
        draft.referenceImages.append(
            ReferenceImage(remoteURL: try ReferenceImage.validatedRemoteURL("https://example.com/fourth.png"))
        )
        do {
            _ = try draft.request()
            throw CheckFailure(label: "Grok fourth reference should be rejected")
        } catch ForgeError.tooManyReferenceImages(maximum: 3) {
            // Expected.
        }

        draft.referenceImages = []
        draft.resetAspectRatioForCurrentRoute()
        let textRequest = try draft.request()
        try require(textRequest.model == preset.id, "automatic Grok text route")
        try require(textRequest.parameters["aspect_ratio"] == .string("1:1"), "Grok text aspect ratio restored")
    }

    private static func checkSeedreamAutoRouting() throws {
        var draft = GenerationDraft()
        draft.prompt = "Swap the two product colors"
        draft.referenceImages = [
            ReferenceImage(remoteURL: try ReferenceImage.validatedRemoteURL("https://example.com/reference.png"))
        ]
        draft.advancedJSON = #"{"images":["wrong"],"background":"wrong","custom_flag":"kept"}"#

        let request = try draft.request()
        try require(request.model == "bytedance/seedream-v5.0-pro/edit", "automatic edit model route")
        try require(request.referenceImages.count == 1, "reference attached to request")
        try require(request.parameters["images"] == nil, "embedded image omitted from recipe parameters")
        try require(request.parameters["background"] == .string("opaque"), "default edit background")
        try require(request.parameters["custom_flag"] == .string("kept"), "edit custom parameter preserved")

        let payload = try AtlasCloudClient.payload(for: request)
        try require(payload["model"] as? String == "bytedance/seedream-v5.0-pro/edit", "edit payload model")
        try require(
            payload["images"] as? [String] == ["https://example.com/reference.png"],
            "remote reference payload"
        )

        draft.referenceImages = []
        let textRequest = try draft.request()
        try require(textRequest.model == ImageModelPreset.seedreamV5Pro.id, "automatic text model route")
        try require(textRequest.parameters["background"] == nil, "edit background omitted for text route")
    }

    private static func checkLocalReferenceEncoding() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("VisualForgeReference-\(UUID().uuidString).png")
        let data = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00])
        try data.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        let encoded = try ReferenceImage(localURL: url).apiValue()
        try require(encoded.hasPrefix("data:image/png;base64,"), "local reference data URL MIME type")
        try require(encoded.hasSuffix(data.base64EncodedString()), "local reference Base64 body")
    }

    private static func checkTransparentBackgroundRules() throws {
        var draft = GenerationDraft()
        draft.prompt = "Remove the background"
        draft.referenceImages = [
            ReferenceImage(remoteURL: try ReferenceImage.validatedRemoteURL("https://example.com/reference.png"))
        ]
        draft.background = "transparent"
        draft.outputFormat = "jpeg"
        do {
            _ = try draft.request()
            throw CheckFailure(label: "transparent JPEG should be rejected")
        } catch ForgeError.transparentBackgroundRequiresPNGOutput {
            // Expected.
        }

        draft.outputFormat = "png"
        let valid = try draft.request()
        try require(valid.parameters["background"] == .string("transparent"), "transparent PNG request")

        draft.referenceImages.append(
            ReferenceImage(remoteURL: try ReferenceImage.validatedRemoteURL("https://example.com/second.png"))
        )
        do {
            _ = try draft.request()
            throw CheckFailure(label: "transparent multi-reference request should be rejected")
        } catch ForgeError.transparentBackgroundRequiresSinglePNG {
            // Expected.
        }
    }

    private static func checkRawBase64Output() throws {
        let pngHeader = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00])
        let decoded = try AtlasCloudClient.decodeRawBase64(
            pngHeader.base64EncodedString(),
            preferredFileExtension: "jpg"
        )
        try require(decoded.data == pngHeader, "raw Base64 decoded")
        try require(decoded.fileExtension == "png", "raw Base64 image type detected")
    }

    private static func checkFilenameSafety() {
        let slug = LocalLibraryStore.filenameSlug("  Neon forge: fire / film?  ")
        precondition(slug == "neon-forge-fire-film", "Filename slug did not normalize correctly")
        precondition(slug.count <= 48, "Filename slug exceeded its limit")
    }

    private static func checkDeletionCandidates() throws {
        var draft = GenerationDraft()
        draft.prompt = "Deletion candidate check"
        var record = GenerationRecord(request: try draft.request(), provider: "Atlas Cloud")
        record.localPaths = [
            "/tmp/VisualForge/delete-me.png",
            "/tmp/VisualForge/delete-me.png",
            "/tmp/VisualForge/delete-me-2.jpeg"
        ]

        let paths = LocalLibraryStore.deletionCandidateURLs(for: record).map(\.path)
        try require(
            paths == [
                "/tmp/VisualForge/delete-me.json",
                "/tmp/VisualForge/delete-me.png",
                "/tmp/VisualForge/delete-me-2.json",
                "/tmp/VisualForge/delete-me-2.jpeg"
            ],
            "library deletion includes unique images and metadata"
        )
    }

    private static func checkMarkupGeometry() throws {
        let fitted = ImageMarkupGeometry.aspectFitRect(
            imageSize: CGSize(width: 400, height: 200),
            in: CGRect(x: 0, y: 0, width: 300, height: 300)
        )
        try require(fitted == CGRect(x: 0, y: 75, width: 300, height: 150), "markup aspect-fit geometry")

        let normalized = ImageMarkupGeometry.normalizedPoint(
            CGPoint(x: 375, y: -10),
            in: CGSize(width: 300, height: 200)
        )
        try require(normalized == NormalizedMarkupPoint(x: 1, y: 0), "markup point clamping")

        let circle = ImageMark(
            tool: .circle,
            points: [
                NormalizedMarkupPoint(x: 0.5, y: 0.5),
                NormalizedMarkupPoint(x: 0.75, y: 0.5)
            ],
            color: MarkupPaletteColor.palette[0],
            lineWidthRatio: 0.02,
            number: nil
        )
        let circleRect = ImageMarkupGeometry.shapeRect(for: circle, canvasSize: CGSize(width: 400, height: 200))
        try require(circleRect?.width == circleRect?.height, "markup circle geometry")
    }

    private static func checkMarkupTransforms() throws {
        let canvasSize = CGSize(width: 200, height: 100)
        let rectangle = ImageMark(
            tool: .rectangle,
            points: [
                NormalizedMarkupPoint(x: 0.1, y: 0.2),
                NormalizedMarkupPoint(x: 0.4, y: 0.6)
            ],
            color: MarkupPaletteColor.palette[0],
            lineWidthRatio: 0.02,
            number: 1
        )

        let moved = ImageMarkupGeometry.translated(
            rectangle,
            by: CGSize(width: 30, height: -50),
            canvasSize: canvasSize
        )
        let movedBounds = try requireBounds(for: moved, canvasSize: canvasSize, label: "moved rectangle")
        try require(approximatelyEqual(movedBounds.minX, 50), "markup move horizontal delta")
        try require(approximatelyEqual(movedBounds.minY, 0), "markup move clamps to canvas top")

        let clamped = ImageMarkupGeometry.translated(
            rectangle,
            by: CGSize(width: 1_000, height: 1_000),
            canvasSize: canvasSize
        )
        let clampedBounds = try requireBounds(for: clamped, canvasSize: canvasSize, label: "clamped rectangle")
        try require(approximatelyEqual(clampedBounds.maxX, canvasSize.width), "markup move clamps to canvas right")
        try require(approximatelyEqual(clampedBounds.maxY, canvasSize.height), "markup move clamps to canvas bottom")

        let resizedRectangle = ImageMarkupGeometry.resized(
            rectangle,
            using: .topLeft,
            to: CGPoint(x: 10, y: 10),
            canvasSize: canvasSize
        )
        let rectangleBounds = try requireBounds(
            for: resizedRectangle,
            canvasSize: canvasSize,
            label: "resized rectangle"
        )
        try require(approximatelyEqual(rectangleBounds, CGRect(x: 10, y: 10, width: 70, height: 50)), "rectangle free resize")

        let circle = ImageMark(
            tool: .circle,
            points: [
                NormalizedMarkupPoint(x: 0.5, y: 0.5),
                NormalizedMarkupPoint(x: 0.65, y: 0.5)
            ],
            color: MarkupPaletteColor.palette[1],
            lineWidthRatio: 0.02,
            number: 2
        )
        let resizedCircle = ImageMarkupGeometry.resized(
            circle,
            using: .bottomRight,
            to: CGPoint(x: 150, y: 95),
            canvasSize: canvasSize
        )
        let circleBounds = try requireBounds(for: resizedCircle, canvasSize: canvasSize, label: "resized circle")
        try require(approximatelyEqual(circleBounds.width, circleBounds.height), "circle resize preserves aspect ratio")
        try require(circleBounds.maxX <= canvasSize.width && circleBounds.maxY <= canvasSize.height, "circle resize stays on canvas")

        let freehand = ImageMark(
            tool: .freehand,
            points: [
                NormalizedMarkupPoint(x: 0.1, y: 0.2),
                NormalizedMarkupPoint(x: 0.2, y: 0.4),
                NormalizedMarkupPoint(x: 0.3, y: 0.6)
            ],
            color: MarkupPaletteColor.palette[2],
            lineWidthRatio: 0.02,
            number: 3
        )
        let resizedFreehand = ImageMarkupGeometry.resized(
            freehand,
            using: .bottomRight,
            to: CGPoint(x: 120, y: 90),
            canvasSize: canvasSize
        )
        let freehandBounds = try requireBounds(
            for: resizedFreehand,
            canvasSize: canvasSize,
            label: "resized freehand"
        )
        try require(approximatelyEqual(freehandBounds, CGRect(x: 20, y: 20, width: 100, height: 70)), "freehand proportional point resize")

        try require(
            ImageMarkupGeometry.contains(CGPoint(x: 55, y: 40), in: rectangle, canvasSize: canvasSize),
            "rectangle interior hit testing"
        )
        try require(
            ImageMarkupGeometry.contains(CGPoint(x: 30, y: 30), in: freehand, canvasSize: canvasSize),
            "freehand stroke hit testing"
        )
        try require(
            !ImageMarkupGeometry.contains(CGPoint(x: 190, y: 5), in: freehand, canvasSize: canvasSize),
            "freehand miss testing"
        )
        try require(
            ImageMarkupGeometry.resizeHandle(
                at: CGPoint(x: 20, y: 20),
                for: rectangle,
                canvasSize: canvasSize
            ) == .topLeft,
            "selection handle hit testing"
        )
    }

    private static func checkMarkupRendering() throws {
        guard let context = CGContext(
            data: nil,
            width: 80,
            height: 60,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            throw CheckFailure(label: "markup test image context")
        }
        context.setFillColor(CGColor(red: 0.85, green: 0.12, blue: 0.08, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 80, height: 60))
        context.setFillColor(CGColor(red: 0.04, green: 0.28, blue: 0.92, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 80, height: 17))
        guard let cgImage = context.makeImage() else {
            throw CheckFailure(label: "markup test source image")
        }

        let source = NSImage(cgImage: cgImage, size: CGSize(width: 80, height: 60))
        let unmarkedData = try ImageMarkupRenderer.pngData(image: source, marks: [])
        guard let unmarkedSource = CGImageSourceCreateWithData(unmarkedData as CFData, nil),
              let unmarkedImage = CGImageSourceCreateImageAtIndex(unmarkedSource, 0, nil) else {
            throw CheckFailure(label: "unmarked PNG decoding")
        }
        let unmarkedPixels = try canonicalPixelData(for: unmarkedImage)
        let sourcePixels = try canonicalPixelData(for: cgImage)
        try require(
            unmarkedPixels == sourcePixels,
            "markup renderer preserves source orientation"
        )

        let mark = ImageMark(
            tool: .rectangle,
            points: [
                NormalizedMarkupPoint(x: 0.1, y: 0.1),
                NormalizedMarkupPoint(x: 0.8, y: 0.75)
            ],
            color: MarkupPaletteColor.palette[0],
            lineWidthRatio: 0.04,
            number: 1
        )
        let data = try ImageMarkupRenderer.pngData(image: source, marks: [mark])
        guard let imageSource = CGImageSourceCreateWithData(data as CFData, nil),
              let rendered = CGImageSourceCreateImageAtIndex(imageSource, 0, nil) else {
            throw CheckFailure(label: "marked PNG decoding")
        }
        try require(rendered.width == 80 && rendered.height == 60, "marked PNG dimensions")
        let large = NSImage(size: NSSize(width: 512, height: 512))
        large.addRepresentation(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 512, pixelsHigh: 512,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
            bytesPerRow: 0, bitsPerPixel: 0)!)
        for key in ["mask", "mask_image", "markup"] {
            let png = try ImageMarkupRenderer.pngData(image: large, marks: [mark], layer: key)
            guard let src = CGImageSourceCreateWithData(png as CFData, nil),
                  let output = CGImageSourceCreateImageAtIndex(src, 0, nil) else { throw CheckFailure(label: "layer PNG") }
            let pixels = try canonicalPixelData(for: output)
            let inside = (100 * output.width + 200) * 4
            let outside = (412 * output.width + 200) * 4
            switch key {
            case "mask": try require(pixels[inside+3] == 0 && pixels[outside+3] == 255, "GPT alpha mask orientation")
            case "mask_image": try require(pixels[inside] == 255 && pixels[outside] == 0 && pixels[outside+3] == 255, "Nano white edit mask")
            default: try require(pixels[inside+3] == 0 && pixels[(51 * output.width + 200)*4+3] > 0, "transparent annotation overlay")
            }
        }
    }

    private static func canonicalPixelData(for image: CGImage) throws -> Data {
        let bytesPerRow = image.width * 4
        var pixels = [UInt8](repeating: 0, count: bytesPerRow * image.height)
        let rendered = pixels.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(
                data: bytes.baseAddress,
                width: image.width,
                height: image.height,
                bitsPerComponent: 8,
                bytesPerRow: bytesPerRow,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
            ) else { return false }
            context.setShouldAntialias(false)
            context.interpolationQuality = .none
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            return true
        }
        guard rendered else { throw CheckFailure(label: "canonical image pixels") }
        return Data(pixels)
    }

    private static func checkLibraryPersistence() async throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("VisualForgeCoreChecks-\(UUID().uuidString)", isDirectory: true)
        let store = LocalLibraryStore(baseDirectory: folder)
        var draft = GenerationDraft()
        draft.prompt = "Persistence check"
        draft.referenceImages = [
            ReferenceImage(remoteURL: try ReferenceImage.validatedRemoteURL("https://example.com/persist.png"))
        ]
        let expected = GenerationRecord(request: try draft.request(), provider: "Atlas Cloud")

        try await store.save([expected], revision: 1)
        let loaded = await store.load()
        try require(loaded.count == 1, "library persistence count")
        try require(loaded.first?.id == expected.id, "library persistence identity")
        try require(loaded.first?.prompt == expected.prompt, "library persistence prompt")
        try require(loaded.first?.status == expected.status, "library persistence status")
        try require(loaded.first?.referenceImages == expected.referenceImages, "reference persistence")
        try require(
            abs((loaded.first?.createdAt.timeIntervalSince(expected.createdAt)) ?? 1) < 1,
            "library persistence date"
        )

        let markedData = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        var profile = CharacterProfile()
        profile.name = "  Zoë Vale  "
        var character = expected
        character.characterID = profile.id
        character.characterName = profile.title
        character.characterFolder = profile.folderName(in: [])
        let output = DownloadedOutput(data: markedData, fileExtension: "png")
        let path = try await store.saveOutput(output, record: character, index: 0, folderPath: folder.path)
        character.localPaths = [path]
        try await store.saveMetadata(for: character)
        let url = URL(fileURLWithPath: path)
        try require(url.deletingLastPathComponent().path == folder.appendingPathComponent("Characters/Zoë Vale").path, "named character directory")
        try require(FileManager.default.fileExists(atPath: url.deletingPathExtension().appendingPathExtension("json").path), "adjacent character recipe")
        let regular = try await store.saveOutput(output, record: expected, index: 0, folderPath: folder.path)
        try require(URL(fileURLWithPath: regular).deletingLastPathComponent().path == folder.path, "regular output unchanged")
        var other = profile
        other.id = UUID()
        try require(other.folderName(in: [character]) == "Zoë Vale (2)", "separate same-name profiles")
        profile.name = "../New/Name"
        try require(profile.folderName(in: [character]) == "-New-Name", "safe renamed folder")
        let markedURL = try await store.saveMarkedReference(
            pngData: markedData,
            sourceName: "Source photo.jpg",
            outputFolderPath: folder.path
        )
        try require(markedURL.pathExtension == "png", "marked reference PNG extension")
        try require(markedURL.deletingLastPathComponent().lastPathComponent == "Marked References", "marked reference folder")
        let savedMarkedData = try Data(contentsOf: markedURL)
        try require(savedMarkedData == markedData, "marked reference file contents")
        try? FileManager.default.removeItem(at: folder)
    }

    private static func requireBounds(
        for mark: ImageMark,
        canvasSize: CGSize,
        label: String
    ) throws -> CGRect {
        guard let bounds = ImageMarkupGeometry.bounds(for: mark, canvasSize: canvasSize) else {
            throw CheckFailure(label: label)
        }
        return bounds
    }

    private static func approximatelyEqual(
        _ lhs: CGFloat,
        _ rhs: CGFloat,
        tolerance: CGFloat = 0.001
    ) -> Bool {
        abs(lhs - rhs) <= tolerance
    }

    private static func approximatelyEqual(
        _ lhs: CGRect,
        _ rhs: CGRect,
        tolerance: CGFloat = 0.001
    ) -> Bool {
        approximatelyEqual(lhs.minX, rhs.minX, tolerance: tolerance)
            && approximatelyEqual(lhs.minY, rhs.minY, tolerance: tolerance)
            && approximatelyEqual(lhs.width, rhs.width, tolerance: tolerance)
            && approximatelyEqual(lhs.height, rhs.height, tolerance: tolerance)
    }

    private static func require(_ condition: @autoclosure () -> Bool, _ label: String) throws {
        guard condition() else {
            throw CheckFailure(label: label)
        }
    }
}

private struct CheckFailure: LocalizedError {
    let label: String
    var errorDescription: String? { "Core check failed: \(label)" }
}
