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

        for preset in ImageModelCatalog.presets {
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
