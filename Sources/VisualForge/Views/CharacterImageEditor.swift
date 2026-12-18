import SwiftUI

struct CharacterImageEditor: View {
    @EnvironmentObject private var model: VisualForgeModel
    @Environment(\.dismiss) private var dismiss
    let profile: CharacterProfile
    let source: ReferenceImage
    let submitted: (UUID) -> Void
    @State private var draft: GenerationDraft
    @State private var marking = false
    @State private var error: String?

    init(profile: CharacterProfile, source: ReferenceImage, submitted: @escaping (UUID) -> Void) {
        self.profile = profile
        self.source = source
        self.submitted = submitted
        _draft = State(initialValue: profile.editDraft(source: source, modelID: profile.activeModel))
    }

    private var reference: ReferenceImage { draft.referenceImages.first ?? source }
    private var layers: [String] { draft.selectedPreset?.studio?.layerKeys() ?? [] }

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Text("Edit \(profile.title)").font(.title2.bold())
                Text(profile.step.rawValue).foregroundStyle(ForgePalette.muted)
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            HStack(alignment: .top, spacing: 18) {
                VStack {
                    CachedLocalImage(path: reference.value, maximumPixelSize: 1600)
                        .scaledToFit().frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 12))
                    HStack {
                        Button { marking = true } label: {
                            Label(layers.isEmpty ? "Add markings" : "Mark or mask", systemImage: "pencil.tip.crop.circle")
                        }.buttonStyle(SecondaryForgeButtonStyle())
                        if reference.id != source.id || draft.layer != nil {
                            Button("Restore original") {
                                draft.referenceImages = [source]
                                draft.layer = nil
                                if draft.background == "transparent" && !draft.canUseTransparentBackground {
                                    draft.background = "opaque"
                                }
                            }
                        }
                    }
                    Text(layers.isEmpty ? "This model uses a marked image copy." : "Choose the output in the drawing editor. A separate layer keeps the source intact.")
                        .font(.caption).foregroundStyle(ForgePalette.muted)
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        Picker("Model", selection: Binding(get: { draft.selectedPresetID }, set: { id in
                            guard id != draft.selectedPresetID else { return }
                            let prompt = draft.prompt
                            draft = profile.editDraft(source: reference, modelID: id)
                            draft.prompt = prompt
                        })) {
                            ForEach(profile.models) { Text($0.displayName).tag($0.id) }
                        }
                        if draft.layer != nil {
                            Text("Changing models clears the attached layer.")
                                .font(.caption).foregroundStyle(ForgePalette.gold)
                        }
                        ForgeFieldLabel(title: "Edit instructions")
                        TextField("Describe what to change and what to preserve…", text: $draft.prompt, axis: .vertical)
                            .lineLimit(4...9).forgeField(multiline: true)
                        if let preset = draft.selectedPreset {
                            PresetSettings(preset: preset, draft: $draft, sprite: profile.step == .sprites)
                                .id(preset.id)
                            if draft.supportsSeedControl {
                                SeedControlsView(mode: $draft.seedMode, seed: $draft.seed, isSupported: true,
                                                 isCustomModel: false, validationMessage: draft.seedValidationMessage)
                            }
                            AdvancedSettings(draft: $draft)
                        }
                    }.forgePanel(padding: 14)
                }.frame(width: 380)
            }
            HStack {
                Text(error ?? "Sends this edit to \(model.settings.providerName). Saves a new attempt without changing your approved image.")
                    .font(.caption).foregroundStyle(error == nil ? ForgePalette.muted : ForgePalette.danger)
                Spacer()
                Button(model.queueing ? "Queue edit" : "Generate edit") {
                    if let id = model.generate(character: profile, characterEdit: draft) {
                        submitted(id)
                        dismiss()
                    } else { error = model.notice?.message ?? "Unable to submit edit." }
                }
                .buttonStyle(PrimaryForgeButtonStyle())
                .disabled(draft.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || draft.seedValidationMessage != nil)
            }
        }
        .padding(22).frame(width: 940, height: 640)
        .foregroundStyle(ForgePalette.text).background(ForgeBackground())
        .sheet(isPresented: $marking) {
            ReferenceMarkupEditorView(reference: reference, characterLayers: layers, saveCharacterEdit: { data, key in
                let saved = try await model.saveMarkup(data, for: reference.displayName)
                if key.isEmpty {
                    draft.referenceImages = [saved]
                    draft.layer = nil
                } else {
                    draft.layer = EditLayer(sourceID: reference.id, key: key, file: saved)
                }
            })
        }
    }
}
