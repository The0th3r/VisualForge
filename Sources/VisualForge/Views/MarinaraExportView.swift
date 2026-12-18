import SwiftUI

struct SpriteSettings: View {
    @Binding var sheet: SpriteSheet

    var body: some View {
        Picker("Sprites", selection: Binding(get: { sheet.kind }, set: { kind in
            sheet = SpriteSheet(kind: kind, custom: kind == .talking ? "neutral" : "")
        })) {
            ForEach(SpriteSheet.Kind.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }
        if sheet.kind == .talking {
            Picker("Expression", selection: $sheet.custom) {
                ForEach(SpriteSheet.feelings, id: \.self) { Text($0.capitalized).tag($0) }
            }
            Text("3 × 1 · Face, blink and talk").font(.caption)
        } else {
            gridControls
        }
        Label("Transparent PNG", systemImage: "square.dashed").font(.caption)
    }

    @ViewBuilder private var gridControls: some View {
        Picker("Grid", selection: Binding(get: { sheet.count }, set: { sheet = SpriteSheet(kind: sheet.kind, count: $0) })) {
            ForEach(SpriteSheet.counts, id: \.self) { count in
                Text("\(count)  ·  " + SpriteSheet(count: count).grid).tag(count)
            }
        }
        ForgeFieldLabel(title: "Cell labels", detail: "Left to right, row by row")
        TextField("Comma-separated labels", text: Binding(
            get: { sheet.custom.isEmpty ? sheet.defaults.joined(separator: ", ") : sheet.custom },
            set: { sheet.custom = $0 }
        ), axis: .vertical).lineLimit(2...7).forgeField(multiline: true)
        Button("Reset labels") { sheet.custom = "" }.disabled(sheet.custom.isEmpty)
        if (try? sheet.validatedNames()) == nil {
            Text("Enter \(sheet.count) unique labels, separated by commas. Use letters A–Z, numbers and spaces.").foregroundStyle(ForgePalette.gold)
        }
    }
}

struct MarinaraExportView: View {
    @Binding var profile: CharacterProfile
    let record: GenerationRecord
    @Environment(\.dismiss) private var dismiss
    @AppStorage("marinaraPort") private var port = "7860"
    @State private var assets: [MarinaraAsset] = []
    @State private var busy = true
    @State private var message = ""
    @State private var verified: String?
    @State private var replace = false
    @State private var finished = false
    private var persona: Bool { profile.exportToPersona == true }
    private var owner: String { persona ? "Persona" : "Character" }
    private var destination: MarinaraClient {
        let id = (persona ? profile.personaID : profile.marinaraID) ?? ""
        return MarinaraClient(id: id.trimmingCharacters(in: .whitespacesAndNewlines), port: UInt16(port) ?? 0, persona: persona)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Export to Marinara").font(.title2.bold())
            HStack {
                Picker("Destination", selection: Binding(get: { persona }, set: { profile.exportToPersona = $0 })) {
                    Text("Character").tag(false)
                    Text("Persona").tag(true)
                }.pickerStyle(.segmented).labelsHidden().frame(width: 190)
                TextField(owner + " ID", text: Binding(
                    get: { (persona ? profile.personaID : profile.marinaraID) ?? "" },
                    set: { if persona { profile.personaID = $0 } else { profile.marinaraID = $0 } }
                )).forgeField()
                Text("Local port")
                TextField("7860", text: $port).frame(width: 62)
            }.disabled(busy || finished)
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: record.spriteSheet?.columns ?? 1)) {
                    ForEach(assets, id: \.label) { item in
                        VStack {
                            if let image = NSImage(data: item.png) {
                                Image(nsImage: image).resizable().scaledToFit()
                                    .frame(height: assets.count > 1 ? 134 : 290)
                                    .frame(maxWidth: .infinity).background(.gray.opacity(0.35), in: RoundedRectangle(cornerRadius: 8))
                            }
                            Text(item.label).font(.caption)
                        }
                    }
                }
            }
            if record.spriteSheet != nil {
                Text("Check each crop and label. Export stops at the first conflict unless replacement is enabled.")
                Toggle("Replace matching sprites in the default folder", isOn: $replace).disabled(busy || finished)
            } else {
                Text(record.characterStep == .avatar ? "This replaces the current avatar." :
                    "This adds the image to the gallery and enables it as the active character reference.")
            }
            if !message.isEmpty { Text(message).textSelection(.enabled).foregroundStyle(ForgePalette.gold) }
            HStack {
                if busy { ProgressView().controlSize(.small) }
                Spacer()
                Button(finished ? "Done" : "Cancel") { dismiss() }.disabled(busy)
                if !finished {
                    Button("Check destination…") { verify() }.buttonStyle(PrimaryForgeButtonStyle())
                        .disabled(busy || assets.isEmpty || destination.id.isEmpty)
                }
            }
        }
        .padding(24).frame(width: 680, height: 610)
        .interactiveDismissDisabled(busy)
        .task {
            do {
                let snapshot = record
                assets = try await Task.detached { try MarinaraAsset.prepare(snapshot) }.value
            } catch { message = error.localizedDescription }
            busy = false
        }
        .alert("Export to \(owner.lowercased()) \(verified ?? "")?", isPresented: Binding(
            get: { verified != nil }, set: { if !$0 { verified = nil } }
        )) {
            Button("Export") { upload() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("\(owner) ID \(destination.id) · \(assets.count) image(s)" + (replace ? "\nMatching sprites will be replaced." : ""))
        }
    }

    private func verify() {
        busy = true
        message = ""
        Task {
            defer { busy = false }
            do { verified = try await destination.verify() }
            catch { message = error.localizedDescription }
        }
    }

    private func upload() {
        guard let stage = record.characterStep else { return }
        busy = true
        Task {
            defer { busy = false }
            do {
                try await destination.export(assets, stage: stage, replace: replace)
                finished = true
                message = "Export complete. Refresh Marinara to see the changes."
            } catch { message = error.localizedDescription }
        }
    }
}
