import AppKit
import Foundation

// Fail every submission locally. The queue must continue without any live provider access.
final class OfflineProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() { client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet)) }
    override func stopLoading() {}
}

@main
struct BridgeChecks {
    @MainActor static func main() async throws {
        let suite = "test." + UUID().uuidString
        let prefs = UserDefaults(suiteName: suite)!
        defer { prefs.removePersistentDomain(forName: suite) }
        let root = URL(fileURLWithPath: CommandLine.arguments[1])
        prefs.set(true, forKey: "localControl")
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [OfflineProtocol.self]
        let app = VisualForgeModel(client: AtlasCloudClient(session: URLSession(configuration: config)),
                                   library: LocalLibraryStore(baseDirectory: root),
                                   preferences: prefs, readKey: { "test-only" }, bridgeDirectory: root)
        while !app.localControl { try await Task.sleep(for: .milliseconds(10)) }
        precondition(app.controlStatus == "Listening on this Mac", app.controlStatus)
        let files = (1...4).map { root.appendingPathComponent("output-\($0).png") }
        let png = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=")!
        for file in files { try png.write(to: file) }
        var batch = GenerationRecord(request: try ImageChat().request(message: "Library test"), provider: "Atlas")
        batch.status = .complete
        batch.localPaths = files.map(\.path) + [root.appendingPathComponent("missing.png").path]
        var failed = batch
        failed.status = .failed
        precondition(LibraryOutput.collect([failed]).isEmpty)
        precondition(LibraryOutput.collect([batch, batch]).map(\.path) == files.map(\.path))
        app.selectPreset(ImageModelPreset.grokImagineImage2.id)
        app.promptInput.text = "Keep this draft"
        app.addReferenceFiles([files[3]])
        app.addReferenceFiles([files[2], files[2], files[3], files[0], files[1]])
        let paths = [files[3].path, files[2].path, files[0].path]
        precondition(app.draft.referenceImages.map(\.value) == paths && app.draft.isEditing)
        app.editInForge(batch, output: 1)
        precondition(app.selection == .create && app.promptInput.text.isEmpty && app.libraryEditPath == files[1].path)
        var edit = app.draft
        edit.prompt = "Change the light"
        let request = try edit.request()
        precondition(request.model == "bytedance/seedream-v5.5/edit" && request.referenceImages.map(\.value) == [files[1].path])
        app.restoreForgeDraft()
        precondition(app.draft.referenceImages.map(\.value) == paths && app.promptInput.text == "Keep this draft")
        app.editInForge(batch, output: 4)
        precondition(app.previousForgeDraft == nil && app.promptInput.text == "Keep this draft")
        app.toggleQueue()
        let forgeDraft = app.draft
        var character = CharacterProfile()
        character.name = "Edit test"
        character.step = .portrait
        character.hair = "Short hair"
        let source = ReferenceImage(localURL: files[1])
        let overlay = ReferenceImage(localURL: files[2])
        for studio in [StudioModel.nano, .flare, .sunburst] {
            for key in studio.layerKeys() {
                var edit = character.editDraft(source: source, modelID: studio.rawValue)
                edit.prompt = "Change the marked area"
                edit.layer = EditLayer(sourceID: source.id, key: key, file: overlay)
                let request = try character.editRequest(edit)
                let payload = try AtlasCloudClient.payload(for: request)
                precondition(request.referenceImages == [source] && request.model.hasSuffix("/edit"))
                precondition((payload[key] as? String)?.hasPrefix("data:image/png;base64,") == true)
                let id = app.generate(character: character, characterEdit: edit)!
                let item = app.generations.first { $0.id == id }!
                precondition(item.characterID == character.id && item.characterStep == .portrait &&
                             item.layer == edit.layer && item.characterFolder == character.name)
                app.cancelJob(id)
            }
        }
        var marked = character.editDraft(source: overlay, modelID: ImageModelPreset.seedreamV55.id)
        marked.prompt = "Use the red rectangle"
        let markedRequest = try character.editRequest(marked)
        precondition(markedRequest.referenceImages == [overlay] && markedRequest.layer == nil && app.draft == forgeDraft)
        character.step = .sprites
        let sprite = try character.editRequest(marked)
        precondition(sprite.parameters["background"] == .string("transparent") && sprite.parameters["output_format"] == .string("png"))
        app.promptInput.text = "First"
        let first = app.generate()!
        app.promptInput.text = "Remove me"
        let second = app.generate()!
        app.chatInput.text = "Separate chat"
        let third = app.generate(conversation: app.chat)!
        precondition(app.generate(conversation: app.chat) == nil)
        precondition(app.jobs.map(\.id) == [first, second, third] && !app.isGenerating)
        app.cancelJob(second)
        app.promptInput.text = "Changed draft"
        app.removeReferenceImage(app.draft.referenceImages[0].id)
        precondition(app.jobs.first?.prompt == "First" && app.jobs.first?.referenceImages?.count == 3)
        app.toggleQueue()
        precondition(app.currentGenerationID == first && app.jobs.last?.status == .queued)
        app.toggleQueue()
        for _ in 0..<200 where app.isGenerating { try await Task.sleep(for: .milliseconds(10)) }
        precondition(app.currentGenerationID == nil && app.jobs.map(\.id) == [third])
        app.toggleQueue()
        precondition(app.currentGenerationID == third)
        let fourth = app.generate()!
        app.cancelJob(third)
        for _ in 0..<200 where app.isGenerating { try await Task.sleep(for: .milliseconds(10)) }
        precondition(app.jobs.isEmpty)
        precondition(app.generations.first { $0.id == second }?.status == .cancelled)
        precondition(app.generations.first { $0.id == third }?.status == .cancelled)
        precondition(app.generations.first { $0.id == fourth }?.status == .failed)
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        proc.arguments = ["-I", "Tests/MCP/check.py", root.path]
        try proc.run()
        while proc.isRunning { try await Task.sleep(for: .milliseconds(50)) }
        precondition(proc.terminationStatus == 0)
        let saved = try JSONDecoder().decode([CharacterProfile].self, from: prefs.data(forKey: "characterProfiles")!)
        precondition(saved == app.characters && saved.count == 3 && !app.isGenerating)
        app.localControl = false
        precondition(!FileManager.default.fileExists(atPath: root.appendingPathComponent("app.sock").path))
        app.toggleFavorite(files[2].path)
        let reopened = VisualForgeModel(library: LocalLibraryStore(baseDirectory: root), preferences: prefs, readKey: { nil })
        precondition(reopened.favorites == [files[2].path])
        app.toggleFavorite(files[2].path)
        precondition(app.favorites.isEmpty)
        app.draft = GenerationDraft()
        app.selectPreset(StudioModel.sunburst.rawValue)
        precondition(app.dropReferences(Array(files.prefix(3)), into: .create))
        let original = app.draft.referenceImages
        app.draft.layer = EditLayer(sourceID: original[0].id, key: "mask", file: overlay)
        app.moveReference(original[1].id, to: 0)
        precondition(app.draft.referenceImages == original && app.draft.activeLayer != nil)
        app.moveReference(original[1].id, to: 2)
        precondition(app.draft.referenceImages == [original[0], original[2], original[1]])
        app.draft.layer = nil
        app.moveReference(original[1].id, to: 0)
        precondition(app.draft.referenceImages == [original[1], original[0], original[2]])
        app.characters = [character]
        app.selectedCharacter = character.id.uuidString
        precondition(app.dropReferences([files[3], files[2], files[3]], into: .characters))
        precondition(app.characters[0].extras.map(\.value) == [files[3].path, files[2].path])
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        app.copyImage(files[0].path, to: board)
        precondition(board.data(forType: .tiff) != nil)
        app.pasteImages(from: board, directory: root)
        let pasted = app.characters[0].extras.last!
        precondition(pasted.value.hasPrefix(root.path) && pasted.displayName.hasPrefix("Clipboard-"))
        precondition(NSImage(contentsOfFile: pasted.value) != nil)
        board.clearContents()
        board.writeObjects([files[1] as NSURL])
        app.pasteImages(from: board, directory: root)
        precondition(app.characters[0].extras.last?.value == files[1].path)
        print("Local MCP and reference checks passed")
    }
}
