import SwiftUI

struct RootView: View {
    @EnvironmentObject private var model: VisualForgeModel

    var body: some View {
        ZStack(alignment: .top) {
            ForgeBackground()
            HStack(spacing: 0) {
                ForgeSidebar()
                    .frame(width: 224)
                Rectangle()
                    .fill(ForgePalette.line)
                    .frame(width: 1)
                Group {
                    switch model.selection {
                    case .create: CreateView()
                    case .chat: ChatView()
                    case .characters: CharactersView()
                    case .library: LibraryView()
                    case .settings: SettingsView()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            if let notice = model.notice {
                ForgeNoticeView(notice: notice)
                    .padding(.top, 18)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .zIndex(10)
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.84), value: model.notice)
        .background(ForgePalette.void)
        .sheet(item: $model.exportReview) { record in
            if let profile = model.characters.first(where: { $0.id == record.characterID }) {
                MarinaraExportView(profile: Binding(get: {
                    model.characters.first { $0.id == record.characterID } ?? profile
                }, set: { edited in
                    if let i = model.characters.firstIndex(where: { $0.id == edited.id }) {
                        model.characters[i] = edited
                    }
                }), record: record)
            }
        }
    }
}

private struct ForgeSidebar: View {
    @State private var dropSection: AppSection?
    @State private var showQueue = false
    @EnvironmentObject private var model: VisualForgeModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                BrandLogo(size: 48)
                VStack(alignment: .leading, spacing: 1) {
                    Text("VISUAL")
                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                        .tracking(2.4)
                        .foregroundStyle(ForgePalette.muted)
                    Text("FORGE")
                        .font(.system(size: 19, weight: .black, design: .rounded))
                        .tracking(1.1)
                        .foregroundStyle(ForgePalette.text)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 27)
            .padding(.bottom, 34)

            VStack(spacing: 7) {
                ForEach(AppSection.allCases) { section in
                    Button {
                        model.selection = section
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: section.symbol)
                                .font(.system(size: 14, weight: .semibold))
                                .frame(width: 18)
                            Text(section.title)
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                            Spacer()
                            if section == .library, !model.generations.isEmpty {
                                Text("\(model.generations.count)")
                                    .font(.system(size: 10, weight: .bold, design: .rounded))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(Color.white.opacity(0.08), in: Capsule())
                            }
                        }
                        .foregroundStyle(model.selection == section ? ForgePalette.text : ForgePalette.muted)
                        .padding(.horizontal, 13)
                        .frame(height: 42)
                        .background {
                            if model.selection == section {
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .fill(ForgePalette.violet.opacity(0.16))
                                    .overlay(alignment: .leading) {
                                        Capsule()
                                            .fill(ForgePalette.spectralGradient)
                                            .frame(width: 3, height: 22)
                                            .padding(.leading, 1)
                                    }
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                                            .stroke(ForgePalette.violet.opacity(0.22), lineWidth: 1)
                                    )
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .overlay(RoundedRectangle(cornerRadius: 11).stroke(dropSection == section ? ForgePalette.ember : .clear, lineWidth: 2))
                    .dropDestination(for: URL.self) { urls, _ in
                        model.dropReferences(urls, into: section)
                    } isTargeted: { hovering in
                        if section == .create || section == .characters {
                            if hovering { dropSection = section } else if dropSection == section { dropSection = nil }
                        }
                    }
                }
            }
            .padding(.horizontal, 12)

            Spacer()

            Button { showQueue.toggle() } label: {
                HStack {
                    Label(model.queuePaused ? "Queue paused" : "Queue", systemImage: "list.bullet.rectangle")
                    Spacer()
                    Text("\(model.jobs.count)").monospacedDigit()
                }
            }
            .buttonStyle(SecondaryForgeButtonStyle())
            .padding(.horizontal, 12).padding(.bottom, 10)
            .popover(isPresented: $showQueue, arrowEdge: .trailing) {
                QueuePanel().environmentObject(model)
            }

            if let current = model.currentGeneration {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("ACTIVE FORGE")
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                            .tracking(1.2)
                            .foregroundStyle(ForgePalette.ember)
                        Spacer()
                        ProgressView().controlSize(.small).tint(ForgePalette.ember)
                    }
                    Text(current.prompt)
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(ForgePalette.text.opacity(0.82))
                        .lineLimit(2)
                    Text(current.status.title)
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(ForgePalette.muted)
                }
                .forgePanel(padding: 13)
                .padding(.horizontal, 12)
                .padding(.bottom, 12)
            }

            VStack(alignment: .leading, spacing: 10) {
                ConnectionPill(connected: model.hasAPIKey)
                Text("Keys stay in macOS Keychain.\nImages stay on this Mac.")
                    .font(.system(size: 10, weight: .regular, design: .rounded))
                    .foregroundStyle(ForgePalette.muted.opacity(0.72))
                    .lineSpacing(2)
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 20)
        }
        .background(ForgePalette.night.opacity(0.74))
    }
}

private struct ForgeNoticeView: View {
    let notice: ForgeNotice

    private var color: Color {
        switch notice.kind {
        case .success: ForgePalette.success
        case .error: ForgePalette.danger
        case .info: ForgePalette.electricBlue
        }
    }

    private var symbol: String {
        switch notice.kind {
        case .success: "checkmark.circle.fill"
        case .error: "exclamationmark.triangle.fill"
        case .info: "info.circle.fill"
        }
    }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).foregroundStyle(color)
            Text(notice.message)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(ForgePalette.text)
        }
        .padding(.horizontal, 15)
        .frame(minHeight: 42)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().stroke(color.opacity(0.35), lineWidth: 1))
        .shadow(color: .black.opacity(0.36), radius: 18, y: 8)
    }
}

private struct QueuePanel: View {
    @EnvironmentObject private var model: VisualForgeModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Generation queue").font(.headline)
                Spacer()
                Button(model.queuePaused ? "Resume" : "Pause queue") { model.toggleQueue() }
            }
            Text(model.queuePaused ? "Paused after the current job. Resume to submit waiting requests." :
                    "One request at a time. Keep Visual Forge open. Each submission may incur charges.")
                .font(.caption).foregroundStyle(.secondary)
            if model.jobs.isEmpty {
                Label("No pending requests", systemImage: "checkmark.circle")
            } else {
                ScrollView {
                    VStack(spacing: 10) {
                        ForEach(model.jobs) { job in
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(job.characterName ?? ImageModelCatalog.preset(id: job.model)?.displayName ?? job.model)
                                        .font(.headline).lineLimit(1)
                                    Text(job.prompt).lineLimit(2).help(job.prompt)
                                    StatusPill(status: job.status)
                                }
                                Spacer()
                                Button(job.status == .queued ? "Remove" : "Cancel") { model.cancelJob(job.id) }
                                    .disabled(job.status == .saving)
                            }
                            Divider()
                        }
                    }
                }.frame(maxHeight: 300)
                Text("Cancelling a submitted job stops local tracking. The provider may still bill it.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }.padding(18).frame(width: 380)
    }
}
