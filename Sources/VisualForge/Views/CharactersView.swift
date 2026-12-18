import UniformTypeIdentifiers
import SwiftUI

struct PromptPresets: View {
    let input: PromptInputModel
    @AppStorage("savedPromptPresets") private var data = Data()
    @State private var naming = false
    @State private var name = ""
    private var saved: [String: String] {
        (try? JSONDecoder().decode([String: String].self, from: data)) ?? [:]
    }

    var body: some View {
        Menu {
            ForEach(CharacterStep.allCases.dropFirst().filter { $0 != .sprites }) { step in
                Button(step.rawValue) { append(step.instruction) }
            }
            Divider()
            ForEach(saved.keys.sorted(), id: \.self) { key in
                Button(key) { append(saved[key] ?? "") }
            }
            Button("Save current prompt…") { name = ""; naming = true }
            if !saved.isEmpty {
                Menu("Remove saved preset") {
                    ForEach(saved.keys.sorted(), id: \.self) { key in
                        Button(key, role: .destructive) { save(key, nil) }
                    }
                }
            }
        } label: { Label("Prompt presets", systemImage: "text.badge.plus") }
        .fixedSize()
        .alert("Save current prompt", isPresented: $naming) {
            TextField("Preset name", text: $name)
            Button("Save") { save(name.trimmingCharacters(in: .whitespacesAndNewlines), input.text) }
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                          input.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                          saved[name.trimmingCharacters(in: .whitespacesAndNewlines)] != nil)
            Button("Cancel", role: .cancel) {}
        } message: { Text("Choose a unique name for this prompt. Saved presets are shared between Forge and Chat.") }
    }

    private func append(_ text: String) {
        input.text += (input.text.isEmpty ? "" : "\n") + text
    }

    private func save(_ key: String, _ text: String?) {
        var items = saved
        items[key] = text
        if let encoded = try? JSONEncoder().encode(items) { data = encoded }
    }
}

struct CharactersView: View {
    @EnvironmentObject private var model: VisualForgeModel
    private var profiles: [CharacterProfile] {
        get { model.characters }
        nonmutating set { model.characters = newValue }
    }
    private var selected: String {
        get { model.selectedCharacter }
        nonmutating set { model.selectedCharacter = newValue }
    }
    private var loadFailed: Bool { model.characterLoadFailed }
    @State private var removing = false

    private var index: Int? { profiles.firstIndex { $0.id.uuidString == selected } ?? profiles.indices.first }

    var body: some View {
        VStack(spacing: 18) {
            HStack {
                Text("Characters").font(.title.bold())
                Spacer()
                if let index {
                    Menu {
                        ForEach(profiles) { item in
                            Button(item.title.isEmpty ? "Untitled" : item.title) { selected = item.id.uuidString }
                        }
                    } label: {
                        Text(profiles[index].title.isEmpty ? "Untitled" : profiles[index].title).lineLimit(1)
                    }.frame(maxWidth: 240)
                    Button { removing = true } label: { Image(systemName: "trash") }
                        .help("Remove character profile").disabled(model.jobs.contains { $0.characterID == profiles[index].id })
                }
                Button {
                    let profile = CharacterProfile()
                    profiles.append(profile)
                    selected = profile.id.uuidString
                } label: { Label("New character", systemImage: "plus") }
                    .buttonStyle(SecondaryForgeButtonStyle()).disabled(loadFailed)
            }
            if let index {
                let item = profiles[index]
                CharacterWorkspace(profile: Binding(
                    get: { profiles.first(where: { $0.id == item.id }) ?? item },
                    set: { updated in
                        if let position = profiles.firstIndex(where: { $0.id == updated.id }) {
                            profiles[position] = updated
                        }
                    }
                )).id(item.id)
            } else {
                ContentUnavailableView(loadFailed ? "Could not read saved characters" : "Create your first character",
                    systemImage: "person.crop.rectangle.stack",
                    description: Text(loadFailed ? "Your saved profiles have been preserved." : "Choose New character to start with a name, a look and a style."))
            }
        }
        .padding(24)
        .foregroundStyle(ForgePalette.text)
        .alert("Remove this character profile?", isPresented: $removing) {
            Button("Remove", role: .destructive) {
                if let index { profiles.remove(at: index) }
                selected = profiles.first?.id.uuidString ?? ""
            }
            Button("Cancel", role: .cancel) {}
        } message: { Text("The character details and approvals will be removed. Generated images stay in the Library.") }
    }
}

private struct CharacterWorkspace: View {
    @EnvironmentObject private var model: VisualForgeModel
    @Binding var profile: CharacterProfile
    @State private var viewing: UUID?
    @State private var outputIndex: Int?
    @State private var showSettings = false
    @State private var editing: ReferenceImage?
    @State private var exporting: GenerationRecord?
    private var attempts: [GenerationRecord] {
        model.generations.filter {
            $0.characterID == profile.id && $0.characterStep == profile.step &&
            (profile.step != .sprites || $0.spriteSheet == profile.sheetSettings)
        }
    }
    private var current: GenerationRecord? {
        attempts.first { $0.id == viewing } ?? attempts.first
    }
    private func available(_ step: CharacterStep) -> Bool {
        step == .identity || (profile.ready && step.sources.allSatisfy {
            profile.approvedRecord($0, in: model.generations) != nil
        })
    }

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                ForEach(Array(CharacterStep.allCases.filter { !$0.marinara }.enumerated()), id: \.element) { index, step in
                    Button { profile.step = step } label: {
                        HStack(spacing: 6) {
                            if profile.approvedRecord(step, in: model.generations) != nil {
                                Image(systemName: "checkmark.circle.fill").foregroundStyle(ForgePalette.success)
                            } else { Text(String(index+1)).foregroundStyle(ForgePalette.gold) }
                            Text(step.rawValue)
                        }
                        .font(.system(size: 12, weight: .semibold))
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .background(ForgePalette.violet.opacity(profile.step == step ? 0.35 : 0.07), in: Capsule())
                    }.buttonStyle(.plain).disabled(!available(step)).opacity(available(step) ? 1 : 0.45)
                }
            }
            HStack {
                Label("Marinara", systemImage: "square.and.arrow.up").font(.headline)
                ForEach(CharacterStep.allCases.filter(\.marinara)) { step in
                    Button {
                        profile.step = step
                    } label: {
                        Text(step.rawValue).frame(maxWidth: .infinity, minHeight: 30)
                            .background(ForgePalette.violet.opacity(profile.step == step ? 0.35 : 0.07), in: Capsule())
                    }.buttonStyle(.plain)
                    .disabled(!profile.ready)
                    .help("Requires a selected " + (step.sources.first?.rawValue ?? "") + " image")
                }
            }
            HStack(alignment: .top, spacing: 18) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if profile.step == .identity { identity } else { controls }
                    }.forgePanel(padding: 18)
                }.frame(width: 336)
                VStack(spacing: 12) {
                    if profile.step == .identity {
                        ScrollView { referenceBoard }
                    } else {
                        preview
                    }
                }.frame(maxWidth: .infinity, maxHeight: .infinity).forgePanel(padding: 16)
            }
        }
        .onChange(of: profile.step) {
            viewing = profile.approved[profile.step]
        }
        .onChange(of: current?.id) { outputIndex = nil }
        .sheet(item: $editing) { source in
            CharacterImageEditor(profile: profile, source: source) { id in
                viewing = id
                outputIndex = nil
            }
        }
        .sheet(item: $exporting) { record in
            MarinaraExportView(profile: $profile, record: record)
        }
    }

    private var identity: some View {
        Group {
            ForgeFieldLabel(title: "Character name")
            TextField("Name", text: $profile.name).forgeField()
            ForgeFieldLabel(title: "Concept")
            TextField("Role, personality, age, setting…", text: $profile.concept, axis: .vertical)
                .lineLimit(2...5).forgeField(multiline: true)
            ForgeFieldLabel(title: "Hair")
            TextField("Color, length, texture, hairstyle…", text: $profile.hair, axis: .vertical)
                .lineLimit(2...5).forgeField(multiline: true)
            ForgeFieldLabel(title: "Head")
            TextField("Face shape, eyes, ears, facial markings…", text: $profile.head, axis: .vertical)
                .lineLimit(3...7).forgeField(multiline: true)
            ForgeFieldLabel(title: "Body")
            TextField("Height, build, proportions, scars, tail…", text: $profile.body, axis: .vertical)
                .lineLimit(3...7).forgeField(multiline: true)
            if !profile.features.isEmpty {
                ForgeFieldLabel(title: "Combined appearance", detail: "Existing text")
                TextField("Combined description", text: $profile.features, axis: .vertical)
                    .lineLimit(3...7).forgeField(multiline: true)
                Text("Kept for compatibility. By default this text is omitted once Hair, Head and Body are filled in.")
                    .font(.caption).foregroundStyle(ForgePalette.muted)
            }
            ForgeFieldLabel(title: "Wardrobe")
            TextField("Clothes, colors, accessories…", text: $profile.wardrobe, axis: .vertical)
                .lineLimit(2...5).forgeField(multiline: true)
            ForgeFieldLabel(title: "Visual style")
            TextField("Art direction", text: $profile.style).forgeField()
            Text("Enter a name and a concept or appearance. Changes apply to future generations.")
                .font(.caption).foregroundStyle(ForgePalette.muted)
            Button("Continue to portrait") { profile.step = .portrait }
                .buttonStyle(PrimaryForgeButtonStyle()).disabled(!profile.ready)
        }
    }

    private var shot: GenerationDraft { profile.generationDraft(records: model.generations) }

    private var modelSettings: some View {
        let key = profile.settingsKey
        let draft = Binding<GenerationDraft>(
            get: { shot },
            set: { if profile.settingsKey == key { profile.saveSettings($0) } }
        )
        return DisclosureGroup(isExpanded: $showSettings) {
            VStack(alignment: .leading, spacing: 16) {
                if let preset = shot.selectedPreset {
                    PresetSettings(preset: preset, draft: draft, sprite: profile.step == .sprites)
                    if shot.supportsSeedControl {
                        SeedControlsView(mode: draft.seedMode, seed: draft.seed, isSupported: true,
                                         isCustomModel: false, validationMessage: shot.seedValidationMessage)
                    }
                    AdvancedSettings(draft: draft)
                    Button("Reset settings for this step") { profile.resetSettings() }
                        .disabled(!profile.hasCustomSettings)
                }
            }.padding(.top, 10).id(key)
        } label: {
            HStack {
                Label("Model settings", systemImage: "slider.horizontal.3").font(.headline)
                Spacer()
                Text("\(shot.outputCount) \(shot.outputCount == 1 ? "image" : "images")")
                    .font(.caption).foregroundStyle(ForgePalette.muted)
            }
        }
    }

    private var promptControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForgeFieldLabel(title: "Prompt sections", detail: profile.step.rawValue)
            ForEach(CharacterPromptPart.allCases, id: \.self) { part in
                let blank = profile[keyPath: part.field].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                if !blank || part != .legacy {
                    Toggle(isOn: Binding(get: { !blank && profile.promptParts.contains(part) }, set: { enabled in
                        var parts = profile.promptParts
                        if enabled { parts.insert(part) } else { parts.remove(part) }
                        profile.promptParts = parts
                    })) {
                        Text(part.rawValue + (blank ? " · empty" : ""))
                    }.disabled(blank)
                }
            }
            Button("Reset sections for this step") { profile.resetParts() }
                .font(.caption)
            Text("Unchecked text stays in Identity. Approved images and consistency locks still apply.")
                .font(.caption).foregroundStyle(ForgePalette.muted)
        }
    }

    private var consistencyControls: some View {
        DisclosureGroup("Consistency locks") {
            VStack(alignment: .leading, spacing: 9) {
                Text("Choose what should stay consistent across shots. Unlocked traits can change through Direction. The model may still vary details.")
                    .font(.caption).foregroundStyle(ForgePalette.muted)
                ForEach(profile.availableTraits, id: \.self) { trait in
                    let locked = profile.locks.contains(trait)
                    Button {
                        var next = profile.locks
                        if locked { next.remove(trait) } else { next.insert(trait) }
                        profile.locks = next
                    } label: {
                        HStack {
                            Image(systemName: locked ? "lock.fill" : "lock.open")
                                .foregroundStyle(locked ? ForgePalette.gold : ForgePalette.muted)
                            Text(trait.rawValue)
                            Spacer()
                            Text(locked ? "Locked" : "Free").font(.caption)
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
                Button("Restore defaults") { profile.consistency = nil }.disabled(profile.consistency == nil)
            }.padding(.top, 8)
        }
    }

    private var controls: some View {
        Group {
            Text(profile.title).font(.title3.bold())
            if profile.step == .sprites {
                SpriteSettings(sheet: $profile.sheetSettings)
                let saved = savedSheets
                if !saved.isEmpty {
                    Menu("Previous sheets") {
                        ForEach(saved.indices, id: \.self) { index in
                            let sheet = saved[index]
                            Button(sheet.kind.rawValue + " · " + sheet.grid + (sheet.custom.isEmpty ? "" : " · " + sheet.custom)) {
                                profile.sheetSettings = sheet
                                viewing = nil
                            }
                        }
                    }
                }
            }
            if profile.step == .reference {
                Picker("Layout", selection: Binding(get: { profile.isDossier }, set: { profile.cinematicDossier = $0 })) {
                    Text("Standard").tag(false)
                    Text("Cinematic Dossier").tag(true)
                }
                if profile.isDossier, let url = CharacterProfile.layoutURL {
                    CachedLocalImage(path: url.path, maximumPixelSize: 640)
                        .scaledToFit().frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    Text("One 16:9 sheet with captions. The layout is sent last. Check quality and size under Model settings before generating.")
                        .font(.caption).foregroundStyle(ForgePalette.muted)
                }
            }
            Picker("Model", selection: $profile.activeModel) {
                ForEach(profile.models) { Text($0.displayName).tag($0.id) }
            }
            modelSettings
            promptControls
            consistencyControls
            if let capability = shot.selectedPreset?.capabilities.referenceImages {
                CharacterReferences(profile: $profile, capability: capability)
                    .id(profile.settingsKey)
            }
            if !profile.sources.isEmpty {
                ForgeFieldLabel(title: "Approved references")
                HStack {
                    ForEach(profile.sources) { stage in
                        Button { profile.step = stage } label: {
                            VStack {
                                if let path = profile.approvedPath(stage, in: model.generations) {
                                    CachedLocalImage(path: path, maximumPixelSize: 200).scaledToFit().frame(height: 76).inspectImage(path)
                                }
                                Text(stage.rawValue).font(.caption)
                            }
                        }.buttonStyle(.plain)
                    }
                }
            }
            ForgeFieldLabel(title: "Direction", detail: profile.step.rawValue)
            TextField("Describe this shot", text: $profile.direction, axis: .vertical).lineLimit(4...9).forgeField(multiline: true)
            if profile.isDossier {
                Button("Restore dossier direction") { profile.resetDirection() }
                    .disabled(profile.direction == profile.defaultDirection)
            }
            if let issue = profile.referenceIssue {
                Text(issue).font(.caption).foregroundStyle(ForgePalette.gold)
            }
            DisclosureGroup("Full prompt") {
                Text(profile.prompt).font(.caption).textSelection(.enabled).padding(.top, 6)
            }
            if model.currentGeneration?.characterID == profile.id {
                Button("Cancel generation") { model.cancelCurrentGeneration() }
            }
            if profile.sources.allSatisfy({ profile.approvedPath($0, in: model.generations) != nil }) {
                Button {
                    viewing = nil
                    model.generate(character: profile)
                } label: {
                    Label((model.queueing ? "Queue " : "Generate ") + profile.step.rawValue.lowercased(), systemImage: "sparkles")
                        .frame(maxWidth: .infinity)
                }.buttonStyle(PrimaryForgeButtonStyle())
                .disabled(profile.referenceIssue != nil || shot.seedValidationMessage != nil || (profile.step == .sprites && (try? profile.sheetSettings.validatedNames()) == nil))
                if !showSettings, let error = shot.seedValidationMessage {
                    Text(error).font(.caption).foregroundStyle(ForgePalette.gold)
                }
                Text("Sends one request to \(model.settings.providerName). Saves to Characters/\(profile.folderName(in: model.generations)) in your output folder.")
                    .font(.caption).foregroundStyle(ForgePalette.muted)
            } else {
                Text("First select the required images in " + profile.sources.map(\.rawValue).joined(separator: " and ") + ".").foregroundStyle(ForgePalette.gold)
            }
        }
    }

    private var savedSheets: [SpriteSheet] {
        var saved: [SpriteSheet] = []
        for item in model.generations where item.characterID == profile.id && item.status == .complete {
            if let sheet = item.spriteSheet, !saved.contains(sheet) { saved.append(sheet) }
        }
        return saved
    }

    private var referenceBoard: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 14) {
            ForEach(CharacterStep.allCases.dropFirst().filter { !$0.marinara }) { stage in
                Button { profile.step = stage } label: {
                    VStack {
                        if let path = profile.approvedPath(stage, in: model.generations) {
                            CachedLocalImage(path: path, maximumPixelSize: 500).scaledToFit().frame(height: 152)
                        } else {
                            Image(systemName: stage == .portrait ? "person.crop.circle" : stage == .figure ? "figure.stand" : stage == .sheet ? "person.3" : "photo")
                                .font(.largeTitle).foregroundStyle(ForgePalette.violet).frame(height: 152)
                        }
                        Text(stage.rawValue).font(.headline)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 10)
                    .background(Color.black.opacity(0.18), in: RoundedRectangle(cornerRadius: 12))
                }.buttonStyle(.plain).disabled(!available(stage))
            }
        }
    }

    @ViewBuilder private var preview: some View {
        if let current {
            if !current.localPaths.isEmpty {
                let approved = profile.approved[profile.step] == current.id
                let selected = approved ? (profile.approvedOutputs?[profile.step] ?? 0) : 0
                let index = min(outputIndex ?? selected, current.localPaths.count - 1)
                let path = current.localPaths[index]
                let chosen = approved && index == selected
                if current.localPaths.count > 1 {
                    Picker("Image", selection: Binding(get: { index }, set: { outputIndex = $0 })) {
                        ForEach(current.localPaths.indices, id: \.self) { i in
                            Text("\(i + 1)" + (approved && selected == i ? " ✓" : "")).tag(i)
                        }
                    }.pickerStyle(.segmented)
                }
                CachedLocalImage(path: path, maximumPixelSize: 1400)
                    .scaledToFit().frame(maxWidth: .infinity, maxHeight: .infinity)
                    .outputActions(path)
                if profile.step.marinara {
                    Button {
                        var output = current
                        output.localPaths = [path]
                        exporting = output
                    } label: {
                        Label("Review & export to Marinara…", systemImage: "square.and.arrow.up")
                    }.buttonStyle(PrimaryForgeButtonStyle())
                }
                if !profile.step.marinara {
                    Button(chosen ? "Selected ✓" : "Use this image") {
                        profile.approve(current, output: index)
                    }.buttonStyle(PrimaryForgeButtonStyle()).disabled(chosen)
                }
                HStack {
                    FavoriteButton(path: path)
                    Button { editing = ReferenceImage(localURL: URL(fileURLWithPath: path)) } label: {
                        Label("Edit image", systemImage: "pencil.and.outline")
                    }.buttonStyle(SecondaryForgeButtonStyle())
                    CompareButton(record: current, path: path, iconOnly: true)
                    Button("Edit in Chat") { model.newChat(path: path) }
                    Button("Show in Finder") { model.reveal(current) }
                }
            } else {
                Spacer()
                StatusPill(status: current.status)
                if let error = current.errorMessage { Text(error).font(.caption).textSelection(.enabled) }
                Spacer()
            }
            ScrollView(.horizontal) {
                HStack {
                    ForEach(attempts) { item in
                        Button { viewing = item.id; outputIndex = nil } label: {
                            Group {
                                if let path = item.primaryPath {
                                    CachedLocalImage(path: path, maximumPixelSize: 160).scaledToFit()
                                } else { Image(systemName: item.status.symbol) }
                            }
                            .frame(width: 62, height: 62)
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(item.id == current.id ? ForgePalette.ember : ForgePalette.line, lineWidth: 2))
                        }.buttonStyle(.plain).help(item.prompt)
                    }
                }.padding(3)
            }.frame(height: 76)
        } else {
            ContentUnavailableView(profile.step.rawValue, systemImage: "photo.on.rectangle",
                description: Text(profile.step.marinara ? "Generate an image to review and export to a Marinara character or persona." : "Generate a version, then select the image you want to keep on the character board."))
        }
    }
}


private struct CharacterReferences: View {
    @EnvironmentObject private var model: VisualForgeModel
    @Binding var profile: CharacterProfile
    let capability: ReferenceImageCapability
    @State private var library = false


    private var existing: [ReferenceImage] {
        profile.sources.compactMap { stage in
            profile.approvedPath(stage, in: model.generations).map { ReferenceImage(localURL: URL(fileURLWithPath: $0)) }
        } + profile.extras
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForgeFieldLabel(title: "Add references", detail: "\(profile.referenceCount) / \(capability.maximumCount) slots")
            HStack {
                Button { library = true } label: { Label("Library", systemImage: "photo.stack") }
                Button { chooseFiles() } label: { Label("Files…", systemImage: "folder") }
                Button("Paste") { model.pasteImages() }
            }.disabled(profile.referenceCount >= capability.maximumCount)
            Text("Drop files or ⌘V. Drag to reorder added images. Space previews a selected image. Required slots stay fixed.")
                .font(.caption).foregroundStyle(ForgePalette.muted)
            ForEach(Array(profile.extras.enumerated()), id: \.element.id) { index, image in
                HStack {
                    Text(profile.referenceLabel(profile.sources.count + index)).font(.caption.monospacedDigit())
                    CachedLocalImage(path: image.value, maximumPixelSize: 160)
                        .scaledToFit().frame(width: 50, height: 50)
                    Text(image.displayName).lineLimit(1).truncationMode(.middle).help(image.value)
                    Spacer()
                    Button {
                        profile.extras.removeAll { $0.id == image.id }
                    } label: { Image(systemName: "xmark.circle") }
                        .buttonStyle(.plain).help("Remove reference")
                }
                .reorderReference(image, index: index, primary: profile.sources.isEmpty) { id, position in
                    profile.extras.moveReference(id, to: position)
                }
            }
        }
        .referenceTarget()
        .sheet(isPresented: $library) {
            LibraryReferencePicker(capability: capability, characterReferences: existing,
                reservedSlots: profile.referenceCount - existing.count, addToCharacter: add)
        }
    }

    private func chooseFiles() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = ReferenceImage.supportedExtensions.compactMap { UTType(filenameExtension: $0) }
        if panel.runModal() == .OK { add(panel.urls) }
    }

    private func add(_ urls: [URL]) {
        model.addCharacterFiles(urls, to: profile.id)
    }
}
