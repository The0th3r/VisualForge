import AppKit

extension VisualForgeModel {
    func handleTool(_ input: Data) throws -> Data {
        guard localControl, !characterLoadFailed else {
            throw ForgeError.invalidOption("Local control is off or saved profiles could not be read.")
        }
        let call = try JSONDecoder().decode([String: String].self, from: input)
        let tool = call["tool"] ?? ""
        func reply(_ value: Any) throws -> Data { try JSONSerialization.data(withJSONObject: value) }
        func identity(_ p: CharacterProfile) -> [String: String] {
            ["id": p.id.uuidString, "name": p.name, "concept": p.concept, "appearance": p.features,
             "hair": p.hair, "head": p.head, "body": p.body,
             "wardrobe": p.wardrobe, "style": p.style, "model": p.modelID, "step": p.step.rawValue]
        }
        if tool == "list_characters" {
            return try reply(["characters": characters.map { ["id": $0.id.uuidString, "name": $0.name] },
                              "models": ImageChat.models.map(\.id), "spriteModels": SpriteSheet.models.map(\.id)])
        }
        let index = characters.firstIndex { $0.id.uuidString == call["id"]?.uppercased() }
        var p: CharacterProfile
        if let index { p = characters[index] }
        else if ["create_character", "import_card"].contains(tool), call["id"] == nil { p = CharacterProfile() }
        else { throw ForgeError.invalidOption("Unknown character ID. Use list_characters.") }
        let records = generations.filter { $0.characterID == p.id }
        func save() {
            if let index { characters[index] = p } else { characters.append(p) }
            selectedCharacter = p.id.uuidString
            selection = .characters
        }
        switch tool {
        case "get_character":
            let items = records.map { item -> [String: Any] in
                let approved = p.approved.values.contains(item.id)
                let selected = item.characterStep.flatMap { p.approvedOutputs?[$0] } ?? 0
                let path = approved && item.localPaths.indices.contains(selected) ? item.localPaths[selected] : item.primaryPath
                return ["id": item.id.uuidString, "step": item.characterStep?.rawValue ?? "",
                        "status": item.status.rawValue, "path": path ?? "", "outputs": item.localPaths,
                        "approved": approved ? "yes" : "no"]
            }
            return try reply(["identity": identity(p), "images": items])
        case "create_character", "update_character", "import_card":
            guard tool == "update_character" || index == nil else { throw ForgeError.invalidOption("Use update_character.") }
            p.name = call["name"] ?? p.name
            p.concept = call["concept"] ?? p.concept
            p.features = call["appearance"] ?? p.features
            if let hair = call["hair"] { p.hair = hair }
            if let head = call["head"] { p.head = head }
            if let body = call["body"] { p.body = body }
            p.wardrobe = call["wardrobe"] ?? p.wardrobe
            p.style = call["style"] ?? p.style
            guard !p.title.isEmpty, !characters.contains(where: {
                $0.id != p.id && $0.title.caseInsensitiveCompare(p.title) == .orderedSame
            }) else { throw ForgeError.invalidOption("Choose a unique character name or update the existing ID.") }
            p.step = .identity
            save()
            return try reply(identity(p))
        case "approve_image", "export_marinara":
            guard let number = Int(call["output"] ?? "1"), number > 0,
                  var record = records.first(where: { $0.id.uuidString == call["image"]?.uppercased() }),
                  let step = record.characterStep, record.status == .complete, record.localPaths.indices.contains(number - 1),
                  FileManager.default.isReadableFile(atPath: record.localPaths[number - 1]) else {
                throw ForgeError.invalidOption("Choose a completed image belonging to this character.")
            }
            p.step = step
            if tool == "approve_image" {
                guard !step.marinara else { throw ForgeError.invalidOption("Use export_marinara for this image.") }
                p.approve(record, output: number - 1)
                save()
                return try reply(identity(p))
            }
            guard step.marinara, exportReview == nil, let target = call["target"],
                  let owner = call["owner"], ["character", "persona"].contains(owner),
                  target.range(of: "^[a-zA-Z0-9_-]+$", options: .regularExpression) != nil else {
                throw ForgeError.invalidOption("Choose an avatar, reference or sprite sheet and a valid destination. Close any previous review.")
            }
            p.exportToPersona = owner == "persona"
            if owner == "persona" { p.personaID = target } else { p.marinaraID = target }
            if let sheet = record.spriteSheet { p.spriteSheet = sheet }
            save()
            record.localPaths = [record.localPaths[number - 1]]
            exportReview = record
            NSApp.activate(ignoringOtherApps: true)
            return try reply(["status": "Awaiting destination review and confirmation in Visual Forge. No upload yet."])
        case "prepare_generation", "generate_image":
            guard let step = CharacterStep(rawValue: call["step"] ?? ""), step != .identity else {
                throw ForgeError.invalidOption("Choose a generation step.")
            }
            p.step = step
            if let model = call["model"] { p.activeModel = model }
            if let direction = call["direction"] {
                if direction.isEmpty { p.resetDirection() } else { p.direction = direction }
            }
            if step == .sprites, let kind = call["kind"] {
                guard let type = SpriteSheet.Kind(rawValue: kind) else { throw ForgeError.invalidOption("Invalid sprite kind.") }
                p.sheetSettings = SpriteSheet(kind: type, count: Int(call["count"] ?? "6") ?? 0,
                    custom: call["labels"] ?? (type == .talking ? "neutral" : ""))
            }
            let request = try p.request(records: generations)
            if tool == "prepare_generation" {
                save()
                return try reply(["model": request.model, "prompt": request.prompt,
                                  "parameters": try JSONSerialization.jsonObject(with: JSONEncoder().encode(request.parameters)),
                                  "references": p.referenceNames])
            }
            guard hasAPIKey else { throw ForgeError.missingAPIKey }
            let alert = NSAlert()
            alert.messageText = "Allow paid \(step.rawValue) generation for \(p.title)?"
            alert.informativeText = "\(settings.providerName) · \(request.model)\n\(p.generationDraft(records: generations).outputCount) output image(s) · \(request.referenceImages.count) reference image(s)\n\n" + String(request.prompt.prefix(650))
            alert.addButton(withTitle: "Cancel")
            alert.addButton(withTitle: queueing ? "Add to queue" : "Generate")
            NSApp.activate(ignoringOtherApps: true)
            guard alert.runModal() == .alertSecondButtonReturn, localControl else {
                throw ForgeError.invalidOption("Generation cancelled.")
            }
            guard let id = generate(character: p) else { throw ForgeError.invalidOption("Generation did not start.") }
            return try reply(["image": id.uuidString, "status": currentGenerationID == id ? "submitted" : "queued"])
        default: throw ForgeError.invalidOption("Unknown tool.")
        }
    }
}
