import AppKit
import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var model: VisualForgeModel
    @State private var draftSettings = ProviderConfiguration.atlasCloudDefault
    @State private var apiKey = ""

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center) {
                SectionHeading(
                    eyebrow: "Provider setup",
                    title: "Connections",
                    subtitle: "Bring your own endpoint. Keep credentials in macOS Keychain."
                )
                Spacer()
                ConnectionPill(connected: model.hasAPIKey)
            }
            .padding(.horizontal, 28)
            .padding(.top, 28)
            .padding(.bottom, 20)

            ScrollView {
                HStack(alignment: .top, spacing: 18) {
                    VStack(spacing: 18) {
                        providerPanel
                        storagePanel
                    }
                    .frame(maxWidth: 620)

                    VStack(spacing: 18) {
                        connectionSummary
                        VStack(alignment: .leading, spacing: 10) {
                            Toggle("Local MCP access", isOn: $model.localControl)
                            Text(model.controlStatus).font(.caption.bold())
                            Text("Apps running as you can read character details and image paths, edit profiles and choose references. Paid generations and Marinara exports require review here.")
                                .font(.caption).foregroundStyle(ForgePalette.muted)
                        }.forgePanel(padding: 16)
                        privacyPanel
                    }
                    .frame(width: 300)
                }
                .frame(maxWidth: .infinity, alignment: .top)
                .padding(.horizontal, 28)
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
        }
        .onAppear { draftSettings = model.settings }
    }

    private var providerPanel: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Label("Atlas Cloud", systemImage: "cloud.fill")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(ForgePalette.text)
                Spacer()
                Text("ASYNC API")
                    .font(.system(size: 9, weight: .heavy, design: .rounded))
                    .tracking(1.1)
                    .foregroundStyle(ForgePalette.electricBlue)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(ForgePalette.electricBlue.opacity(0.11), in: Capsule())
            }

            settingsField("Provider name", hint: nil) {
                TextField("Atlas Cloud", text: $draftSettings.providerName).forgeField()
            }
            settingsField("API base URL", hint: "No trailing slash required") {
                TextField("https://api.atlascloud.ai", text: $draftSettings.baseURL)
                    .forgeField()
                    .font(.system(size: 12, design: .monospaced))
            }

            HStack(alignment: .top, spacing: 12) {
                settingsField("Generation path", hint: "POST") {
                    TextField("/api/v1/model/generateImage", text: $draftSettings.generationPath)
                        .forgeField()
                        .font(.system(size: 11, design: .monospaced))
                }
                settingsField("Prediction path", hint: "GET · keep {id}") {
                    TextField("/api/v1/model/prediction/{id}", text: $draftSettings.predictionPath)
                        .forgeField()
                        .font(.system(size: 11, design: .monospaced))
                }
            }

            settingsField("Default model ID", hint: "Editable for every generation") {
                TextField(ImageModelPreset.seedreamV5Pro.id, text: $draftSettings.defaultModel)
                    .forgeField()
                    .font(.system(size: 12, design: .monospaced))
            }

            settingsField("API key", hint: model.hasAPIKey ? "A key is already stored" : "Required for generation") {
                HStack(spacing: 10) {
                    SecureField(model.hasAPIKey ? "Leave blank to keep current key" : "Paste Atlas Cloud API key", text: $apiKey)
                        .forgeField()
                    if model.hasAPIKey {
                        Button("Remove") {
                            model.clearAPIKey()
                            apiKey = ""
                        }
                        .buttonStyle(SecondaryForgeButtonStyle())
                    }
                }
            }

            HStack {
                Link(destination: URL(string: "https://www.atlascloud.ai/docs/en/models/image")!) {
                    Label("Atlas image API docs", systemImage: "arrow.up.right.square")
                }
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(ForgePalette.electricBlue)
                Spacer()
                Button {
                    model.saveSettings(draftSettings, apiKey: apiKey)
                    apiKey = ""
                } label: {
                    Label("Save connection", systemImage: "checkmark")
                }
                .buttonStyle(PrimaryForgeButtonStyle())
            }
        }
        .forgePanel(padding: 20)
    }

    private var storagePanel: some View {
        VStack(alignment: .leading, spacing: 17) {
            HStack {
                Label("Local storage", systemImage: "internaldrive.fill")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(ForgePalette.text)
                Spacer()
                Text("PNG / JPG / WEBP")
                    .font(.system(size: 9, weight: .heavy, design: .rounded))
                    .tracking(1)
                    .foregroundStyle(ForgePalette.muted)
            }
            settingsField("Output folder", hint: "Images and JSON recipes") {
                HStack(spacing: 10) {
                    HStack(spacing: 9) {
                        Image(systemName: "folder.fill")
                            .foregroundStyle(ForgePalette.violet)
                        Text(draftSettings.outputFolder)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(ForgePalette.text.opacity(0.84))
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    .padding(.horizontal, 12)
                    .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
                    .background(Color.black.opacity(0.22), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(ForgePalette.line, lineWidth: 1)
                    )
                    Button("Choose…") { chooseOutputFolder() }
                        .buttonStyle(SecondaryForgeButtonStyle())
                }
            }

            HStack {
                Text("Polling interval")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(ForgePalette.muted)
                Spacer()
                Stepper(value: $draftSettings.pollingInterval, in: 1...10, step: 0.5) {
                    Text("\(draftSettings.pollingInterval, specifier: "%.1f") s")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(ForgePalette.text)
                }
                .frame(width: 135)
            }
        }
        .forgePanel(padding: 20)
    }

    private var connectionSummary: some View {
        VStack(alignment: .leading, spacing: 16) {
            BrandLogo(size: 70)
            VStack(alignment: .leading, spacing: 5) {
                Text(model.hasAPIKey ? "READY TO FORGE" : "SETUP REQUIRED")
                    .font(.system(size: 10, weight: .heavy, design: .rounded))
                    .tracking(1.5)
                    .foregroundStyle(model.hasAPIKey ? ForgePalette.success : ForgePalette.ember)
                Text(model.hasAPIKey ? "Provider configured" : "Add your API key")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundStyle(ForgePalette.text)
            }
            Divider().overlay(ForgePalette.line)
            summaryRow("Provider", model.settings.providerName)
            summaryRow("Model", model.settings.defaultModel)
            summaryRow("Storage", "Local only")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgePanel(padding: 20)
    }

    private var privacyPanel: some View {
        VStack(alignment: .leading, spacing: 13) {
            Label("Local-first by design", systemImage: "lock.shield.fill")
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundStyle(ForgePalette.text)
            Text("Your key is stored as a macOS Keychain item. Prompts go only to the endpoint you configure. Downloaded images and recipe metadata stay in your chosen folder.")
                .font(.system(size: 11, design: .rounded))
                .foregroundStyle(ForgePalette.muted)
                .lineSpacing(4)
            Text("Visual Forge does not include analytics or its own relay service.")
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundStyle(ForgePalette.violet)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgePanel(padding: 18)
    }

    private func settingsField<Content: View>(
        _ title: String,
        hint: String?,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            ForgeFieldLabel(title: title, detail: hint)
            content()
        }
    }

    private func summaryRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label).foregroundStyle(ForgePalette.muted)
            Spacer()
            Text(value)
                .foregroundStyle(ForgePalette.text.opacity(0.86))
                .lineLimit(1)
        }
        .font(.system(size: 11, weight: .medium, design: .rounded))
    }

    private func chooseOutputFolder() {
        let panel = NSOpenPanel()
        panel.title = "Choose where Visual Forge saves images"
        panel.prompt = "Choose Folder"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.directoryURL = URL(fileURLWithPath: draftSettings.outputFolder, isDirectory: true)
        if panel.runModal() == .OK, let url = panel.url {
            draftSettings.outputFolder = url.path
        }
    }
}
