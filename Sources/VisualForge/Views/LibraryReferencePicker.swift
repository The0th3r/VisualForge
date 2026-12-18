import SwiftUI

struct LibraryReferencePicker: View {
    @EnvironmentObject private var model: VisualForgeModel
    @Environment(\.dismiss) private var dismiss
    var capability: ReferenceImageCapability? = nil
    var characterReferences: [ReferenceImage]?
    var reservedSlots = 0
    var addToCharacter: (([URL]) -> Void)?
    private var existingImages: [ReferenceImage] { characterReferences ?? model.draft.referenceImages }
    var chooseComparison: ((String) -> Void)? = nil
    @State private var favoritesOnly = false
    @State private var search = ""
    @State private var selection: [String] = []
    @State private var images: [LibraryOutput] = []
    @State private var loaded = false

    private var remaining: Int { capability.map { $0.maximumCount - existingImages.count - reservedSlots } ?? 1 }
    private var filtered: [LibraryOutput] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return images.filter { (!favoritesOnly || model.favorites.contains($0.path)) &&
            (query.isEmpty || $0.searchText.localizedCaseInsensitiveContains(query)) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Label(chooseComparison == nil ? "Library references" : "Choose the before image", systemImage: "photo.stack").font(.title2.bold())
                Spacer()
                Toggle("★ Favorites", isOn: $favoritesOnly).toggleStyle(.button)
                if capability != nil { Text("\(selection.count) of \(remaining) available slots").foregroundStyle(ForgePalette.muted) }
            }
            TextField("Search prompts, characters, models or filenames", text: $search)
                .forgeField()
            let matches = filtered
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 146), spacing: 12)], spacing: 16) {
                    ForEach(matches) { image in
                        tile(image)
                            .overlay(alignment: .topLeading) { FavoriteButton(path: image.path).padding(5) }
                    }
                }.padding(3)
            }
            .overlay {
                if !loaded {
                    ProgressView()
                } else if matches.isEmpty {
                    ContentUnavailableView(search.isEmpty ? "No available library images" : "No matching images",
                                           systemImage: "photo.on.rectangle")
                }
            }
            Divider()
            HStack {
                Text(capability == nil ? "Click an image to compare." : "References are added in selection order.")
                    .font(.caption).foregroundStyle(ForgePalette.muted)
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                if capability != nil {
                    Button("Add references (\(selection.count))") {
                        let urls = selection.map { URL(fileURLWithPath: $0) }
                        if let addToCharacter { addToCharacter(urls) } else { model.addReferenceFiles(urls) }
                        dismiss()
                    }
                    .buttonStyle(PrimaryForgeButtonStyle())
                    .disabled(selection.isEmpty || selection.count > remaining)
                    .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(22)
        .frame(width: 756, height: 560)
        .foregroundStyle(ForgePalette.text)
        .background(ForgeBackground())
        .task {
            let records = model.generations
            images = await Task.detached(priority: .userInitiated) { LibraryOutput.collect(records) }.value
            loaded = true
        }
    }

    private func tile(_ image: LibraryOutput) -> some View {
        let existing = capability != nil && existingImages.contains { $0.value == image.path }
        let index = selection.firstIndex(of: image.path)
        let disabled = existing || (index == nil && selection.count >= remaining)
        return Button {
            if let chooseComparison { chooseComparison(image.path); dismiss(); return }
            if let index { selection.remove(at: index) }
            else if selection.count < remaining { selection.append(image.path) }
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                CachedLocalImage(path: image.path, maximumPixelSize: 360)
                    .scaledToFit().frame(maxWidth: .infinity).frame(height: 124)
                    .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 10))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10)
                        .stroke(index == nil ? ForgePalette.line : ForgePalette.ember, lineWidth: 2))
                    .overlay(alignment: .topTrailing) {
                        if existing || index != nil {
                            Text(index.map { String($0 + (capability?.displayIndexOffset ?? 1) + existingImages.count) } ?? "Added")
                                .font(.caption.bold()).foregroundStyle(.white)
                                .padding(.horizontal, 8).padding(.vertical, 4)
                                .background(existing ? ForgePalette.violet : ForgePalette.ember, in: Capsule())
                                .padding(6)
                        }
                    }
                Text(image.title).font(.caption.bold()).lineLimit(1)
                Text(image.detail).font(.caption2).foregroundStyle(ForgePalette.muted).lineLimit(1)
            }.contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.55 : 1)
        .outputActions(image.path)
        .help(image.prompt)
    }
}
