import AppKit
import QuickLook
import SwiftUI

struct LibraryView: View {
    @EnvironmentObject private var model: VisualForgeModel
    @State private var favoritesOnly = false
    @State private var initialOutput = 0
    @State private var quickLook: URL?
    @State private var search = ""
    @State private var selectedRecord: GenerationRecord?
    @State private var openUpscaler = false
    @State private var recordPendingDeletion: GenerationRecord?

    private var filteredRecords: [GenerationRecord] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return model.generations }
        return model.generations.filter {
            $0.prompt.localizedCaseInsensitiveContains(query)
                || $0.model.localizedCaseInsensitiveContains(query)
                || $0.provider.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center) {
                SectionHeading(
                    eyebrow: "Local archive",
                    title: "The library",
                    subtitle: "Every finished image and its recipe, stored on this Mac."
                )
                Spacer()
                Toggle("★ Favorites", isOn: $favoritesOnly).toggleStyle(.button)
                Button { model.revealOutputFolder() } label: {
                    Label("Show in Finder", systemImage: "folder.fill")
                }
                .buttonStyle(SecondaryForgeButtonStyle())
            }
            .padding(.horizontal, 28)
            .padding(.top, 28)
            .padding(.bottom, 18)

            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(ForgePalette.muted)
                TextField("Search prompts, models, or providers", text: $search)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13, design: .rounded))
                    .foregroundStyle(ForgePalette.text)
                if !search.isEmpty {
                    Button { search = "" } label: {
                        Image(systemName: "xmark.circle.fill")
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(ForgePalette.muted)
                }
            }
            .padding(.horizontal, 13)
            .frame(height: 42)
            .background(ForgePalette.steel.opacity(0.72), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(ForgePalette.line, lineWidth: 1)
            )
            .padding(.horizontal, 28)
            .padding(.bottom, 8)
            Text("Drag an image to Forge or Characters in the sidebar to add a reference, or drag to Finder to export.")
                .font(.caption).foregroundStyle(ForgePalette.muted)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 28).padding(.bottom, 12)

            if model.generations.isEmpty {
                emptyState
            } else if favoritesOnly {
                favoriteGrid
            } else if filteredRecords.isEmpty {
                noResults
            } else {
                ScrollView {
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 230, maximum: 310), spacing: 16)],
                        spacing: 16
                    ) {
                        ForEach(filteredRecords) { record in
                            ZStack(alignment: .bottomTrailing) {
                                GenerationCard(record: record)
                                    .onTapGesture { selectedRecord = record }
                                if let path = record.primaryPath {
                                    FavoriteButton(path: path)
                                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                                        .padding(.leading, 10)
                                }

                                Button {
                                    recordPendingDeletion = record
                                } label: {
                                    Image(systemName: "trash.fill")
                                        .font(.system(size: 11, weight: .semibold))
                                        .frame(width: 28, height: 28)
                                        .background(
                                            ForgePalette.danger.opacity(0.12),
                                            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                .stroke(ForgePalette.danger.opacity(0.28), lineWidth: 1)
                                        )
                                }
                                .buttonStyle(.plain)
                                .foregroundStyle(ForgePalette.danger)
                                .disabled(record.status.isActive)
                                .opacity(record.status.isActive ? 0.35 : 1)
                                .padding(10)
                                .help(record.status.isActive ? "Cancel this generation before deleting it" : "Delete from Library")
                            }
                            .contextMenu {
                                if let path = record.primaryPath {
                                    Button("Copy Image") { model.copyImage(path) }
                                    Button("Quick Look") { quickLook = URL(fileURLWithPath: path) }
                                    if record.localPaths.count > 1 {
                                        Menu("Edit in Forge") {
                                            ForEach(record.localPaths.indices, id: \.self) { i in
                                                Button("Image \(i + 1)") { model.editInForge(record, output: i) }
                                            }
                                        }
                                    } else {
                                        Button("Edit in Forge") { model.editInForge(record) }
                                    }
                                    Button("Edit in Chat") { model.newChat(path: path) }
                                }
                                if record.model != UpscaleOptions.model {
                                    Button("Reuse recipe") { model.reforge(record) }
                                }
                                if !record.localPaths.isEmpty {
                                    Button("Upscale…") {
                                        openUpscaler = true
                                        selectedRecord = record
                                    }
                                }
                                if !record.localPaths.isEmpty {
                                    Button("Show in Finder") { model.reveal(record) }
                                }
                                Divider()
                                Button("Delete from Library…", role: .destructive) {
                                    recordPendingDeletion = record
                                }
                                .disabled(record.status.isActive)
                            }
                        }
                    }
                    .padding(.horizontal, 28)
                    .padding(.bottom, 28)
                }
                .scrollIndicators(.hidden)
            }
        }
        .quickLookPreview($quickLook)
        .sheet(item: $selectedRecord, onDismiss: { openUpscaler = false; initialOutput = 0 }) { record in
            GenerationDetailView(outputIndex: initialOutput, record: record, openUpscaler: $openUpscaler)
                .environmentObject(model)
        }
        .alert(
            "Delete from Library?",
            isPresented: Binding(
                get: { recordPendingDeletion != nil },
                set: { if !$0 { recordPendingDeletion = nil } }
            ),
            presenting: recordPendingDeletion
        ) { record in
            Button("Move to Trash", role: .destructive) {
                model.deleteGeneration(record)
                recordPendingDeletion = nil
            }
            Button("Cancel", role: .cancel) {
                recordPendingDeletion = nil
            }
        } message: { record in
            if record.localPaths.isEmpty {
                Text("This removes the saved recipe from the Visual Forge library.")
            } else {
                Text("The generated image files and saved recipe metadata will be moved to the macOS Trash, and the entry will be removed from the Visual Forge library.")
            }
        }
    }

    private var favoriteGrid: some View {
        let records = filteredRecords.filter { !model.favorites.isDisjoint(with: $0.localPaths) }
        return ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 230, maximum: 310), spacing: 16)], spacing: 16) {
                ForEach(records) { record in
                    ForEach(record.localPaths.indices.filter { model.favorites.contains(record.localPaths[$0]) }, id: \.self) { i in
                        let path = record.localPaths[i]
                        VStack(alignment: .leading) {
                            CachedLocalImage(path: path, maximumPixelSize: 640)
                                .scaledToFit().frame(maxWidth: .infinity).frame(height: 180)
                                .outputActions(path)
                                .onTapGesture { initialOutput = i; selectedRecord = record }
                                .overlay(alignment: .topTrailing) { FavoriteButton(path: path).padding(6) }
                            Text(record.prompt).lineLimit(2).font(.caption)
                        }.forgePanel(padding: 10)
                    }
                }
            }.padding(.horizontal, 28)
        }.overlay {
            if records.isEmpty {
                ContentUnavailableView("No matching favorites", systemImage: "star",
                    description: Text("Star any image in the Library. Open a batch to star individual outputs."))
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "square.grid.2x2")
                .font(.system(size: 46, weight: .light))
                .foregroundStyle(ForgePalette.spectralGradient)
            Text("Your archive is waiting")
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundStyle(ForgePalette.text)
            Text("Finished generations will appear here automatically.")
                .font(.system(size: 12, design: .rounded))
                .foregroundStyle(ForgePalette.muted)
            Button {
                model.selection = .create
            } label: {
                Label("Create the first image", systemImage: "flame.fill")
            }
            .buttonStyle(PrimaryForgeButtonStyle())
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var noResults: some View {
        VStack(spacing: 10) {
            Spacer()
            Image(systemName: "magnifyingglass")
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(ForgePalette.muted)
            Text("No recipes match “\(search)”")
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(ForgePalette.text)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct GenerationCard: View {
    let record: GenerationRecord

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack {
                Rectangle().fill(Color.black.opacity(0.28))
                if let path = record.primaryPath, let image = NSImage(contentsOfFile: path) {
                    Image(nsImage: image)
                        .resizable()
                        .interpolation(.medium)
                        .scaledToFill()
                        .onDrag { NSItemProvider(object: URL(fileURLWithPath: path) as NSURL) }
                } else {
                    VStack(spacing: 10) {
                        Image(systemName: record.status.symbol)
                            .font(.system(size: 28, weight: .medium))
                            .foregroundStyle(statusColor)
                        Text(record.status.title)
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(ForgePalette.muted)
                    }
                }
            }
            .frame(height: 174)
            .clipped()
            .overlay(alignment: .topTrailing) {
                StatusPill(status: record.status).padding(10)
            }
            .overlay(alignment: .topLeading) {
                if let references = record.referenceImages, !references.isEmpty {
                    Label("\(references.count) REF", systemImage: "photo.on.rectangle.angled")
                        .font(.system(size: 8, weight: .heavy, design: .rounded))
                        .foregroundStyle(ForgePalette.text)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(Color.black.opacity(0.72), in: Capsule())
                        .padding(10)
                }
            }

            VStack(alignment: .leading, spacing: 9) {
                Text(record.prompt)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(ForgePalette.text)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack {
                    Text(record.model)
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(ForgePalette.electricBlue)
                        .lineLimit(1)
                    Spacer()
                    Text(record.createdAt, format: .dateTime.month(.abbreviated).day().hour().minute())
                        .font(.system(size: 9, weight: .medium, design: .rounded))
                        .foregroundStyle(ForgePalette.muted)
                        .padding(.trailing, 30)
                }
            }
            .padding(13)
        }
        .background(ForgePalette.steel.opacity(0.82))
        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .stroke(ForgePalette.line, lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.2), radius: 16, y: 8)
        .contentShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
    }

    private var statusColor: Color {
        switch record.status {
        case .failed: ForgePalette.danger
        case .cancelled: ForgePalette.muted
        case .complete: ForgePalette.success
        case .queued, .submitting, .generating, .saving: ForgePalette.ember
        }
    }
}

private struct GenerationDetailView: View {
    @State var outputIndex: Int
    @EnvironmentObject private var model: VisualForgeModel
    @Environment(\.dismiss) private var dismiss
    @State private var showsDeleteConfirmation = false
    let record: GenerationRecord
    @Binding var openUpscaler: Bool

    var body: some View {
        ZStack {
            ForgeBackground()
            HStack(spacing: 0) {
                ZStack {
                    Color.black.opacity(0.24)
                    if record.localPaths.indices.contains(outputIndex), let image = NSImage(contentsOfFile: record.localPaths[outputIndex]) {
                        Image(nsImage: image)
                            .resizable()
                            .interpolation(.high)
                            .scaledToFit()
                            .padding(24)
                            .outputActions(record.localPaths[outputIndex], autoFocus: true)
                    } else {
                        Image(systemName: record.status.symbol)
                            .font(.system(size: 50))
                            .foregroundStyle(ForgePalette.muted)
                    }
                }
                .frame(minWidth: 480, maxWidth: .infinity, maxHeight: .infinity)

                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        HStack {
                            BrandLogo(size: 38)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("FORGE RECIPE")
                                    .font(.system(size: 9, weight: .heavy, design: .rounded))
                                    .tracking(1.4)
                                    .foregroundStyle(ForgePalette.ember)
                                Text(record.model)
                                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                                    .foregroundStyle(ForgePalette.text)
                            }
                            Spacer()
                            Button { dismiss() } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 20))
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(ForgePalette.muted)
                        }

                        if record.localPaths.count > 1 {
                            Picker("Image", selection: $outputIndex) {
                                ForEach(record.localPaths.indices, id: \.self) { i in Text("Image \(i+1)").tag(i) }
                            }
                        }
                        if record.localPaths.indices.contains(outputIndex) {
                            HStack {
                                FavoriteButton(path: record.localPaths[outputIndex])
                                Button("Copy Image") { model.copyImage(record.localPaths[outputIndex]) }
                                CompareButton(record: record, path: record.localPaths[outputIndex])
                            }
                            Button {
                                dismiss()
                                model.editInForge(record, output: outputIndex)
                            } label: {
                                Label("Edit in Forge", systemImage: "wand.and.stars")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(SecondaryForgeButtonStyle())
                            Button {
                                model.newChat(path: record.localPaths[outputIndex])
                                dismiss()
                            } label: {
                                Label("Edit in Chat", systemImage: "bubble.left.and.bubble.right")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(SecondaryForgeButtonStyle())
                            UpscalePanel(path: record.localPaths[outputIndex], expanded: $openUpscaler) {
                                model.generate(upscale: $0)
                                dismiss()
                                if model.queueing { model.selection = .create }
                            }
                        }
                        recipeSection(record.model == UpscaleOptions.model ? "Upscale" : "Prompt", text: record.prompt)
                        SeedInformationView(record: record)
                        if let negative = record.negativePrompt, !negative.isEmpty {
                            recipeSection("Negative prompt", text: negative)
                        }
                        if let references = record.referenceImages, !references.isEmpty {
                            recipeSection(
                                "Reference images",
                                text: references.enumerated().map { "\($0.offset + 1). \($0.element.displayName)" }.joined(separator: "\n")
                            )
                        }
                        VStack(alignment: .leading, spacing: 8) {
                            ForgeFieldLabel(title: "Details")
                            detailRow("Provider", record.provider)
                            detailRow("Created", record.createdAt.formatted(date: .abbreviated, time: .shortened))
                            if let predictionID = record.remotePredictionID {
                                detailRow("Prediction", predictionID)
                            }
                            detailRow("Files", "\(record.localPaths.count)")
                            if let references = record.referenceImages, !references.isEmpty {
                                detailRow("References", "\(references.count)")
                            }
                        }

                        if let error = record.errorMessage {
                            Text(error)
                                .font(.system(size: 11, design: .rounded))
                                .foregroundStyle(ForgePalette.danger)
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(ForgePalette.danger.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
                        }

                        HStack(spacing: 10) {
                            if record.model != UpscaleOptions.model {
                                Button {
                                    model.reforge(record)
                                    dismiss()
                                } label: {
                                    Label("Reuse recipe", systemImage: "arrow.clockwise")
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(PrimaryForgeButtonStyle())
                            }

                            if !record.localPaths.isEmpty {
                                Button { model.reveal(record) } label: {
                                    Image(systemName: "folder.fill")
                                }
                                .buttonStyle(SecondaryForgeButtonStyle())
                                .help("Show in Finder")
                            }

                            Button {
                                showsDeleteConfirmation = true
                            } label: {
                                Label("Delete", systemImage: "trash.fill")
                            }
                            .buttonStyle(DestructiveForgeButtonStyle())
                            .disabled(record.status.isActive)
                            .help(record.status.isActive ? "Cancel this generation before deleting it" : "Delete from Library")
                        }
                    }
                    .padding(24)
                }
                .frame(width: 350)
                .background(ForgePalette.night.opacity(0.88))
            }
        }
        .frame(minWidth: 880, minHeight: 620)
        .preferredColorScheme(.dark)
        .alert("Delete from Library?", isPresented: $showsDeleteConfirmation) {
            Button("Move to Trash", role: .destructive) {
                model.deleteGeneration(record)
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            if record.localPaths.isEmpty {
                Text("This removes the saved recipe from the Visual Forge library.")
            } else {
                Text("The generated image files and saved recipe metadata will be moved to the macOS Trash, and the entry will be removed from the Visual Forge library.")
            }
        }
    }

    private func recipeSection(_ title: String, text: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                ForgeFieldLabel(title: title)
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(text, forType: .string)
                } label: {
                    Image(systemName: "doc.on.doc")
                }
                .buttonStyle(.plain)
                .foregroundStyle(ForgePalette.muted)
                .help("Copy")
            }
            Text(text)
                .font(.system(size: 12, design: .rounded))
                .foregroundStyle(ForgePalette.text.opacity(0.9))
                .textSelection(.enabled)
                .lineSpacing(3)
        }
    }

    private func detailRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label)
                .foregroundStyle(ForgePalette.muted)
            Spacer()
            Text(value)
                .foregroundStyle(ForgePalette.text.opacity(0.86))
                .lineLimit(1)
        }
        .font(.system(size: 11, weight: .medium, design: .rounded))
    }
}
