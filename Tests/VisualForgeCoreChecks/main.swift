import Foundation

@main
enum VisualForgeCoreChecks {
    static func main() async throws {
        try checkSubmissionEnvelope()
        try checkPredictionOutputs()
        try checkProviderFailure()
        try checkAdvancedParameterProtection()
        try checkSeedreamPresetRequest()
        try checkSeedreamAutoRouting()
        try checkLocalReferenceEncoding()
        try checkTransparentBackgroundRules()
        try checkSeedreamSizeCatalog()
        try checkRawBase64Output()
        checkFilenameSafety()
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
        draft.usesSeed = true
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
        try? FileManager.default.removeItem(at: folder)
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
