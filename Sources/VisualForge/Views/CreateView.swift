import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct CreateView: View {
    @EnvironmentObject private var model: VisualForgeModel
    @State private var showsAdvanced = false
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
                presetControls(preset)
            } else {
                customModelControls
            }
            advancedControls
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
                let outputCount = selectedOutputCount(for: preset)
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

    private func presetControls(_ preset: ImageModelPreset) -> some View {
        let selectedSize = preset.capabilities.sizeOptions.first { $0.apiValue == model.draft.size }
            ?? preset.capabilities.sizeOptions.first
        let aspectRatioOptions = model.draft.routedAspectRatioOptions
        let selectedAspectRatio = aspectRatioOptions.first { $0.value == model.draft.aspectRatio }
            ?? aspectRatioOptions.first
        return VStack(alignment: .leading, spacing: 17) {
            if let imageCapability = preset.capabilities.referenceImages {
                referenceImageControls(imageCapability)
            }

            if !preset.capabilities.imageCountOptions.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ForgeFieldLabel(title: "Number of images", detail: "Each image is billed separately")
                    Picker("Number of images", selection: $model.draft.imageCount) {
                        ForEach(preset.capabilities.imageCountOptions, id: \.self) { count in
                            Text("\(count)").tag(count)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                }
            }

            if let selectedAspectRatio {
                VStack(alignment: .leading, spacing: 8) {
                    ForgeFieldLabel(
                        title: "Aspect ratio",
                        detail: "\(aspectRatioOptions.count) documented ratios"
                    )
                    Menu {
                        ForEach(aspectRatioOptions) { choice in
                            Button {
                                model.draft.aspectRatio = choice.value
                            } label: {
                                let label = "\(choice.title) · \(choice.detail)"
                                if model.draft.aspectRatio == choice.value {
                                    Label(label, systemImage: "checkmark")
                                } else {
                                    Text(label)
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 12) {
                            aspectRatioIcon(selectedAspectRatio.value)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(selectedAspectRatio.title)
                                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                                    .foregroundStyle(ForgePalette.text)
                                Text(selectedAspectRatio.detail)
                                    .font(.system(size: 10, design: .rounded))
                                    .foregroundStyle(ForgePalette.muted)
                            }
                            Spacer()
                            Image(systemName: "chevron.down")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(ForgePalette.muted)
                        }
                        .padding(.horizontal, 12)
                        .frame(height: 50)
                        .background(Color.black.opacity(0.20), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(ForgePalette.line, lineWidth: 1)
                        )
                    }
                    .menuStyle(.borderlessButton)
                    .buttonStyle(.plain)
                }
            }

            if !preset.capabilities.resolutionOptions.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ForgeFieldLabel(title: "Resolution", detail: resolutionDetail(preset))
                    Picker("Resolution", selection: $model.draft.resolution) {
                        ForEach(preset.capabilities.resolutionOptions) { choice in
                            Text(choice.title).tag(choice.value)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                }
            }

            if !preset.capabilities.qualityOptions.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ForgeFieldLabel(title: "Quality", detail: qualityDetail(preset))
                    Picker("Quality", selection: $model.draft.quality) {
                        ForEach(preset.capabilities.qualityOptions) { choice in
                            Text(choice.title).tag(choice.value)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                }
            }

            if let pricing = pricingSummary(preset) {
                Label(pricing, systemImage: "dollarsign.circle.fill")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(ForgePalette.gold)
            }

            if let selectedSize {
                VStack(alignment: .leading, spacing: 8) {
                    ForgeFieldLabel(title: "Output size", detail: "13 supported canvases")
                    Menu {
                        ForEach(preset.capabilities.sizeOptions) { option in
                            Button {
                                model.draft.size = option.apiValue
                            } label: {
                                let text = "\(option.dimensionsLabel) · \(option.orientation) · \(option.billingTier)"
                                if model.draft.size == option.apiValue {
                                    Label(text, systemImage: "checkmark")
                                } else {
                                    Text(text)
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 12) {
                            sizeIcon(selectedSize)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(selectedSize.dimensionsLabel)
                                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                                    .foregroundStyle(ForgePalette.text)
                                Text("\(selectedSize.orientation) · \(selectedSize.megapixelsLabel)")
                                    .font(.system(size: 10, design: .rounded))
                                    .foregroundStyle(ForgePalette.muted)
                            }
                            Spacer()
                            Text(selectedSize.billingTier.uppercased())
                                .font(.system(size: 9, weight: .heavy, design: .rounded))
                                .foregroundStyle(selectedSize.billingTier == "2K tier" ? ForgePalette.gold : ForgePalette.electricBlue)
                            Image(systemName: "chevron.down")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(ForgePalette.muted)
                        }
                        .padding(.horizontal, 12)
                        .frame(height: 50)
                        .background(Color.black.opacity(0.20), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(ForgePalette.line, lineWidth: 1)
                        )
                    }
                    .menuStyle(.borderlessButton)
                    .buttonStyle(.plain)
                }
            }

            if !preset.capabilities.outputFormats.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ForgeFieldLabel(title: "Output format", detail: outputFormatDetail(preset))
                    Picker("Output format", selection: outputFormatBinding) {
                        ForEach(preset.capabilities.outputFormats) { choice in
                            Text(choice.title).tag(choice.value)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                }
            }

            if let imageCapability = preset.capabilities.referenceImages,
               !model.draft.referenceImages.isEmpty,
               !imageCapability.backgroundOptions.isEmpty {
                backgroundControls(imageCapability)
            }

            if !preset.capabilities.thinkingOptions.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ForgeFieldLabel(title: "Deep thinking", detail: thinkingDetail(preset))
                    Picker("Deep thinking", selection: $model.draft.thinking) {
                        ForEach(preset.capabilities.thinkingOptions) { choice in
                            Text(choice.title).tag(choice.value)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                }
            }

            if !preset.capabilities.promptOptimizationModes.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ForgeFieldLabel(title: "Prompt optimization", detail: optimizationDetail(preset))
                    Picker("Prompt optimization", selection: $model.draft.promptOptimizationMode) {
                        ForEach(preset.capabilities.promptOptimizationModes) { choice in
                            Text(choice.title).tag(choice.value)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                }
            }

            if preset.capabilities.supportsBase64Output {
                HStack(alignment: .center, spacing: 14) {
                    Image(systemName: "textformat.abc")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(ForgePalette.electricBlue)
                        .frame(width: 22)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Return image as Base64")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(ForgePalette.text)
                        Text("Visual Forge decodes it and stores the same local image file.")
                            .font(.system(size: 10, design: .rounded))
                            .foregroundStyle(ForgePalette.muted)
                    }
                    Spacer()
                    Toggle("", isOn: $model.draft.enableBase64Output)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .tint(ForgePalette.ember)
                }
                .padding(12)
                .background(Color.black.opacity(0.17), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(ForgePalette.line, lineWidth: 1)
                )
            }

            if preset.capabilities.supportsNegativePrompt {
                VStack(alignment: .leading, spacing: 8) {
                    ForgeFieldLabel(title: "Negative prompt", detail: "optional")
                    TextField("Artifacts, blur, unwanted details…", text: $model.draft.negativePrompt)
                        .forgeField()
                }
            }

            if preset.capabilities.supportsSeed {
                HStack(spacing: 12) {
                    Toggle("Fixed seed", isOn: $model.draft.usesSeed)
                        .toggleStyle(.switch)
                        .tint(ForgePalette.ember)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(ForgePalette.muted)
                    TextField("Seed", text: $model.draft.seed)
                        .forgeField()
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .disabled(!model.draft.usesSeed)
                        .opacity(model.draft.usesSeed ? 1 : 0.45)
                }
            }

            if !preset.capabilities.thinkingOptions.isEmpty
                || !preset.capabilities.promptOptimizationModes.isEmpty {
                Label(speedSummary, systemImage: "speedometer")
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(ForgePalette.muted)
            }
        }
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
                    referenceAddButtons(capability)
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
                    Button("Add URL") { showsReferenceURLField.toggle() }
                        .buttonStyle(.plain)
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(ForgePalette.electricBlue)
                        .disabled(model.draft.referenceImages.count >= capability.maximumCount)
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
        }
    }

    private func referenceAddButtons(_ capability: ReferenceImageCapability) -> some View {
        HStack(spacing: 9) {
            Button {
                chooseReferenceImages()
            } label: {
                Label("Choose files…", systemImage: "folder.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(SecondaryForgeButtonStyle())
            Button {
                showsReferenceURLField.toggle()
            } label: {
                Label("Add URL", systemImage: "link")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(SecondaryForgeButtonStyle())
            .disabled(model.draft.referenceImages.count >= capability.maximumCount)
        }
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
        .help(reference.displayName)
    }

    private func backgroundControls(_ capability: ReferenceImageCapability) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ForgeFieldLabel(title: "Background", detail: backgroundDetail(capability))
            HStack(spacing: 7) {
                ForEach(capability.backgroundOptions) { choice in
                    let unavailable = choice.value == "transparent" && !canUseTransparentBackground
                    Button {
                        model.setBackground(choice.value)
                    } label: {
                        VStack(spacing: 3) {
                            Text(choice.title)
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                            Text(choice.detail)
                                .font(.system(size: 9, design: .rounded))
                        }
                        .foregroundStyle(model.draft.background == choice.value ? ForgePalette.text : ForgePalette.muted)
                        .frame(maxWidth: .infinity, minHeight: 43)
                        .background(
                            model.draft.background == choice.value
                                ? ForgePalette.violet.opacity(0.17)
                                : Color.black.opacity(0.16),
                            in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .stroke(model.draft.background == choice.value ? ForgePalette.violet.opacity(0.48) : ForgePalette.line)
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(unavailable)
                    .opacity(unavailable ? 0.42 : 1)
                }
            }
            Text("Transparent output requires exactly one PNG reference with an alpha channel; selecting it forces PNG output.")
                .font(.system(size: 9, design: .rounded))
                .foregroundStyle(ForgePalette.muted.opacity(0.82))
                .lineSpacing(2)
        }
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

            HStack(spacing: 12) {
                Toggle("Fixed seed", isOn: $model.draft.usesSeed)
                    .toggleStyle(.switch)
                    .tint(ForgePalette.ember)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(ForgePalette.muted)
                TextField("Seed", text: $model.draft.seed)
                    .forgeField()
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .disabled(!model.draft.usesSeed)
                    .opacity(model.draft.usesSeed ? 1 : 0.45)
            }
        }
    }

    private var advancedControls: some View {
        DisclosureGroup(isExpanded: $showsAdvanced) {
            VStack(alignment: .leading, spacing: 7) {
                Text("Merged into the request. Named controls above take precedence over matching JSON keys.")
                    .font(.system(size: 10, design: .rounded))
                    .foregroundStyle(ForgePalette.muted)
                TextEditor(text: $model.draft.advancedJSON)
                    .font(.system(size: 11, weight: .regular, design: .monospaced))
                    .foregroundStyle(ForgePalette.text.opacity(0.9))
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .frame(height: 88)
                    .background(Color.black.opacity(0.24), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .stroke(ForgePalette.line, lineWidth: 1)
                    )
            }
            .padding(.top, 8)
        } label: {
            Label("Additional JSON", systemImage: "curlybraces")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(ForgePalette.muted)
        }
    }

    private var previewPanel: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack {
                Label("Cooling table", systemImage: "photo.fill")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(ForgePalette.text)
                Spacer()
                if let status = model.currentGeneration?.status {
                    StatusPill(status: status)
                } else if let latest = model.latestCompletedGeneration {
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
                } else if let record = model.latestCompletedGeneration,
                          let path = record.primaryPath {
                    CachedLocalImage(path: path, maximumPixelSize: 2_048)
                        .scaledToFit()
                        .padding(18)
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
                            model.reforge(record)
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
                        .help("Reuse prompt")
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

    private var outputFormatBinding: Binding<String> {
        Binding(
            get: { model.draft.outputFormat },
            set: { model.setOutputFormat($0) }
        )
    }

    private var canUseTransparentBackground: Bool {
        model.draft.referenceImages.count == 1
            && model.draft.referenceImages[0].canBeTransparentPNGReference
    }

    private func selectedOutputCount(for preset: ImageModelPreset) -> Int {
        if preset.capabilities.imageCountOptions.contains(model.draft.imageCount) {
            return model.draft.imageCount
        }
        return preset.capabilities.defaultImageCount ?? preset.outputCount
    }

    private func resolutionDetail(_ preset: ImageModelPreset) -> String {
        preset.capabilities.resolutionOptions.first { $0.value == model.draft.resolution }?.detail ?? ""
    }

    private func qualityDetail(_ preset: ImageModelPreset) -> String {
        preset.capabilities.qualityOptions.first { $0.value == model.draft.quality }?.detail ?? ""
    }

    private func pricingSummary(_ preset: ImageModelPreset) -> String? {
        guard let tier = preset.capabilities.price(
            resolution: model.draft.resolution,
            quality: model.draft.quality
        ) else { return nil }
        let count = selectedOutputCount(for: preset)
        let total = String(format: "$%.2f", Double(tier.centsPerImage * count) / 100)
        return "\(tier.priceLabel) per image · \(total) total for \(count) image\(count == 1 ? "" : "s")"
    }

    private func outputFormatDetail(_ preset: ImageModelPreset) -> String {
        preset.capabilities.outputFormats.first { $0.value == model.draft.outputFormat }?.detail ?? ""
    }

    private func thinkingDetail(_ preset: ImageModelPreset) -> String {
        preset.capabilities.thinkingOptions.first { $0.value == model.draft.thinking }?.detail ?? ""
    }

    private func optimizationDetail(_ preset: ImageModelPreset) -> String {
        preset.capabilities.promptOptimizationModes.first { $0.value == model.draft.promptOptimizationMode }?.detail ?? ""
    }

    private func backgroundDetail(_ capability: ReferenceImageCapability) -> String {
        capability.backgroundOptions.first { $0.value == model.draft.background }?.detail ?? ""
    }

    private func referenceCostSummary(_ capability: ReferenceImageCapability) -> String {
        let count = model.draft.referenceImages.count
        switch capability.billing {
        case .firstIncluded(let additional):
            if count == 1 { return "First reference has no extra input fee" }
            return "\(count) references · \(count - 1) additional at \(additional)"
        case .each(let price):
            let label = count == 1 ? "reference" : "references"
            return "\(count) \(label) · \(price) each input"
        }
    }

    private var speedSummary: String {
        if model.draft.isEditing, model.draft.thinking == "disabled" {
            return "Deep thinking is off; Atlas notes that editing latency is largely unaffected."
        }
        switch (model.draft.thinking, model.draft.promptOptimizationMode) {
        case ("disabled", "fast"):
            return "Fastest documented combination; billing is unchanged."
        case ("disabled", _):
            return "Deep thinking is skipped for faster text-to-image generation."
        case (_, "fast"):
            return "Fast optimization is selected, but deep thinking still dominates latency."
        default:
            return "Quality-first prompt optimization; expect a longer generation."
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

    private func sizeIcon(_ option: ImageSizeOption) -> some View {
        let ratio = CGFloat(option.width) / CGFloat(option.height)
        let size = ratio >= 1
            ? CGSize(width: 27, height: max(12, 27 / ratio))
            : CGSize(width: max(12, 27 * ratio), height: 27)
        return RoundedRectangle(cornerRadius: 3, style: .continuous)
            .stroke(ForgePalette.violet, lineWidth: 1.5)
            .frame(width: size.width, height: size.height)
            .frame(width: 30, height: 30)
    }

    private func aspectRatioIcon(_ value: String) -> some View {
        let components = value.split(separator: ":")
        let width = components.first.flatMap { Double(String($0)) } ?? 1
        let height = components.dropFirst().first.flatMap { Double(String($0)) } ?? 1
        let ratio = width / max(height, 0.01)
        let size = ratio >= 1
            ? CGSize(width: 28, height: max(10, 28 / ratio))
            : CGSize(width: max(10, 28 * ratio), height: 28)
        return RoundedRectangle(cornerRadius: 3, style: .continuous)
            .stroke(ForgePalette.violet, lineWidth: 1.5)
            .frame(width: size.width, height: size.height)
            .frame(width: 30, height: 30)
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
                    Label("Cancel", systemImage: "xmark")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(SecondaryForgeButtonStyle())
            }
            Button {
                model.generate()
            } label: {
                HStack(spacing: 9) {
                    Image(systemName: model.isGenerating ? "flame.fill" : "sparkles")
                    Text(model.isGenerating ? "Forging…" : (model.draft.isEditing ? "Forge edit" : "Forge image"))
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(PrimaryForgeButtonStyle())
            .keyboardShortcut(.return, modifiers: [.command])
            .disabled(model.isGenerating || promptIsEmpty)
            .opacity(model.isGenerating || promptIsEmpty ? 0.55 : 1)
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
