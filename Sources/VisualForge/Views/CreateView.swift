import AppKit
import SwiftUI

struct CreateView: View {
    @EnvironmentObject private var model: VisualForgeModel
    @State private var showsAdvanced = false
    @FocusState private var promptFocused: Bool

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
        .onAppear {
            if model.draft.prompt.isEmpty { promptFocused = true }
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
            HStack {
                Label("Blueprint", systemImage: "slider.horizontal.3")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(ForgePalette.text)
                Spacer()
                Text("TEXT → IMAGE")
                    .font(.system(size: 9, weight: .heavy, design: .rounded))
                    .tracking(1.2)
                    .foregroundStyle(ForgePalette.violet)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(ForgePalette.violet.opacity(0.12), in: Capsule())
            }

            VStack(alignment: .leading, spacing: 8) {
                ForgeFieldLabel(title: "Prompt", detail: "⌘ ↩ to generate")
                TextEditor(text: $model.draft.prompt)
                    .font(.system(size: 14, weight: .regular, design: .rounded))
                    .foregroundStyle(ForgePalette.text)
                    .scrollContentBackground(.hidden)
                    .padding(10)
                    .frame(minHeight: 126)
                    .background(Color.black.opacity(0.22))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(promptFocused ? ForgePalette.ember.opacity(0.65) : ForgePalette.line, lineWidth: 1)
                    )
                    .focused($promptFocused)
                    .overlay(alignment: .topLeading) {
                        if model.draft.prompt.isEmpty {
                            Text("Describe the scene, composition, light, texture, and mood…")
                                .font(.system(size: 14, design: .rounded))
                                .foregroundStyle(ForgePalette.muted.opacity(0.62))
                                .padding(.horizontal, 15)
                                .padding(.vertical, 18)
                                .allowsHitTesting(false)
                        }
                    }
            }

            VStack(alignment: .leading, spacing: 8) {
                ForgeFieldLabel(title: "Model", detail: "Atlas model ID")
                HStack(spacing: 9) {
                    Image(systemName: "cube.transparent.fill")
                        .foregroundStyle(ForgePalette.electricBlue)
                    TextField("seedream-3.0", text: $model.draft.model)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13, weight: .medium, design: .monospaced))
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
                ForgeFieldLabel(title: "Negative prompt", detail: "optional")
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

            DisclosureGroup(isExpanded: $showsAdvanced) {
                VStack(alignment: .leading, spacing: 7) {
                    Text("Merged into the request. Model and prompt remain controlled above.")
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
                Label("Model-specific JSON", systemImage: "curlybraces")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(ForgePalette.muted)
            }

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
                        Text(model.isGenerating ? "Forging…" : "Forge image")
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(PrimaryForgeButtonStyle())
                .keyboardShortcut(.return, modifiers: [.command])
                .disabled(model.isGenerating || model.draft.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .opacity(model.isGenerating || model.draft.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.55 : 1)
            }
        }
        .forgePanel(padding: 20)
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
                          let path = record.primaryPath,
                          let image = NSImage(contentsOfFile: path) {
                    Image(nsImage: image)
                        .resizable()
                        .interpolation(.high)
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
                    if let path = record.primaryPath, let image = NSImage(contentsOfFile: path) {
                        Button {
                            model.reforge(record)
                        } label: {
                            Image(nsImage: image)
                                .resizable()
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
