import AppKit
import SwiftUI

struct SeedControlsView: View {
    @Binding var mode: SeedMode
    @Binding var seed: String
    let isSupported: Bool
    let isCustomModel: Bool
    let validationMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            ForgeFieldLabel(title: "Seed", detail: isSupported ? "variation control" : "unavailable")
            if isSupported {
                Picker("Seed mode", selection: $mode) {
                    ForEach(SeedMode.allCases) { option in
                        Text(option.title).tag(option)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)

                if mode == .fixed {
                    HStack(spacing: 8) {
                        TextField("Enter seed", text: $seed)
                            .forgeField()
                            .font(.system(size: 12, weight: .medium, design: .monospaced))
                            .accessibilityLabel("Fixed seed")
                        Button {
                            seed = String(GenerationSeed.random())
                        } label: {
                            Image(systemName: "dice")
                        }
                        .buttonStyle(SecondaryForgeButtonStyle())
                        .help("Choose a new fixed seed")
                        .accessibilityLabel("Choose a new fixed seed")
                    }
                }

                Text(description)
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(ForgePalette.muted)
                if isCustomModel, mode != .providerDefault {
                    Text("Use with a model that accepts the seed parameter. Reproducibility depends on the model and settings.")
                        .font(.system(size: 10, design: .rounded))
                        .foregroundStyle(ForgePalette.muted)
                }
                if let validationMessage {
                    Label(validationMessage, systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: 10, design: .rounded))
                        .foregroundStyle(ForgePalette.danger)
                }
            } else {
                Label("This model does not expose seed control through Atlas Cloud.", systemImage: "info.circle")
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(ForgePalette.muted)
            }
        }
    }

    private var description: String {
        switch mode {
        case .providerDefault:
            "Let the model choose. A seed can only be saved if the provider reports it."
        case .random:
            "A new seed is chosen for each generation request and saved with the images."
        case .fixed:
            "Reuse this number for each request. Keep the same prompt and settings to reproduce a result."
        }
    }
}

struct SeedInformationView: View {
    let record: GenerationRecord

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForgeFieldLabel(title: "Seed")
            if let seed = record.requestedSeed {
                CopyableSeedRow(
                    title: record.seedMode == .random ? "Request · random" : "Request · fixed",
                    seed: seed
                )
            }
            if let seed = record.reportedSeed {
                CopyableSeedRow(title: "Provider reported", seed: seed)
            }
            if let outputSeeds = record.outputSeeds {
                ForEach(outputSeeds.indices, id: \.self) { index in
                    if let seed = outputSeeds[index] {
                        CopyableSeedRow(title: "Image \(index + 1)", seed: seed)
                    }
                }
            }
            if record.requestedSeed == nil, record.reportedSeed == nil,
               !(record.outputSeeds?.contains(where: { $0 != nil }) ?? false) {
                Text("Unavailable — no seed was recorded or returned by the provider.")
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(ForgePalette.muted)
            } else if record.localPaths.count > 1, record.requestedSeed != nil {
                Text("The request seed applies to the batch. Individual image seeds are shown only when the provider reports them.")
                    .font(.system(size: 10, design: .rounded))
                    .foregroundStyle(ForgePalette.muted)
            }
        }
    }
}

private struct CopyableSeedRow: View {
    let title: String
    let seed: Int
    @State private var copied = false

    var body: some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.system(size: 11, design: .rounded))
                .foregroundStyle(ForgePalette.muted)
            Spacer(minLength: 4)
            Text(String(seed))
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .foregroundStyle(ForgePalette.text)
                .textSelection(.enabled)
            Button {
                NSPasteboard.general.clearContents()
                copied = NSPasteboard.general.setString(String(seed), forType: .string)
            } label: {
                Image(systemName: copied ? "checkmark" : "doc.on.doc")
            }
            .buttonStyle(.plain)
            .foregroundStyle(copied ? ForgePalette.success : ForgePalette.electricBlue)
            .help(copied ? "Seed copied" : "Copy seed")
            .accessibilityLabel("Copy \(title.lowercased()) seed")
            .task(id: copied) {
                guard copied else { return }
                try? await Task.sleep(for: .seconds(2))
                if !Task.isCancelled { copied = false }
            }
            .onChange(of: seed) { _, _ in copied = false }
        }
    }
}
