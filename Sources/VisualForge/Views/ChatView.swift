import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct ChatView: View {
    @EnvironmentObject private var model: VisualForgeModel

    private var turns: [GenerationRecord] {
        model.generations.filter { $0.conversationID == model.chat.id }.reversed()
    }

    private var history: [GenerationRecord] {
        var seen = Set<UUID>()
        return model.generations.filter { record in
            guard let id = record.conversationID else { return false }
            return seen.insert(id).inserted
        }
    }

    var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: 16) {
                Text("Image chat").font(.title2.bold())
                Menu {
                    ForEach(history) { record in
                        if let id = record.conversationID {
                            Button(String(record.prompt.prefix(48)) + " · " + record.createdAt.formatted(date: .numeric, time: .shortened)) {
                                model.openChat(.resume(id: id, records: model.generations))
                            }
                        }
                    }
                    ForEach(model.pendingChats, id: \.0.id) { item in
                        Button("Draft · " + String(item.1.prefix(36))) { model.openChat(item.0) }
                    }
                } label: { Label("History", systemImage: "clock.arrow.circlepath") }
                .fixedSize()
                Spacer()
                Picker("Model", selection: $model.chat.presetID) {
                    ForEach(ImageChat.models) { Text($0.displayName).tag($0.id) }
                }
                .frame(width: 244)
                .disabled(model.chatJob != nil)
                Button { model.newChat() } label: { Label("New chat", systemImage: "plus") }
                    .buttonStyle(SecondaryForgeButtonStyle())
            }
            ChatModelSettings(chat: $model.chat)
                .disabled(model.chatJob != nil)
            ScrollViewReader { reader in
                ScrollView {
                    LazyVStack(spacing: 22) {
                        ForEach(turns) { record in
                            ChatTurn(record: record)
                        }
                        Color.clear.frame(height: 1).id("end")
                    }
                    .padding(.horizontal, 12)
                }
                .overlay {
                    if turns.isEmpty {
                        VStack(spacing: 12) {
                            Image(systemName: "bubble.left.and.bubble.right.fill")
                                .font(.largeTitle).foregroundStyle(ForgePalette.flameGradient)
                            Text(model.chat.source == nil ? "What would you like to create?" : "What would you like to change?")
                                .font(.title2.bold())
                            Text("Each reply is an image. Continue editing it or choose another starting point.")
                                .foregroundStyle(ForgePalette.muted)
                        }
                    }
                }
                .onAppear { reader.scrollTo("end", anchor: .bottom) }
                .onChange(of: model.chat.id) { reader.scrollTo("end", anchor: .bottom) }
                .onChange(of: turns.last?.status) { reader.scrollTo("end", anchor: .bottom) }
            }
            ChatComposer(input: model.chatInput, seedError: model.chat.draft.seedValidationMessage)
        }
        .padding(26)
        .foregroundStyle(ForgePalette.text)
    }
}

private struct ChatModelSettings: View {
    @Binding var chat: ImageChat
    @State private var expanded = false

    var body: some View {
        let options = chat.draft
        DisclosureGroup(isExpanded: $expanded) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let preset = options.selectedPreset {
                        if let source = chat.source {
                            Toggle("Match source image", isOn: $chat.matchSource)
                                .toggleStyle(.switch).tint(ForgePalette.ember)
                            if chat.matchSource {
                                Text(matchDescription(preset, source: source))
                                    .font(.caption).foregroundStyle(ForgePalette.muted)
                            }
                        }
                        PresetSettings(preset: preset, draft: $chat.draft, matching: chat.matchSource)
                        if options.supportsSeedControl {
                            SeedControlsView(mode: $chat.draft.seedMode, seed: $chat.draft.seed,
                                             isSupported: true, isCustomModel: false,
                                             validationMessage: options.seedValidationMessage)
                        }
                        AdvancedSettings(draft: $chat.draft)
                        Button("Reset model settings") { chat.resetSettings() }
                            .disabled(chat.currentSettings == nil)
                    }
                }
                .id(chat.id.uuidString + chat.settingsKey)
                .frame(maxWidth: 520, alignment: .leading)
                .padding(.vertical, 10).padding(.horizontal, 12)
            }
            .frame(maxHeight: 235)
        } label: {
            HStack(spacing: 12) {
                Label("Model settings", systemImage: "slider.horizontal.3").font(.headline)
                Spacer()
                if chat.matchSource {
                    Label("Match source", systemImage: "link").foregroundStyle(ForgePalette.gold)
                }
                Text(chat.sizeSummary).monospacedDigit()
                Text(options.outputCount == 1 ? "1 image" : "\(options.outputCount) images")
                    .foregroundStyle(ForgePalette.muted)
            }.font(.caption)
        }
        .forgePanel(padding: 12)
    }

    private func matchDescription(_ preset: ImageModelPreset, source: ReferenceImage) -> String {
        guard let size = chat.dimensions else {
            return "Cannot read dimensions for \(source.displayName). Using the model’s automatic or default size."
        }
        let prefix = "Source \(size.dimensionsLabel). "
        if preset.studio == .wan { return prefix + "Closest resolution tier. Wan controls the aspect ratio." }
        if preset.studio == .nano || !preset.capabilities.resolutionOptions.isEmpty {
            return prefix + "Automatic aspect ratio with the nearest resolution tier."
        }
        return prefix + "Using the closest supported canvas, prioritizing the aspect ratio."
    }
}

private struct ChatTurn: View {
    @EnvironmentObject private var model: VisualForgeModel
    let record: GenerationRecord
    @State private var output = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Spacer(minLength: 80)
                HStack {
                    if let source = record.referenceImages?.first {
                        CachedLocalImage(path: source.value, maximumPixelSize: 128)
                            .scaledToFit().frame(width: 48, height: 48)
                    }
                    Text(record.prompt).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                }
                .padding(14)
                .background(ForgePalette.violet.opacity(0.18), in: RoundedRectangle(cornerRadius: 16))
            }
            HStack {
                Image(systemName: "flame.fill").foregroundStyle(ForgePalette.ember)
                Text(ImageModelCatalog.preset(id: record.model)?.displayName ?? record.model).bold()
                Text(record.createdAt, style: .time).foregroundStyle(ForgePalette.muted)
                if record.status.isActive { ProgressView().controlSize(.small) }
                if record.status != .complete { StatusPill(status: record.status) }
            }
            .font(.caption)
            if !record.localPaths.isEmpty {
                let path = record.localPaths[min(output, record.localPaths.count - 1)]
                if record.localPaths.count > 1 {
                    Picker("Image", selection: $output) {
                        ForEach(record.localPaths.indices, id: \.self) { i in Text(String(i + 1)).tag(i) }
                    }.pickerStyle(.segmented).frame(maxWidth: 500)
                }
                CachedLocalImage(path: path, maximumPixelSize: 1200)
                    .scaledToFit().frame(maxWidth: 540, maxHeight: 370)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .outputActions(path)
                HStack {
                    CompareButton(record: record, path: path)
                    Button("Edit this image") { model.chat.source = ReferenceImage(localURL: URL(fileURLWithPath: path)) }
                        .disabled(model.chatJob != nil)
                    Button("Show in Finder") { model.reveal(record) }
                    Button("Open in Forge") { model.reforge(record) }
                }
            }
            if let error = record.errorMessage {
                Text(error).foregroundStyle(ForgePalette.danger).textSelection(.enabled)
                Button("Restore message") {
                    model.chat.source = record.referenceImages?.first
                    model.chatInput.text = record.prompt
                }.disabled(model.chatJob != nil || !model.chatInput.text.isEmpty)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct ChatComposer: View {
    @EnvironmentObject private var model: VisualForgeModel
    @ObservedObject var input: PromptInputModel
    let seedError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let source = model.chat.source {
                HStack {
                    CachedLocalImage(path: source.value, maximumPixelSize: 144)
                        .scaledToFit().frame(width: 58, height: 48).id(source.id)
                    VStack(alignment: .leading) {
                        Text("Editing").foregroundStyle(ForgePalette.gold)
                        Text(source.displayName).lineLimit(1).truncationMode(.middle)
                    }
                    Spacer()
                    Button("Remove image") { model.chat.source = nil }.disabled(model.chatJob != nil)
                }
            }
            if let error = seedError {
                Text(error).foregroundStyle(ForgePalette.danger)
            }
            PromptPresets(input: input)
            TextField(model.chat.source == nil ? "Describe an image…" : "Describe the next change…",
                      text: $input.text, axis: .vertical)
                .lineLimit(2...6)
                .textFieldStyle(.plain)
                .font(.body)
            HStack {
                Button {
                    let panel = NSOpenPanel()
                    panel.allowedContentTypes = [.image]
                    panel.allowsMultipleSelection = false
                    if panel.runModal() == .OK, let url = panel.url {
                        model.chat.source = ReferenceImage(localURL: url)
                    }
                } label: {
                    Label(model.chat.source == nil ? "Attach image" : "Replace image", systemImage: "paperclip")
                }
                .disabled(model.chatJob != nil)
                Text("Sends this message and any attached image to \(model.settings.providerName).")
                    .foregroundStyle(ForgePalette.muted)
                Spacer()
                if let job = model.chatJob {
                    Button(job.status == .queued ? "Remove from queue" : "Cancel generation") { model.cancelJob(job.id) }
                } else {
                    Button { model.sendChat() } label: {
                        Label(model.queueing ? "Queue  ⌘↩" : "Send  ⌘↩", systemImage: "arrow.up.circle.fill")
                    }
                    .buttonStyle(PrimaryForgeButtonStyle())
                    .disabled(input.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || seedError != nil)
                }
            }
        }
        .font(.caption)
        .forgePanel(padding: 16)
    }
}
