import AppKit
import Foundation

struct ForgeNotice: Equatable {
    enum Kind { case success, error, info }
    let kind: Kind
    let message: String
}

@MainActor
final class VisualForgeModel: ObservableObject {
    @Published var selection: AppSection = .create
    @Published var draft: GenerationDraft
    @Published private(set) var generations: [GenerationRecord] = []
    @Published private(set) var currentGenerationID: UUID?
    @Published private(set) var hasAPIKey: Bool
    @Published var notice: ForgeNotice?
    @Published private(set) var settings: ProviderConfiguration

    let promptInput: PromptInputModel

    private let client: AtlasCloudClient
    private let library: LocalLibraryStore
    private var activeTasks: [UUID: Task<Void, Never>] = [:]
    private var noticeTask: Task<Void, Never>?
    private var persistenceRevision = 0

    init(
        client: AtlasCloudClient = AtlasCloudClient(),
        library: LocalLibraryStore = LocalLibraryStore()
    ) {
        let configuration = ProviderConfiguration.load()
        settings = configuration
        var startingDraft = GenerationDraft()
        if ImageModelCatalog.preset(id: configuration.defaultModel) != nil {
            startingDraft.selectPreset(configuration.defaultModel)
        } else {
            startingDraft.selectedPresetID = ImageModelCatalog.customSelectionID
            startingDraft.model = configuration.defaultModel
        }
        draft = startingDraft
        promptInput = PromptInputModel(text: startingDraft.prompt)
        self.client = client
        self.library = library
        hasAPIKey = ((try? KeychainStore.readAPIKey()) ?? nil)?.isEmpty == false

        Task { [weak self, library] in
            var saved = await library.load()
            var repaired = false
            for index in saved.indices where saved[index].status.isActive {
                saved[index].status = .failed
                saved[index].errorMessage = "Visual Forge closed before this generation finished."
                repaired = true
            }
            saved.sort { $0.createdAt > $1.createdAt }
            guard let self else { return }
            let activeIDs = Set(self.generations.map(\.id))
            self.generations.append(contentsOf: saved.filter { !activeIDs.contains($0.id) })
            self.generations.sort { $0.createdAt > $1.createdAt }
            if repaired { self.persistLibrary() }
        }
    }

    var isGenerating: Bool { currentGenerationID != nil }

    var currentGeneration: GenerationRecord? {
        guard let currentGenerationID else { return nil }
        return generations.first { $0.id == currentGenerationID }
    }

    var latestCompletedGeneration: GenerationRecord? {
        generations.first { $0.status == .complete && $0.primaryPath != nil }
    }

    func selectPreset(_ id: String) {
        let previousReferenceCount = draft.referenceImages.count
        draft.selectPreset(id)
        if draft.referenceImages.count < previousReferenceCount,
           let preset = draft.selectedPreset,
           let maximum = preset.capabilities.referenceImages?.maximumCount {
            showNotice(.init(
                kind: .info,
                message: "\(preset.displayName) keeps the first \(maximum) reference images."
            ))
        }
    }

    func addReferenceFiles(_ urls: [URL]) {
        guard let capability = draft.selectedPreset?.capabilities.referenceImages else { return }
        let previousCount = draft.referenceImages.count
        let existing = Set(draft.referenceImages.map(\.value))
        let valid = urls.filter {
            ReferenceImage.supportedExtensions.contains($0.pathExtension.lowercased()) && !existing.contains($0.path)
        }
        let remaining = max(0, capability.maximumCount - draft.referenceImages.count)
        draft.referenceImages.append(contentsOf: valid.prefix(remaining).map(ReferenceImage.init(localURL:)))
        if valid.count > remaining || urls.count != valid.count {
            showNotice(.init(
                kind: .info,
                message: "Added supported, non-duplicate images up to the \(capability.maximumCount)-image limit."
            ))
        }
        normalizeReferenceRoute(previousCount: previousCount)
        normalizeTransparentBackground()
    }

    func addReferenceURL(_ input: String) {
        guard let capability = draft.selectedPreset?.capabilities.referenceImages else { return }
        do {
            let previousCount = draft.referenceImages.count
            let url = try ReferenceImage.validatedRemoteURL(input)
            guard !draft.referenceImages.contains(where: { $0.value == url.absoluteString }) else {
                showNotice(.init(kind: .info, message: "That reference URL is already in the stack."))
                return
            }
            guard draft.referenceImages.count < capability.maximumCount else {
                throw ForgeError.tooManyReferenceImages(maximum: capability.maximumCount)
            }
            draft.referenceImages.append(ReferenceImage(remoteURL: url))
            normalizeReferenceRoute(previousCount: previousCount)
            normalizeTransparentBackground()
        } catch {
            showNotice(.init(kind: .error, message: error.localizedDescription))
        }
    }

    func removeReferenceImage(_ id: UUID) {
        let previousCount = draft.referenceImages.count
        draft.referenceImages.removeAll { $0.id == id }
        normalizeReferenceRoute(previousCount: previousCount)
        normalizeTransparentBackground()
    }

    func replaceReferenceImageWithMarkedCopy(
        _ id: UUID,
        pngData: Data,
        sourceName: String
    ) async throws {
        guard draft.referenceImages.contains(where: { $0.id == id }) else {
            throw ForgeError.referenceImageUnavailable
        }
        let fileURL = try await library.saveMarkedReference(
            pngData: pngData,
            sourceName: sourceName,
            outputFolderPath: settings.outputFolder
        )
        guard let index = draft.referenceImages.firstIndex(where: { $0.id == id }) else {
            throw ForgeError.referenceImageUnavailable
        }
        draft.referenceImages[index] = ReferenceImage(localURL: fileURL)
        normalizeTransparentBackground()
        showNotice(.init(kind: .success, message: "Marked reference added to the edit stack."))
    }

    func setOutputFormat(_ value: String) {
        draft.outputFormat = value
        if value != "png", draft.background == "transparent" {
            draft.background = "opaque"
        }
    }

    func setBackground(_ value: String) {
        if value == "transparent" {
            guard draft.referenceImages.count == 1,
                  draft.referenceImages[0].canBeTransparentPNGReference else { return }
            draft.outputFormat = "png"
        }
        draft.background = value
    }

    func generate() {
        guard !isGenerating else { return }
        do {
            guard let apiKey = try KeychainStore.readAPIKey(), !apiKey.isEmpty else {
                throw ForgeError.missingAPIKey
            }
            var submittedDraft = draft
            submittedDraft.prompt = promptInput.text
            let request = try submittedDraft.request()
            var record = GenerationRecord(request: request, provider: settings.providerName)
            record.status = .submitting
            generations.insert(record, at: 0)
            currentGenerationID = record.id
            persistLibrary()

            let configuration = settings
            let task = Task { [weak self] in
                guard let self else { return }
                await self.runGeneration(
                    recordID: record.id,
                    request: request,
                    configuration: configuration,
                    apiKey: apiKey
                )
            }
            activeTasks[record.id] = task
        } catch {
            showNotice(.init(kind: .error, message: error.localizedDescription))
            if error as? ForgeError == .missingAPIKey { selection = .settings }
        }
    }

    func cancelCurrentGeneration() {
        guard let id = currentGenerationID else { return }
        activeTasks[id]?.cancel()
    }

    func saveSettings(_ newSettings: ProviderConfiguration, apiKey: String) {
        guard
            let url = URL(string: newSettings.baseURL),
            let scheme = url.scheme,
            ["http", "https"].contains(scheme),
            url.host != nil
        else {
            showNotice(.init(kind: .error, message: ForgeError.invalidBaseURL.localizedDescription))
            return
        }
        guard newSettings.predictionPath.contains("{id}") else {
            showNotice(.init(kind: .error, message: ForgeError.invalidPredictionPath.localizedDescription))
            return
        }

        do {
            if !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                try KeychainStore.saveAPIKey(apiKey)
            }
            let oldDefaultModel = settings.defaultModel
            settings = newSettings
            settings.save()
            hasAPIKey = ((try KeychainStore.readAPIKey()) ?? nil)?.isEmpty == false
            if draft.model.isEmpty || draft.model == oldDefaultModel {
                if ImageModelCatalog.preset(id: newSettings.defaultModel) != nil {
                    draft.selectPreset(newSettings.defaultModel)
                } else {
                    draft.selectedPresetID = ImageModelCatalog.customSelectionID
                    draft.model = newSettings.defaultModel
                }
            }
            showNotice(.init(kind: .success, message: "Connection settings saved."))
        } catch {
            showNotice(.init(kind: .error, message: error.localizedDescription))
        }
    }

    func clearAPIKey() {
        do {
            try KeychainStore.deleteAPIKey()
            hasAPIKey = false
            showNotice(.init(kind: .info, message: "Atlas Cloud key removed from Keychain."))
        } catch {
            showNotice(.init(kind: .error, message: error.localizedDescription))
        }
    }

    func reforge(_ record: GenerationRecord) {
        var restored = GenerationDraft()
        restored.prompt = record.prompt
        restored.model = record.model

        let managedKeys: Set<String>
        if let preset = ImageModelCatalog.preset(id: record.model) {
            restored.selectPreset(preset.id)
            if preset.capabilities.referenceImages != nil {
                restored.referenceImages = record.referenceImages ?? []
                restored.resetAspectRatioForCurrentRoute()
            }
            managedKeys = preset.capabilities.managedParameterKeys
            if case .number(let value) = record.parameters["num_images"] {
                restored.imageCount = Int(value)
            }
            if case .string(let value) = record.parameters["aspect_ratio"] {
                restored.aspectRatio = value
            }
            if case .string(let value) = record.parameters["resolution"] {
                restored.resolution = value
            }
            if case .string(let value) = record.parameters["quality"] {
                restored.quality = value
            }
            if case .string(let value) = record.parameters["size"] {
                restored.size = value
            }
            if case .string(let value) = record.parameters["output_format"] {
                restored.outputFormat = value
            }
            if case .string(let value) = record.parameters["thinking"] {
                restored.thinking = value
            }
            if case .string(let value) = record.parameters["prompt_optimization_mode"] {
                restored.promptOptimizationMode = value
            }
            if case .bool(let value) = record.parameters["enable_base64_output"] {
                restored.enableBase64Output = value
            }
            if case .string(let value) = record.parameters["background"] {
                restored.background = value
            }
        } else {
            restored.selectedPresetID = ImageModelCatalog.customSelectionID
            restored.negativePrompt = record.negativePrompt ?? ""
            if case .number(let width) = record.parameters["width"],
               case .number(let height) = record.parameters["height"] {
                restored.canvas = CanvasPreset.allCases.first {
                    $0.dimensions?.width == Int(width) && $0.dimensions?.height == Int(height)
                } ?? .modelDefault
            }
            managedKeys = ["negative_prompt", "width", "height", "seed"]
        }
        restored.restoreSeed(from: record)
        let customParameters = record.parameters.filter { !managedKeys.contains($0.key) }
        if let data = try? JSONEncoder().encode(JSONValue.object(customParameters)),
           let json = String(data: data, encoding: .utf8) {
            restored.advancedJSON = json
        }
        draft = restored
        promptInput.text = restored.prompt
        selection = .create
    }

    func deleteGeneration(_ record: GenerationRecord) {
        guard generations.contains(where: { $0.id == record.id }) else { return }
        guard !record.status.isActive else {
            showNotice(.init(kind: .info, message: "Cancel the active generation before deleting it."))
            return
        }

        Task { [weak self, library] in
            do {
                let movedFileCount = try await library.moveFilesToTrash(for: record)
                guard let self,
                      self.generations.contains(where: { $0.id == record.id }) else { return }

                self.generations.removeAll { $0.id == record.id }
                self.persistLibrary()

                let message = movedFileCount == 0
                    ? "Removed the recipe from your library."
                    : "Removed the generation and moved \(movedFileCount) associated file\(movedFileCount == 1 ? "" : "s") to Trash."
                self.showNotice(.init(kind: .success, message: message))
            } catch {
                self?.showNotice(.init(
                    kind: .error,
                    message: "Could not move this generation to Trash: \(error.localizedDescription)"
                ))
            }
        }
    }

    func reveal(_ record: GenerationRecord) {
        let urls = record.localPaths.map { URL(fileURLWithPath: $0) }
        guard !urls.isEmpty else { return }
        NSWorkspace.shared.activateFileViewerSelecting(urls)
    }

    func revealOutputFolder() {
        let url = URL(fileURLWithPath: settings.outputFolder, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        NSWorkspace.shared.open(url)
    }

    private func runGeneration(
        recordID: UUID,
        request: GenerationRequest,
        configuration: ProviderConfiguration,
        apiKey: String
    ) async {
        defer {
            activeTasks[recordID] = nil
            if currentGenerationID == recordID { currentGenerationID = nil }
        }

        do {
            let predictionID = try await client.submit(
                request,
                configuration: configuration.atlasConfiguration,
                apiKey: apiKey
            )
            updateRecord(recordID) {
                $0.remotePredictionID = predictionID
                $0.remoteStatus = "submitted"
                $0.status = .generating
            }

            let deadline = Date().addingTimeInterval(600)
            var outputs: [String] = []
            while outputs.isEmpty {
                try Task.checkCancellation()
                guard Date() < deadline else { throw ForgeError.timedOut }
                let phase = try await client.prediction(
                    id: predictionID,
                    configuration: configuration.atlasConfiguration,
                    apiKey: apiKey
                )
                switch phase {
                case .processing(let providerStatus):
                    updateRecord(recordID) { $0.remoteStatus = providerStatus }
                    let nanoseconds = UInt64(max(configuration.pollingInterval, 0.5) * 1_000_000_000)
                    try await Task.sleep(nanoseconds: nanoseconds)
                case .completed(let resultOutputs, let seed, let outputSeeds):
                    outputs = resultOutputs
                    updateRecord(recordID) {
                        $0.reportedSeed = seed
                        $0.outputSeeds = outputSeeds.isEmpty ? nil : outputSeeds
                    }
                case .failed(let message):
                    throw ForgeError.predictionFailed(message)
                }
            }

            updateRecord(recordID) {
                $0.status = .saving
                $0.remoteStatus = "completed"
            }
            guard let record = generations.first(where: { $0.id == recordID }) else { return }
            var localPaths: [String] = []
            for (index, remoteOutput) in outputs.enumerated() {
                try Task.checkCancellation()
                let output = try await client.download(
                    output: remoteOutput,
                    apiKey: apiKey,
                    configuration: configuration.atlasConfiguration,
                    preferredFileExtension: request.preferredOutputFileExtension
                )
                let path = try await library.saveOutput(
                    output,
                    record: record,
                    index: index,
                    folderPath: configuration.outputFolder
                )
                localPaths.append(path)
            }
            updateRecord(recordID) {
                $0.localPaths = localPaths
                $0.status = .complete
            }
            if let completed = generations.first(where: { $0.id == recordID }) {
                try? await library.saveMetadata(for: completed)
            }
            showNotice(.init(kind: .success, message: "Image saved to your Visual Forge library."))
        } catch {
            let wasCancelled = Task.isCancelled || (error as? URLError)?.code == .cancelled
            updateRecord(recordID) {
                $0.status = wasCancelled ? .cancelled : .failed
                $0.errorMessage = wasCancelled ? "Generation cancelled." : error.localizedDescription
            }
            showNotice(.init(
                kind: wasCancelled ? .info : .error,
                message: wasCancelled ? "Generation cancelled." : error.localizedDescription
            ))
        }
    }

    private func updateRecord(_ id: UUID, mutation: (inout GenerationRecord) -> Void) {
        guard let index = generations.firstIndex(where: { $0.id == id }) else { return }
        mutation(&generations[index])
        persistLibrary()
    }

    private func normalizeTransparentBackground() {
        if draft.background == "transparent",
           (draft.referenceImages.count != 1 || !draft.referenceImages[0].canBeTransparentPNGReference) {
            draft.background = "opaque"
        }
    }

    private func normalizeReferenceRoute(previousCount: Int) {
        let crossedRouteBoundary = (previousCount == 0) != draft.referenceImages.isEmpty
        let hasValidAspectRatio = draft.routedAspectRatioOptions.contains { $0.value == draft.aspectRatio }
        if crossedRouteBoundary || !hasValidAspectRatio {
            draft.resetAspectRatioForCurrentRoute()
        }
    }

    private func persistLibrary() {
        persistenceRevision += 1
        let revision = persistenceRevision
        let snapshot = generations
        Task { [library] in try? await library.save(snapshot, revision: revision) }
    }

    private func showNotice(_ notice: ForgeNotice) {
        noticeTask?.cancel()
        self.notice = notice
        noticeTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard !Task.isCancelled else { return }
            self?.notice = nil
        }
    }
}
