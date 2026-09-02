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
    }
}

private struct ForgeSidebar: View {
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
                }
            }
            .padding(.horizontal, 12)

            Spacer()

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
