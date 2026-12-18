import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct CreateView: View {
    @EnvironmentObject private var model: VisualForgeModel
    @State private var showsLibrary = false
    @State private var showsReferenceURLField = false
    @State private var referenceURL = ""
    @State private var referenceForMarkup: ReferenceImage?

    var body: some View {
        VStack(spacing: 0) {
            workspaceHeader
            ScrollView {
                HStack(alignment: .top, spacing: 18) {
                    configurationPanel
                        .frame(minWidth: 390, idealWidth: 430, maxWidth: 480)
                    previewPanel
                        .frame(minWidth: 420, maxWidth: .infinity)
                }
                .padding(.horizontal, 26)
                .padding(.bottom, 26)
            }
            .scrollIndicators(.hidden)
        }
        .sheet(isPresented: $showsLibrary) {
            if let capability = model.draft.selectedPreset?.capabilities.referenceImages {
                LibraryReferencePicker(capability: capability)
                    .environmentObject(model)
            }
        }
        .sheet(item: $referenceForMarkup) { reference in
            ReferenceMarkupEditorView(reference: reference)
                .environmentObject(model)
        }
    }

    private var workspaceHeader: some View {
        HStack(alignment: .center) {
            SectionHeading(
                eyebrow: "Generation workspace",
                title: "Shape an idea. Strike the forge.",
                subtitle: "Atlas Cloud renders it; Visual Forge keeps the original on your Mac."
            )
            Spacer()
            ConnectionPill(connected: model.hasAPIKey)
        }
        .padding(.horizontal, 28)
        .padding(.top, 28)
        .padding(.bottom, 20)
    }

    private var configurationPanel: some View {
        VStack(alignment: .leading, spacing: 19) {
            blueprintHeader
            if model.previousForgeDraft != nil {
                Button { model.restoreForgeDraft() } label: {
                    Label("Restore previous Forge draft", systemImage: "arrow.uturn.backward")
                }.font(.caption).help("Replace this edit with your previous prompt, references and settings")
            }
            PromptPresets(input: model.promptInput)
            PromptEditorView(
                input: model.promptInput,
                recommendedWordLimit: model.draft.selectedPreset?.capabilities.promptRecommendedWordLimit,
                maximumCharacters: model.draft.selectedPreset?.capabilities.promptMaximumCharacters,
                placeholder: model.draft.isEditing
                    ? "Describe what to change in the reference image…"
                    : "Describe the scene, composition, light, texture, and mood…"
            )
            modelSelector
            if let preset = model.draft.selectedPreset {
                presetOverview(preset)
                if let capability = preset.capabilities.referenceImages {
                    referenceImageControls(capability)
                }
                PresetSettings(preset: preset, draft: $model.draft)
            } else {
                customModelControls
            }
            SeedControlsView(
                mode: $model.draft.seedMode,
                seed: $model.draft.seed,
                isSupported: model.draft.supportsSeedControl,
                isCustomModel: model.draft.selectedPreset == nil,
                validationMessage: model.draft.seedValidationMessage
            )
            AdvancedSettings(draft: $model.draft)
            GenerationActionsView(promptInput: model.promptInput)
        }
        .forgePanel(padding: 20)
    }

    private var blueprintHeader: some View {
        HStack {
            Label("Blueprint", systemImage: "slider.horizontal.3")
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(ForgePalette.text)
            Spacer()
            Text(model.draft.isEditing ? "IMAGE → IMAGE" : "TEXT → IMAGE")
                .font(.system(size: 9, weight: .heavy, design: .rounded))
                .tracking(1.2)
                .foregroundStyle(ForgePalette.violet)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(ForgePalette.violet.opacity(0.12), in: Capsule())
        }
    }

    private var modelSelector: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForgeFieldLabel(title: "Model preset", detail: "capability-aware")
            Menu {
                ForEach(ImageModelCatalog.presets) { preset in
                    Button {
                        model.selectPreset(preset.id)
                    } label: {
                        if model.draft.selectedPresetID == preset.id {
                            Label("\(preset.maker) · \(preset.displayName)", systemImage: "checkmark")
                        } else {
                            Text("\(preset.maker) · \(preset.displayName)")
                        }
                    }
                }
                Divider()
                Button {
                    model.selectPreset(ImageModelCatalog.customSelectionID)
                } label: {
                    if model.draft.selectedPresetID == ImageModelCatalog.customSelectionID {
                        Label("Custom model", systemImage: "checkmark")
                    } else {
                        Text("Custom model")
                    }
                }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "cube.transparent.fill")
                        .foregroundStyle(ForgePalette.electricBlue)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(model.draft.selectedPreset?.displayName ?? "Custom model")
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(ForgePalette.text)
                        Text(model.draft.selectedPreset?.maker ?? "Manual Atlas model ID")
                            .font(.system(size: 10, weight: .medium, design: .rounded))
                            .foregroundStyle(ForgePalette.muted)
                    }
                    Spacer()
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(ForgePalette.muted)
                }
                .padding(.horizontal, 12)
                .frame(height: 48)
                .background(Color.black.opacity(0.22), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(ForgePalette.line, lineWidth: 1)
                )
            }
            .menuStyle(.borderlessButton)
            .buttonStyle(.plain)
        }
    }

    private func presetOverview(_ preset: ImageModelPreset) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                modelTag(preset.maker.uppercased(), color: ForgePalette.violet)
                let outputCount = model.draft.outputCount
                modelTag("\(outputCount) \(outputCount == 1 ? "IMAGE" : "IMAGES")", color: ForgePalette.electricBlue)
                modelTag(preset.resolutionSummary, color: ForgePalette.gold)
                modelTag(model.draft.isEditing ? "EDIT" : "TEXT", color: model.draft.isEditing ? ForgePalette.ember : ForgePalette.success)
            }
            Text(model.draft.isEditing ? preset.capabilities.referenceImages?.editSummary ?? preset.summary : preset.summary)
                .font(.system(size: 11, design: .rounded))
                .foregroundStyle(ForgePalette.muted)
                .lineSpacing(3)
            HStack(spacing: 6) {
                Image(systemName: "arrow.triangle.branch")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(model.draft.isEditing ? ForgePalette.ember : ForgePalette.success)
                Text(model.draft.routedModelID)
            }
                .font(.system(size: 9, weight: .medium, design: .monospaced))
                .foregroundStyle(ForgePalette.text.opacity(0.64))
                .textSelection(.enabled)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ForgePalette.violet.opacity(0.075), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .stroke(ForgePalette.violet.opacity(0.22), lineWidth: 1)
        )
    }

    private func referenceImageControls(_ capability: ReferenceImageCapability) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            ForgeFieldLabel(
                title: "Reference images",
                detail: "\(model.draft.referenceImages.count) / \(capability.maximumCount) · auto-route"
            )

            if model.draft.referenceImages.isEmpty {
                VStack(spacing: 11) {
                    HStack(spacing: 10) {
                        Image(systemName: "photo.on.rectangle.angled")
                            .font(.system(size: 19, weight: .semibold))
                            .foregroundStyle(ForgePalette.violet)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Optional references")
                                .font(.system(size: 12, weight: .bold, design: .rounded))
                                .foregroundStyle(ForgePalette.text)
                            Text("Add one to switch this request to image editing.")
                                .font(.system(size: 10, design: .rounded))
                                .foregroundStyle(ForgePalette.muted)
                        }
                        Spacer()
                    }
                }
                .padding(12)
                .background(Color.black.opacity(0.17), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .stroke(ForgePalette.violet.opacity(0.26), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                )
            } else {
                ScrollView(.horizontal) {
                    HStack(spacing: 9) {
                        ForEach(Array(model.draft.referenceImages.enumerated()), id: \.element.id) { index, reference in
                            referenceImageTile(reference, index: index, capability: capability)
                        }
                        if model.draft.referenceImages.count < capability.maximumCount {
                            Button {
                                chooseReferenceImages()
                            } label: {
                                VStack(spacing: 5) {
                                    Image(systemName: "plus")
                                        .font(.system(size: 14, weight: .bold))
                                    Text("ADD")
                                        .font(.system(size: 8, weight: .heavy, design: .rounded))
                                }
                                .foregroundStyle(ForgePalette.muted)
                                .frame(width: 68, height: 68)
                                .background(Color.black.opacity(0.17), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .stroke(ForgePalette.line, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                                )
                            }
                            .buttonStyle(.plain)
                            .help("Add local reference images")
                        }
                    }
                }
                .scrollIndicators(.hidden)

                HStack(spacing: 8) {
                    Label("EDIT ROUTE", systemImage: "wand.and.rays")
                        .font(.system(size: 9, weight: .heavy, design: .rounded))
                        .foregroundStyle(ForgePalette.ember)
                    Text(referenceCostSummary(capability))
                        .font(.system(size: 9, weight: .medium, design: .rounded))
                        .foregroundStyle(ForgePalette.muted)
                    Spacer()
                }

                Label("Use the pencil on a reference to mark exact edit regions.", systemImage: "pencil.tip.crop.circle")
                    .font(.system(size: 9, weight: .medium, design: .rounded))
                    .foregroundStyle(ForgePalette.muted)

                if let promptReferenceHint = capability.promptReferenceHint {
                    Label(promptReferenceHint, systemImage: "text.bubble.fill")
                        .font(.system(size: 9, weight: .medium, design: .rounded))
                        .foregroundStyle(ForgePalette.electricBlue)
                }
            }

            referenceAddButtons(capability)
            HStack {
                Button("Paste Image") { model.pasteImages() }
                    .disabled(model.draft.referenceImages.count >= capability.maximumCount)
                Text("Drop files or ⌘V · Drag to reorder · Space to preview")
                    .font(.caption2).foregroundStyle(ForgePalette.muted)
            }
            if showsReferenceURLField {
                HStack(spacing: 8) {
                    TextField("https://example.com/reference.png", text: $referenceURL)
                        .forgeField()
                        .font(.system(size: 10, design: .monospaced))
                        .onSubmit { addReferenceURL() }
                    Button("Add") { addReferenceURL() }
                        .buttonStyle(SecondaryForgeButtonStyle())
                        .disabled(referenceURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }

            Text("Accepted: \(capability.supportedFormats). Local files are sent as Base64 data URLs.")
                .font(.system(size: 9, design: .rounded))
                .foregroundStyle(ForgePalette.muted.opacity(0.82))
                .lineSpacing(2)
        }.referenceTarget()
    }

    private func referenceAddButtons(_ capability: ReferenceImageCapability) -> some View {
        HStack(spacing: 8) {
            Button { showsLibrary = true } label: {
                Label("Library…", systemImage: "photo.stack")
                    .frame(maxWidth: .infinity)
            }
            .help("Choose reference images from your Visual Forge library")
            Button { chooseReferenceImages() } label: {
                Label("Files…", systemImage: "folder")
                    .frame(maxWidth: .infinity)
            }
            Button { showsReferenceURLField.toggle() } label: {
                Label("URL", systemImage: "link")
                    .frame(maxWidth: .infinity)
            }
        }
        .buttonStyle(SecondaryForgeButtonStyle())
        .disabled(model.draft.referenceImages.count >= capability.maximumCount)
    }

    private func referenceImageTile(
        _ reference: ReferenceImage,
        index: Int,
        capability: ReferenceImageCapability
    ) -> some View {
        let displayIndex = index + capability.displayIndexOffset
        return ZStack {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.black.opacity(0.25))
            if reference.source == .localFile {
                CachedLocalImage(path: reference.value, maximumPixelSize: 160)
                    .scaledToFill()
            } else {
                VStack(spacing: 4) {
                    Image(systemName: "link")
                        .font(.system(size: 16, weight: .semibold))
                    Text("URL")
                        .font(.system(size: 8, weight: .heavy, design: .rounded))
                }
                .foregroundStyle(ForgePalette.electricBlue)
            }
        }
        .frame(width: 68, height: 68)
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .stroke(index == 0 ? ForgePalette.ember.opacity(0.7) : ForgePalette.line, lineWidth: 1)
        )
        .overlay(alignment: .topLeading) {
            Text("\(displayIndex)")
                .font(.system(size: 8, weight: .heavy, design: .monospaced))
                .foregroundStyle(.white)
                .frame(width: 18, height: 18)
                .background(index == 0 ? ForgePalette.ember : ForgePalette.violet, in: Circle())
                .padding(4)
        }
        .overlay(alignment: .topTrailing) {
            Button {
                model.removeReferenceImage(reference.id)
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 8, weight: .black))
                    .foregroundStyle(.white)
                    .frame(width: 18, height: 18)
                    .background(Color.black.opacity(0.78), in: Circle())
            }
            .buttonStyle(.plain)
            .padding(4)
            .help("Remove \(reference.displayName)")
        }
        .overlay(alignment: .bottomTrailing) {
            Button {
                referenceForMarkup = reference
            } label: {
                Image(systemName: "pencil.tip.crop.circle.fill")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 22, height: 22)
                    .background(ForgePalette.violet.opacity(0.92), in: Circle())
                    .overlay(Circle().stroke(Color.white.opacity(0.24), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .padding(4)
            .help("Mark up \(reference.displayName)")
        }
        .reorderReference(reference, index: index, move: model.moveReference)
        .help(reference.displayName)
    }

    private var customModelControls: some View {
        VStack(alignment: .leading, spacing: 17) {
            VStack(alignment: .leading, spacing: 8) {
                ForgeFieldLabel(title: "Model ID", detail: "Atlas model ID")
                HStack(spacing: 9) {
                    Image(systemName: "terminal.fill")
                        .foregroundStyle(ForgePalette.electricBlue)
                    TextField("provider/model/task", text: $model.draft.model)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundStyle(ForgePalette.text)
                }
                .padding(.horizontal, 12)
                .frame(height: 41)
                .background(Color.black.opacity(0.22), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(ForgePalette.line, lineWidth: 1)
                )
            }

            VStack(alignment: .leading, spacing: 9) {
                ForgeFieldLabel(title: "Canvas", detail: model.draft.canvas.dimensions.map { "\($0.width) × \($0.height)" } ?? "provider decides")
                HStack(spacing: 7) {
                    ForEach(CanvasPreset.allCases) { preset in
                        Button {
                            model.draft.canvas = preset
                        } label: {
                            VStack(spacing: 4) {
                                canvasIcon(for: preset)
                                Text(preset.ratioLabel)
                                    .font(.system(size: 9, weight: .bold, design: .rounded))
                            }
                            .foregroundStyle(model.draft.canvas == preset ? ForgePalette.text : ForgePalette.muted)
                            .frame(maxWidth: .infinity, minHeight: 51)
                            .background(
                                model.draft.canvas == preset
                                    ? ForgePalette.violet.opacity(0.17)
                                    : Color.black.opacity(0.16),
                                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(
                                        model.draft.canvas == preset ? ForgePalette.violet.opacity(0.48) : ForgePalette.line,
                                        lineWidth: 1
                                    )
                            )
                        }
                        .buttonStyle(.plain)
                        .help(preset.title)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                ForgeFieldLabel(title: "Negative prompt", detail: "only if supported")
                TextField("Artifacts, blur, unwanted details…", text: $model.draft.negativePrompt)
                    .forgeField()
            }

        }
    }

    private var previewPanel: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack {
                Label(model.libraryEditPath != nil && !model.isGenerating ? "Editing source" : "Cooling table", systemImage: "photo.fill")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(ForgePalette.text)
                Spacer()
                if let status = model.currentGeneration?.status {
                    StatusPill(status: status)
                } else if model.libraryEditPath == nil, let latest = model.latestCompletedGeneration {
                    Text(latest.createdAt, style: .relative)
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundStyle(ForgePalette.muted)
                }
            }

            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color.black.opacity(0.28))
                checkerboard
                    .opacity(0.22)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                if let current = model.currentGeneration {
                    ForgeProgressStage(record: current)
                } else if let path = model.libraryEditPath {
                    CachedLocalImage(path: path, maximumPixelSize: 2048)
                        .scaledToFit()
                        .padding(18).inspectImage(path)
                } else if let record = model.latestCompletedGeneration,
                          let path = record.primaryPath {
                    CachedLocalImage(path: path, maximumPixelSize: 2_048)
                        .scaledToFit()
                        .padding(18).outputActions(path)
                        .overlay(alignment: .bottomLeading) {
                            imageCaption(record)
                                .padding(16)
                        }
                } else {
                    EmptyForgeStage()
                }
            }
            .frame(minHeight: 460, idealHeight: 540)
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(ForgePalette.line, lineWidth: 1)
            )

            if let record = model.latestCompletedGeneration, !model.isGenerating, model.libraryEditPath == nil {
                SeedInformationView(record: record)
            }
            recentStrip
        }
        .forgePanel(padding: 18)
    }

    private var checkerboard: some View {
        Canvas { context, size in
            let cell: CGFloat = 18
            let rows = Int(ceil(size.height / cell))
            let columns = Int(ceil(size.width / cell))
            for row in 0..<rows {
                for column in 0..<columns where (row + column).isMultiple(of: 2) {
                    let rect = CGRect(x: CGFloat(column) * cell, y: CGFloat(row) * cell, width: cell, height: cell)
                    context.fill(Path(rect), with: .color(Color.white.opacity(0.035)))
                }
            }
        }
    }

    @ViewBuilder
    private var recentStrip: some View {
        let recent = Array(model.generations.filter { $0.status == .complete && $0.primaryPath != nil }.prefix(5))
        if !recent.isEmpty {
            HStack(spacing: 9) {
                Text("RECENT")
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .tracking(1.1)
                    .foregroundStyle(ForgePalette.muted)
                ForEach(recent) { record in
                    if let path = record.primaryPath {
                        Button {
                            if record.model == UpscaleOptions.model { model.selection = .library }
                            else { model.reforge(record) }
                        } label: {
                            CachedLocalImage(path: path, maximumPixelSize: 128)
                                .scaledToFill()
                                .frame(width: 46, height: 38)
                                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .stroke(ForgePalette.line, lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                        .help(record.model == UpscaleOptions.model ? "Open library" : "Reuse prompt")
                    }
                }
                Spacer()
                Button("Open library") { model.selection = .library }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(ForgePalette.electricBlue)
            }
        }
    }

    private func imageCaption(_ record: GenerationRecord) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(record.model)
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundStyle(ForgePalette.gold)
            Text(record.prompt)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.white)
                .lineLimit(2)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .background(.black.opacity(0.7), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .frame(maxWidth: 310, alignment: .leading)
    }

    private func referenceCostSummary(_ capability: ReferenceImageCapability) -> String {
        let count = model.draft.referenceImages.count
        switch capability.billing {
        case .variable: return "Pricing varies by output"
        case .perEdit(let price):
            return "\(price) per edit"
        case .firstIncluded(let additional):
            if count == 1 { return "First reference has no extra input fee" }
            return "\(count) references · \(count - 1) additional at \(additional)"
        case .each(let price):
            let label = count == 1 ? "reference" : "references"
            return "\(count) \(label) · \(price) each input"
        }
    }

    private func chooseReferenceImages() {
        let panel = NSOpenPanel()
        panel.title = "Choose reference images"
        panel.prompt = "Add References"
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = ReferenceImage.supportedExtensions.compactMap {
            UTType(filenameExtension: $0)
        }
        if panel.runModal() == .OK {
            model.addReferenceFiles(panel.urls)
        }
    }

    private func addReferenceURL() {
        let oldCount = model.draft.referenceImages.count
        model.addReferenceURL(referenceURL)
        if model.draft.referenceImages.count > oldCount {
            referenceURL = ""
            showsReferenceURLField = false
        }
    }

    private func modelTag(_ title: String, color: Color) -> some View {
        Text(title)
            .font(.system(size: 8, weight: .heavy, design: .rounded))
            .tracking(0.8)
            .foregroundStyle(color)
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(color.opacity(0.10), in: Capsule())
            .overlay(Capsule().stroke(color.opacity(0.20), lineWidth: 1))
    }

    @ViewBuilder
    private func canvasIcon(for preset: CanvasPreset) -> some View {
        let size: CGSize = switch preset {
        case .modelDefault: CGSize(width: 18, height: 18)
        case .square: CGSize(width: 18, height: 18)
        case .landscape: CGSize(width: 24, height: 15)
        case .portrait: CGSize(width: 13, height: 23)
        case .cinematic: CGSize(width: 27, height: 11)
        }
        if preset == .modelDefault {
            Image(systemName: "wand.and.stars")
                .font(.system(size: 16, weight: .medium))
                .frame(height: 23)
        } else {
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .stroke(lineWidth: 1.5)
                .frame(width: size.width, height: size.height)
                .frame(height: 23)
        }
    }
}

private struct PromptEditorView: View {
    @ObservedObject var input: PromptInputModel
    let recommendedWordLimit: Int?
    let maximumCharacters: Int?
    let placeholder: String

    @FocusState private var isFocused: Bool

    var body: some View {
        let wordCount = input.text.split(whereSeparator: { $0.isWhitespace }).count
        let characterCount = input.text.count
        let detail: String = if let maximumCharacters {
            "\(characterCount) / \(maximumCharacters) characters"
        } else if let recommendedWordLimit {
            "\(wordCount) / \(recommendedWordLimit) words"
        } else {
            "⌘ ↩ to generate"
        }

        VStack(alignment: .leading, spacing: 8) {
            ForgeFieldLabel(title: "Prompt", detail: detail)
            TextEditor(text: $input.text)
                .font(.system(size: 14, weight: .regular, design: .rounded))
                .foregroundStyle(ForgePalette.text)
                .scrollContentBackground(.hidden)
                .padding(10)
                .frame(minHeight: 126)
                .background(Color.black.opacity(0.22))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(isFocused ? ForgePalette.ember.opacity(0.65) : ForgePalette.line, lineWidth: 1)
                )
                .focused($isFocused)
                .overlay(alignment: .topLeading) {
                    if input.text.isEmpty {
                        Text(placeholder)
                            .font(.system(size: 14, design: .rounded))
                            .foregroundStyle(ForgePalette.muted.opacity(0.62))
                            .padding(.horizontal, 15)
                            .padding(.vertical, 18)
                            .allowsHitTesting(false)
                    }
                }
            if let maximumCharacters, characterCount >= maximumCharacters {
                Label("Maximum prompt length reached.", systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(ForgePalette.gold)
            } else if let recommendedWordLimit, wordCount >= recommendedWordLimit {
                Label(
                    "The provider recommends fewer than \(recommendedWordLimit) English words.",
                    systemImage: "exclamationmark.triangle.fill"
                )
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundStyle(ForgePalette.gold)
            }
        }
        .onAppear { enforceCharacterLimit() }
        .onChange(of: input.text) { _, _ in enforceCharacterLimit() }
        .onChange(of: maximumCharacters) { _, _ in enforceCharacterLimit() }
    }

    private func enforceCharacterLimit() {
        guard let maximumCharacters, input.text.count > maximumCharacters else { return }
        input.text = String(input.text.prefix(maximumCharacters))
    }
}

private struct GenerationActionsView: View {
    @EnvironmentObject private var model: VisualForgeModel
    @ObservedObject var promptInput: PromptInputModel

    private var promptIsEmpty: Bool {
        promptInput.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    @ViewBuilder
    var body: some View {
        if !model.hasAPIKey {
            Button {
                model.selection = .settings
            } label: {
                Label("Add an Atlas Cloud key to generate", systemImage: "key.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(SecondaryForgeButtonStyle())
        }

        HStack(spacing: 10) {
            if model.isGenerating {
                Button {
                    model.cancelCurrentGeneration()
                } label: {
                    Label("Cancel active", systemImage: "xmark")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(SecondaryForgeButtonStyle())
            }
            Button {
                model.generate()
            } label: {
                HStack(spacing: 9) {
                    Image(systemName: model.isGenerating ? "flame.fill" : "sparkles")
                    Text(model.queueing ? "Add to queue" : (model.draft.isEditing ? "Forge edit" : "Forge image"))
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(PrimaryForgeButtonStyle())
            .keyboardShortcut(.return, modifiers: [.command])
            .disabled(promptIsEmpty || model.draft.seedValidationMessage != nil)
            .opacity(promptIsEmpty || model.draft.seedValidationMessage != nil ? 0.55 : 1)
        }
    }
}

private struct EmptyForgeStage: View {
    var body: some View {
        VStack(spacing: 17) {
            ZStack {
                Circle()
                    .fill(ForgePalette.violet.opacity(0.10))
                    .frame(width: 104, height: 104)
                    .overlay(Circle().stroke(ForgePalette.violet.opacity(0.18), lineWidth: 1))
                Image(systemName: "flame.fill")
                    .font(.system(size: 42, weight: .semibold))
                    .foregroundStyle(ForgePalette.flameGradient)
                    .shadow(color: ForgePalette.ember.opacity(0.45), radius: 15)
            }
            VStack(spacing: 6) {
                Text("Your next image starts here")
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundStyle(ForgePalette.text)
                Text("Set the blueprint, then strike the forge.")
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(ForgePalette.muted)
            }
        }
    }
}

private struct ForgeProgressStage: View {
    let record: GenerationRecord

    var body: some View {
        TimelineView(.animation) { timeline in
            let pulse = (sin(timeline.date.timeIntervalSinceReferenceDate * 2.2) + 1) / 2
            VStack(spacing: 22) {
                ZStack {
                    Circle()
                        .fill(ForgePalette.ember.opacity(0.07 + pulse * 0.08))
                        .frame(width: 142 + pulse * 12, height: 142 + pulse * 12)
                        .blur(radius: 4)
                    Circle()
                        .stroke(ForgePalette.ember.opacity(0.25), lineWidth: 1)
                        .frame(width: 118, height: 118)
                    Image(systemName: "flame.fill")
                        .font(.system(size: 54, weight: .bold))
                        .foregroundStyle(ForgePalette.flameGradient)
                        .scaleEffect(0.96 + pulse * 0.07)
                        .shadow(color: ForgePalette.ember.opacity(0.45 + pulse * 0.25), radius: 22)
                }
                VStack(spacing: 7) {
                    Text(record.status.title)
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundStyle(ForgePalette.text)
                    if let providerStatus = record.remoteStatus {
                        Text(providerStatus.uppercased())
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .tracking(1.1)
                            .foregroundStyle(ForgePalette.ember)
                    }
                    Text(record.prompt)
                        .font(.system(size: 12, design: .rounded))
                        .foregroundStyle(ForgePalette.muted)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 340)
                }
            }
        }
    }
}
