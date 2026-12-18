import SwiftUI

struct PresetSettings: View {
    let preset: ImageModelPreset
    @Binding var draft: GenerationDraft
    var sprite = false
    var matching = false

    var body: some View {
        let selectedSize = preset.capabilities.sizeOptions.first { $0.apiValue == draft.size }
            ?? preset.capabilities.sizeOptions.first
        let aspectRatioOptions = draft.routedAspectRatioOptions
        let selectedAspectRatio = aspectRatioOptions.first { $0.value == draft.aspectRatio }
            ?? aspectRatioOptions.first
        return VStack(alignment: .leading, spacing: 17) {
            if let studio = preset.studio {
                StudioControls(studio: studio, draft: $draft, sprite: sprite, matching: matching)
            }

            if !preset.capabilities.imageCountOptions.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ForgeFieldLabel(title: "Number of images", detail: "Each image is billed separately")
                    Picker("Number of images", selection: $draft.imageCount) {
                        ForEach(preset.capabilities.imageCountOptions, id: \.self) { count in
                            Text("\(count)").tag(count)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                }
            }

            if let selectedAspectRatio, !matching {
                VStack(alignment: .leading, spacing: 8) {
                    ForgeFieldLabel(
                        title: "Aspect ratio",
                        detail: "\(aspectRatioOptions.count) documented ratios"
                    )
                    Menu {
                        ForEach(aspectRatioOptions) { choice in
                            Button {
                                draft.aspectRatio = choice.value
                            } label: {
                                let label = "\(choice.title) · \(choice.detail)"
                                if draft.aspectRatio == choice.value {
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

            if !matching, !preset.capabilities.resolutionOptions.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ForgeFieldLabel(title: "Resolution", detail: resolutionDetail(preset))
                    Picker("Resolution", selection: $draft.resolution) {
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
                    Picker("Quality", selection: $draft.quality) {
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

            if let selectedSize, !sprite, !matching {
                VStack(alignment: .leading, spacing: 8) {
                    ForgeFieldLabel(title: "Output size", detail: "\(preset.capabilities.sizeOptions.count) supported canvases")
                    Menu {
                        ForEach(preset.capabilities.sizeOptions) { option in
                            Button {
                                draft.size = option.apiValue
                            } label: {
                                let text = "\(option.dimensionsLabel) · \(option.orientation) · \(option.sizeLabel)"
                                if draft.size == option.apiValue {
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
                            Text(selectedSize.sizeLabel.uppercased())
                                .font(.system(size: 9, weight: .heavy, design: .rounded))
                                .foregroundStyle(selectedSize.sizeLabel == "2K tier" ? ForgePalette.gold : ForgePalette.electricBlue)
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

            if !sprite, !preset.capabilities.outputFormats.isEmpty {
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

            if !sprite, let imageCapability = preset.capabilities.referenceImages,
               imageCapability.supportsTextBackground || !draft.referenceImages.isEmpty,
               !imageCapability.backgroundOptions.isEmpty {
                backgroundControls(imageCapability)
            }

            if !preset.capabilities.thinkingOptions.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ForgeFieldLabel(title: "Deep thinking", detail: thinkingDetail(preset))
                    Picker("Deep thinking", selection: $draft.thinking) {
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
                    Picker("Prompt optimization", selection: $draft.promptOptimizationMode) {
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
                    Toggle("", isOn: $draft.enableBase64Output)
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
                    TextField("Artifacts, blur, unwanted details…", text: $draft.negativePrompt)
                        .forgeField()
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

    private func backgroundControls(_ capability: ReferenceImageCapability) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ForgeFieldLabel(title: "Background", detail: backgroundDetail(capability))
            HStack(spacing: 7) {
                ForEach(capability.backgroundOptions) { choice in
                    let unavailable = choice.value == "transparent" && !draft.canUseTransparentBackground
                    Button {
                        draft.setBackground(choice.value)
                    } label: {
                        VStack(spacing: 3) {
                            Text(choice.title)
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                            Text(choice.detail)
                                .font(.system(size: 9, design: .rounded))
                        }
                        .foregroundStyle(draft.background == choice.value ? ForgePalette.text : ForgePalette.muted)
                        .frame(maxWidth: .infinity, minHeight: 43)
                        .background(
                            draft.background == choice.value
                                ? ForgePalette.violet.opacity(0.17)
                                : Color.black.opacity(0.16),
                            in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .stroke(draft.background == choice.value ? ForgePalette.violet.opacity(0.48) : ForgePalette.line)
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(unavailable)
                    .opacity(unavailable ? 0.42 : 1)
                }
            }
            Text(capability.requiresAlphaReference
                 ? "Transparency requires one PNG reference with an alpha channel and selects PNG output."
                 : "Transparent selects PNG automatically. JPEG always has an opaque background.")
                .font(.system(size: 9, design: .rounded))
                .foregroundStyle(ForgePalette.muted.opacity(0.82))
                .lineSpacing(2)
        }
    }

    private var outputFormatBinding: Binding<String> {
        Binding(
            get: { draft.outputFormat },
            set: { draft.setOutputFormat($0) }
        )
    }

    private func resolutionDetail(_ preset: ImageModelPreset) -> String {
        preset.capabilities.resolutionOptions.first { $0.value == draft.resolution }?.detail ?? ""
    }

    private func qualityDetail(_ preset: ImageModelPreset) -> String {
        preset.capabilities.qualityOptions.first { $0.value == draft.quality }?.detail ?? ""
    }

    private func pricingSummary(_ preset: ImageModelPreset) -> String? {
        guard let tier = preset.capabilities.price(
            resolution: draft.resolution,
            quality: draft.quality
        ) else { return nil }
        let count = draft.outputCount
        let total = String(format: "$%.2f", Double(tier.centsPerImage * count) / 100)
        return "\(tier.priceLabel) per image · \(total) total for \(count) image\(count == 1 ? "" : "s")"
    }

    private func outputFormatDetail(_ preset: ImageModelPreset) -> String {
        preset.capabilities.outputFormats.first { $0.value == draft.outputFormat }?.detail ?? ""
    }

    private func thinkingDetail(_ preset: ImageModelPreset) -> String {
        preset.capabilities.thinkingOptions.first { $0.value == draft.thinking }?.detail ?? ""
    }

    private func optimizationDetail(_ preset: ImageModelPreset) -> String {
        preset.capabilities.promptOptimizationModes.first { $0.value == draft.promptOptimizationMode }?.detail ?? ""
    }

    private func backgroundDetail(_ capability: ReferenceImageCapability) -> String {
        capability.backgroundOptions.first { $0.value == draft.background }?.detail ?? ""
    }

    private var speedSummary: String {
        if draft.isEditing, draft.thinking == "disabled" {
            return "Deep thinking is off; Atlas notes that editing latency is largely unaffected."
        }
        switch (draft.thinking, draft.promptOptimizationMode) {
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
}

struct AdvancedSettings: View {
    @Binding var draft: GenerationDraft
    @State private var showsAdvanced = false

    var body: some View {
        DisclosureGroup(isExpanded: $showsAdvanced) {
            VStack(alignment: .leading, spacing: 7) {
                Text("Merged into the request. Named controls above take precedence over matching JSON keys.")
                    .font(.system(size: 10, design: .rounded))
                    .foregroundStyle(ForgePalette.muted)
                TextEditor(text: $draft.advancedJSON)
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
}
