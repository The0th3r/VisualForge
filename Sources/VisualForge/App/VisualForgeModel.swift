import AppKit
import Foundation

struct ForgeNotice: Equatable {
    enum Kind { case success, error, info }
    let kind: Kind
    let message: String
}

@MainActor
final class VisualForgeModel: ObservableObject {
    @Published private(set) var favorites: Set<String> = [] {
        didSet { preferences.set(Array(favorites), forKey: "favoriteOutputs") }
    }

    func toggleFavorite(_ path: String) {
        if !favorites.insert(path).inserted { favorites.remove(path) }
    }

    func moveReference(_ id: UUID, to index: Int) {
        var images = draft.referenceImages
        images.moveReference(id, to: index)
        if images.first?.id != draft.referenceImages.first?.id && draft.activeLayer != nil {
            showNotice(.init(kind: .info, message: "Remove the mask or markup layer before changing the primary reference."))
            return
        }
        draft.referenceImages = images
        if let layer = draft.layer, layer.sourceID != images.first?.id { draft.layer = nil }
        normalizeTransparentBackground()
    }

    func addCharacterFiles(_ urls: [URL], to id: UUID) {
        guard let i = characters.firstIndex(where: { $0.id == id }) else { return }
        var profile = characters[i]
        if profile.step == .identity {
            guard profile.ready else {
                showNotice(.init(kind: .info, message: "Complete Identity first to add Portrait references."))
                return
            }
            profile.step = .portrait
        }
        guard let cap = profile.models.first(where: { $0.id == profile.activeModel })?.capabilities.referenceImages else { return }
        var seen = Set(profile.sources.compactMap { profile.approvedPath($0, in: generations) } + profile.extras.map(\.value))
        let accepted = urls.filter { $0.isFileURL && ReferenceImage.isAvailable($0.path) && seen.insert($0.path).inserted }
            .prefix(max(0, cap.maximumCount - profile.referenceCount))
        profile.extras += accepted.map(ReferenceImage.init(localURL:))
        characters[i] = profile
        if accepted.count != urls.count {
            showNotice(.init(kind: .info, message: "Skipped duplicates, unavailable files or images beyond the model limit."))
        }
    }

    func dropReferences(_ urls: [URL], into section: AppSection) -> Bool {
        let files = urls.filter { $0.isFileURL && ReferenceImage.isAvailable($0.path) }
        guard !files.isEmpty else { return false }
        if section == .create {
            guard draft.selectedPreset?.capabilities.referenceImages != nil else {
                showNotice(.init(kind: .info, message: "Choose a Forge model that accepts references first."))
                return false
            }
            let count = draft.referenceImages.count
            addReferenceFiles(files)
            guard draft.referenceImages.count > count else { return false }
        } else if section == .characters {
            guard let profile = characters.first(where: { $0.id.uuidString == selectedCharacter }) ?? characters.first else {
                showNotice(.init(kind: .info, message: "Create a character first."))
                return false
            }
            let count = profile.step == .identity ? 0 : profile.extras.count
            addCharacterFiles(files, to: profile.id)
            guard let updated = characters.first(where: { $0.id == profile.id }),
                  updated.extras.count > count else { return false }
        } else { return false }
        selection = section
        return true
    }

    @Published var selection: AppSection = .create
    @Published var draft: GenerationDraft
    @Published private(set) var previousForgeDraft: GenerationDraft?
    @Published private var libraryEditID: UUID?

    var libraryEditPath: String? {
        guard let id = libraryEditID, let first = draft.referenceImages.first, first.id == id else { return nil }
        return first.value
    }
    @Published private(set) var generations: [GenerationRecord] = []
    @Published private(set) var currentGenerationID: UUID?
    @Published private(set) var hasAPIKey: Bool
    @Published var notice: ForgeNotice?
    @Published private(set) var settings: ProviderConfiguration

    private let preferences: UserDefaults
    private let bridgeDirectory: URL
    private(set) var characterLoadFailed = false
    @Published var characters: [CharacterProfile] = [] {
        didSet {
            if !characterLoadFailed, let data = try? JSONEncoder().encode(characters) {
                preferences.set(data, forKey: "characterProfiles")
            }
        }
    }
    @Published var selectedCharacter = "" {
        didSet { preferences.set(selectedCharacter, forKey: "selectedCharacter") }
    }
    @Published var localControl = false {
        didSet {
            preferences.set(localControl, forKey: "localControl")
            updateBridge()
        }
    }
    @Published var controlStatus = "Off"
    @Published var exportReview: GenerationRecord?
    private var bridge: ForgeBridge?

    private func updateBridge() {
        bridge = nil
        controlStatus = "Off"
        guard localControl else { return }
        do {
            bridge = try ForgeBridge(directory: bridgeDirectory) { [weak self] data in
                guard let self else { throw ForgeError.invalidOption("Visual Forge closed.") }
                return try self.handleTool(data)
            }
            controlStatus = "Listening on this Mac"
        } catch { controlStatus = error.localizedDescription }
    }

    let promptInput: PromptInputModel
    let chatInput = PromptInputModel()
    @Published var chat = ImageChat()
    private var chatDrafts: [UUID: (ImageChat, String)] = [:]

    func newChat(path: String? = nil) {
        let source = path.map { ReferenceImage(localURL: URL(fileURLWithPath: $0)) }
        openChat(ImageChat(presetID: chat.presetID, source: source))
    }

    func openChat(_ next: ImageChat) {
        if chat.id != next.id {
            if chat.source != nil || !chatInput.text.isEmpty || generations.contains(where: { $0.conversationID == chat.id }) {
                chatDrafts[chat.id] = (chat, chatInput.text)
            }
            let saved = chatDrafts.removeValue(forKey: next.id)
            chat = saved?.0 ?? next
            chatInput.text = saved?.1 ?? ""
        }
        selection = .chat
    }

    var pendingChats: [(ImageChat, String)] {
        let ids = Set(generations.compactMap(\.conversationID))
        return chatDrafts.values.filter { !ids.contains($0.0.id) && (!$0.1.isEmpty || $0.0.source != nil) }
    }

    func sendChat() {
        guard selection == .chat, chatJob == nil,
              !chatInput.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        generate(conversation: chat)
    }

    private let client: AtlasCloudClient
    private let library: LocalLibraryStore
    private struct Job {
        let id: UUID
        let request: GenerationRequest
        let configuration: ProviderConfiguration
        let key: String
    }
    private var waiting: [Job] = []
    private var libraryReady = false
    private var running: Task<Void, Never>?
    private let readKey: () throws -> String?
    @Published private(set) var queuePaused = false

    var jobs: [GenerationRecord] {
        generations.filter { $0.status.isActive }.reversed()
    }

    var chatJob: GenerationRecord? {
        generations.first { $0.conversationID == chat.id && $0.status.isActive }
    }

    var queueing: Bool { isGenerating || queuePaused }

    func toggleQueue() {
        queuePaused.toggle()
        startNext()
    }

    func cancelJob(_ id: UUID) {
        if currentGenerationID == id { running?.cancel(); return }
        guard let index = waiting.firstIndex(where: { $0.id == id }) else { return }
        waiting.remove(at: index)
        updateRecord(id) {
            $0.status = .cancelled
            $0.errorMessage = "Removed before submission."
        }
    }

    private func startNext() {
        guard !isGenerating, !queuePaused, !waiting.isEmpty else { return }
        let job = waiting.removeFirst()
        currentGenerationID = job.id
        updateRecord(job.id) { $0.status = .submitting }
        running = Task { [weak self] in
            await self?.runGeneration(recordID: job.id, request: job.request,
                                      configuration: job.configuration, apiKey: job.key)
        }
    }
    private var noticeTask: Task<Void, Never>?
    private var persistenceRevision = 0

    init(
        client: AtlasCloudClient = AtlasCloudClient(),
        library: LocalLibraryStore = LocalLibraryStore(),
        preferences: UserDefaults = .standard,
        readKey: @escaping () throws -> String? = KeychainStore.readAPIKey,
        bridgeDirectory: URL = ForgeBridge.defaultDirectory
    ) {
        self.readKey = readKey
        self.preferences = preferences
        favorites = Set(preferences.stringArray(forKey: "favoriteOutputs") ?? [])
        self.bridgeDirectory = bridgeDirectory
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
        hasAPIKey = preferences === UserDefaults.standard && ((try? KeychainStore.readAPIKey()) ?? nil)?.isEmpty == false
        if let stored = preferences.data(forKey: "characterProfiles"), !stored.isEmpty {
            do { characters = try JSONDecoder().decode([CharacterProfile].self, from: stored) }
            catch { characterLoadFailed = true }
        }
        selectedCharacter = preferences.string(forKey: "selectedCharacter") ?? ""

        Task { [weak self, library] in
            var saved = await library.load()
            var repaired = false
            for index in saved.indices where saved[index].status.isActive {
                if saved[index].status == .queued {
                    saved[index].status = .cancelled
                    saved[index].errorMessage = "Visual Forge closed before submission."
                    repaired = true
                    continue
                }
                saved[index].status = .failed
                saved[index].errorMessage = "Visual Forge closed before this generation finished."
                repaired = true
            }
            saved.sort { $0.createdAt > $1.createdAt }
            guard let self else { return }
            let activeIDs = Set(self.generations.map(\.id))
            self.generations.append(contentsOf: saved.filter { !activeIDs.contains($0.id) })
            self.generations.sort { $0.createdAt > $1.createdAt }
            self.libraryReady = true
            if repaired || !activeIDs.isEmpty { self.persistLibrary() }
            self.localControl = preferences.bool(forKey: "localControl")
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

    func editInForge(_ record: GenerationRecord, output: Int = 0) {
        guard record.localPaths.indices.contains(output),
              ReferenceImage.isAvailable(record.localPaths[output]) else {
            showNotice(.init(kind: .error, message: "This library image is unavailable. Check its location in Finder."))
            return
        }
        let source = ReferenceImage(localURL: URL(fileURLWithPath: record.localPaths[output]))
        let original = ImageChat.models.first { $0.matches(modelID: record.model) }
        let fallback = ImageChat.models.first { $0.id == draft.selectedPresetID }
        let preset = original ?? fallback ?? .seedreamV55
        var previous = draft
        previous.prompt = promptInput.text
        previousForgeDraft = previous
        draft = ImageChat(presetID: preset.id, source: source).draft
        libraryEditID = source.id
        promptInput.text = ""
        selection = .create
    }

    func restoreForgeDraft() {
        guard let previousForgeDraft else { return }
        draft = previousForgeDraft
        promptInput.text = previousForgeDraft.prompt
        self.previousForgeDraft = nil
        libraryEditID = nil
    }

    func addReferenceFiles(_ urls: [URL]) {
        guard let capability = draft.selectedPreset?.capabilities.referenceImages else { return }
        let previousCount = draft.referenceImages.count
        var existing = Set(draft.referenceImages.map(\.value))
        let valid = urls.filter {
            ReferenceImage.isAvailable($0.path) && existing.insert($0.path).inserted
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
        if draft.layer?.sourceID == id { draft.layer = nil }
        normalizeReferenceRoute(previousCount: previousCount)
        normalizeTransparentBackground()
    }

    func saveMarkup(_ data: Data, for sourceName: String) async throws -> ReferenceImage {
        let url = try await library.saveMarkedReference(pngData: data, sourceName: sourceName,
                                                       outputFolderPath: settings.outputFolder)
        return ReferenceImage(localURL: url)
    }

    func replaceReferenceImageWithMarkedCopy(
        _ id: UUID,
        pngData: Data,
        sourceName: String, layer: String = ""
    ) async throws {
        guard draft.referenceImages.contains(where: { $0.id == id }) else {
            throw ForgeError.referenceImageUnavailable
        }
        let saved = try await saveMarkup(pngData, for: sourceName)
        guard let index = draft.referenceImages.firstIndex(where: { $0.id == id }) else {
            throw ForgeError.referenceImageUnavailable
        }
        if !layer.isEmpty {
            guard index == 0, draft.selectedPreset?.studio?.layerKeys().contains(layer) == true else {
                throw ForgeError.referenceImageUnavailable
            }
            draft.layer = EditLayer(sourceID: id, key: layer, file: saved)
            return
        }
        draft.referenceImages[index] = saved
        if libraryEditID == id { libraryEditID = draft.referenceImages[index].id }
        if draft.layer?.sourceID == id { draft.layer = nil }
        normalizeTransparentBackground()
        showNotice(.init(kind: .success, message: "Marked reference added to the edit stack."))
    }

    @discardableResult
    func generate(upscale: GenerationRequest? = nil, conversation: ImageChat? = nil,
                  character: CharacterProfile? = nil, characterEdit: GenerationDraft? = nil) -> UUID? {
        if let conversation, generations.contains(where: { $0.conversationID == conversation.id && $0.status.isActive }) {
            return nil
        }
        do {
            guard let apiKey = try readKey(), !apiKey.isEmpty else {
                throw ForgeError.missingAPIKey
            }
            var submittedDraft = draft
            submittedDraft.prompt = promptInput.text
            let request: GenerationRequest
            if let character {
                if let characterEdit {
                    request = try character.editRequest(characterEdit)
                } else {
                    request = try character.request(records: generations)
                }
            } else {
                request = try conversation?.request(message: chatInput.text) ?? upscale ?? submittedDraft.request()
            }
            var record = GenerationRecord(request: request, provider: settings.providerName)
            record.characterID = character?.id
            record.characterName = character?.title
            record.characterFolder = character.map { $0.folderName(in: generations) }
            record.characterStep = character?.step
            if character?.step == .sprites { record.spriteSheet = character?.sheetSettings }
            if conversation == nil && character == nil && upscale == nil { libraryEditID = nil }
            record.conversationID = conversation?.id
            record.chatSettings = conversation?.currentSettings
            if conversation != nil { chatInput.text = "" }
            record.status = .queued
            generations.insert(record, at: 0)
            waiting.append(Job(id: record.id, request: request, configuration: settings, key: apiKey))
            persistLibrary()
            startNext()
            if currentGenerationID != record.id {
                showNotice(.init(kind: .info, message: "Added to queue · \(waiting.count) waiting"))
            }
            return record.id
        } catch {
            showNotice(.init(kind: .error, message: error.localizedDescription))
            if error as? ForgeError == .missingAPIKey { selection = .settings }
            return nil
        }
    }

    func cancelCurrentGeneration() { running?.cancel() }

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
            for id in waiting.map(\.id) { cancelJob(id) }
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
            managedKeys = preset.capabilities.managedParameterKeys.union(preset.studio?.managed ?? [])
            if preset.studio != nil {
                restored.studioOptions.restore(record.parameters)
                restored.layer = record.layer
            }
            if case .number(let value) = record.parameters[preset.studio == nil ? "num_images" : "n"] {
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
        previousForgeDraft = nil
        libraryEditID = nil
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

        let paths = Set(record.localPaths)
        guard !jobs.contains(where: { job in
            (job.referenceImages ?? []).contains { paths.contains($0.value) }
        }) else {
            showNotice(.init(kind: .info, message: "A pending generation uses this image. Finish or cancel it first."))
            return
        }
        Task { [weak self, library] in
            do {
                let movedFileCount = try await library.moveFilesToTrash(for: record)
                guard let self,
                      self.generations.contains(where: { $0.id == record.id }) else { return }

                self.favorites.subtract(paths)
                self.generations.removeAll { $0.id == record.id }
                for reference in self.draft.referenceImages where record.localPaths.contains(reference.value) {
                    self.removeReferenceImage(reference.id)
                }
                if var previous = self.previousForgeDraft, previous.referenceImages.contains(where: { record.localPaths.contains($0.value) }) {
                    previous.referenceImages.removeAll { record.localPaths.contains($0.value) }
                    if previous.activeLayer == nil { previous.layer = nil }
                    if previous.referenceImages.isEmpty { previous.resetAspectRatioForCurrentRoute() }
                    if !previous.canUseTransparentBackground && previous.background == "transparent" {
                        previous.background = "opaque"
                    }
                    self.previousForgeDraft = previous
                }
                if let source = self.chat.source, record.localPaths.contains(source.value) {
                    self.chat.source = nil
                }
                for id in Array(self.chatDrafts.keys) {
                    if let source = self.chatDrafts[id]?.0.source, record.localPaths.contains(source.value) {
                        self.chatDrafts[id]?.0.source = nil
                    }
                }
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
            running = nil
            currentGenerationID = nil
            startNext()
        }

        do {
            try Task.checkCancellation()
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
                if let id = completed.conversationID, let path = completed.primaryPath {
                    let result = ReferenceImage(localURL: URL(fileURLWithPath: path))
                    if chat.id == id { chat.source = result }
                    else { chatDrafts[id]?.0.source = result }
                }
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
        if draft.background == "transparent", !draft.canUseTransparentBackground {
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
        guard libraryReady else { return }
        persistenceRevision += 1
        let revision = persistenceRevision
        let snapshot = generations
        Task { [library] in try? await library.save(snapshot, revision: revision) }
    }

    func showNotice(_ notice: ForgeNotice) {
        noticeTask?.cancel()
        self.notice = notice
        noticeTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard !Task.isCancelled else { return }
            self?.notice = nil
        }
    }
}

extension VisualForgeModel {
    func copyImage(_ path: String, to board: NSPasteboard = .general) {
        guard let image = NSImage(contentsOfFile: path), let data = image.tiffRepresentation else {
            showNotice(.init(kind: .error, message: "Could not read the image."))
            return
        }
        board.clearContents()
        if !board.setData(data, forType: .tiff) {
            showNotice(.init(kind: .error, message: "Could not copy the image."))
        }
    }

    func pasteImages(from board: NSPasteboard = .general, directory: URL? = nil) {
        if let urls = board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
           !urls.isEmpty {
            if !dropReferences(urls, into: selection) {
                showNotice(.init(kind: .info, message: "Copy a supported image file first."))
            }
            return
        }
        guard let image = NSImage(pasteboard: board), let data = image.tiffRepresentation,
              let png = NSBitmapImageRep(data: data)?.representation(using: .png, properties: [:]) else {
            showNotice(.init(kind: .info, message: "Copy an image or screenshot first."))
            return
        }
        do {
            let folder = (directory ?? URL(fileURLWithPath: settings.outputFolder, isDirectory: true))
                .appendingPathComponent("Pasted References", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appendingPathComponent("Clipboard-\(UUID().uuidString).png")
            try png.write(to: url, options: .atomic)
            if !dropReferences([url], into: selection) { try? FileManager.default.removeItem(at: url) }
        } catch { showNotice(.init(kind: .error, message: error.localizedDescription)) }
    }
}
