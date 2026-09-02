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
        startingDraft.model = configuration.defaultModel
        draft = startingDraft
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

    func generate() {
        guard !isGenerating else { return }
        do {
            guard let apiKey = try KeychainStore.readAPIKey(), !apiKey.isEmpty else {
                throw ForgeError.missingAPIKey
            }
            let request = try draft.request()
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
                draft.model = newSettings.defaultModel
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
        draft.prompt = record.prompt
        draft.negativePrompt = record.negativePrompt ?? ""
        draft.model = record.model
        draft.canvas = .modelDefault
        draft.usesSeed = false
        let customParameters = record.parameters.filter {
            !["negative_prompt", "width", "height", "seed"].contains($0.key)
        }
        if let data = try? JSONEncoder().encode(JSONValue.object(customParameters)),
           let json = String(data: data, encoding: .utf8) {
            draft.advancedJSON = json
        }
        selection = .create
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
                case .completed(let resultOutputs):
                    outputs = resultOutputs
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
                    configuration: configuration.atlasConfiguration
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
