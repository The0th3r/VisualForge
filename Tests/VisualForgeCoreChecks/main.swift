import Foundation

@main
enum VisualForgeCoreChecks {
    static func main() async throws {
        try checkSubmissionEnvelope()
        try checkPredictionOutputs()
        try checkProviderFailure()
        try checkAdvancedParameterProtection()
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
        let expected = GenerationRecord(request: try draft.request(), provider: "Atlas Cloud")

        try await store.save([expected], revision: 1)
        let loaded = await store.load()
        try require(loaded.count == 1, "library persistence count")
        try require(loaded.first?.id == expected.id, "library persistence identity")
        try require(loaded.first?.prompt == expected.prompt, "library persistence prompt")
        try require(loaded.first?.status == expected.status, "library persistence status")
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
