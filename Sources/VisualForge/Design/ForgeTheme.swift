import SwiftUI

enum ForgePalette {
    static let void = Color(hex: 0x080A12)
    static let night = Color(hex: 0x0D1020)
    static let steel = Color(hex: 0x171A2B)
    static let raised = Color(hex: 0x20243A)
    static let line = Color.white.opacity(0.10)
    static let text = Color(hex: 0xF5F3FF)
    static let muted = Color(hex: 0x9A9DB5)
    static let ember = Color(hex: 0xFF6A00)
    static let gold = Color(hex: 0xFFB21A)
    static let violet = Color(hex: 0x8B5CFF)
    static let electricBlue = Color(hex: 0x168CFF)
    static let success = Color(hex: 0x4BD9A0)
    static let danger = Color(hex: 0xFF5D73)

    static let flameGradient = LinearGradient(
        colors: [gold, ember, Color(hex: 0xFF3D00)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let spectralGradient = LinearGradient(
        colors: [violet, electricBlue],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

extension Color {
    init(hex: UInt, alpha: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: alpha
        )
    }
}

extension Bundle {
    var visualForgeLogoURL: URL? {
        url(forResource: "favicon", withExtension: "png", subdirectory: "Brand")
            ?? url(forResource: "favicon", withExtension: "png")
    }
}

struct ForgeBackground: View {
    private let sparks: [(Double, Double, Double)] = [
        (0.12, 0.18, 2.0), (0.22, 0.76, 1.4), (0.38, 0.13, 1.2),
        (0.52, 0.86, 1.8), (0.68, 0.21, 1.2), (0.79, 0.72, 1.6),
        (0.91, 0.34, 1.1), (0.63, 0.61, 1.0), (0.33, 0.48, 1.1)
    ]

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                ForgePalette.void
                RadialGradient(
                    colors: [ForgePalette.violet.opacity(0.13), .clear],
                    center: UnitPoint(x: 0.28, y: 0.1),
                    startRadius: 20,
                    endRadius: proxy.size.width * 0.68
                )
                RadialGradient(
                    colors: [ForgePalette.electricBlue.opacity(0.11), .clear],
                    center: UnitPoint(x: 0.92, y: 0.42),
                    startRadius: 12,
                    endRadius: proxy.size.width * 0.54
                )
                RadialGradient(
                    colors: [ForgePalette.ember.opacity(0.08), .clear],
                    center: UnitPoint(x: 0.58, y: 0.92),
                    startRadius: 8,
                    endRadius: proxy.size.width * 0.42
                )
                ForEach(Array(sparks.enumerated()), id: \.offset) { _, spark in
                    Circle()
                        .fill(ForgePalette.ember.opacity(0.45))
                        .frame(width: spark.2, height: spark.2)
                        .blur(radius: 0.4)
                        .position(x: proxy.size.width * spark.0, y: proxy.size.height * spark.1)
                }
            }
            .ignoresSafeArea()
        }
    }
}

private struct ForgePanelModifier: ViewModifier {
    let padding: CGFloat

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(ForgePalette.steel.opacity(0.78))
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .stroke(ForgePalette.line, lineWidth: 1)
                    )
                    .shadow(color: .black.opacity(0.2), radius: 24, y: 12)
            )
    }
}

extension View {
    func forgePanel(padding: CGFloat = 18) -> some View {
        modifier(ForgePanelModifier(padding: padding))
    }

    func forgeField(multiline: Bool = false) -> some View {
        self
            .textFieldStyle(.plain)
            .padding(.horizontal, 12)
            .padding(.vertical, multiline ? 10 : 0)
            .frame(minHeight: 40, maxHeight: multiline ? nil : 40)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.black.opacity(0.22))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(ForgePalette.line, lineWidth: 1)
                    )
            )
    }
}

struct BrandLogo: View {
    var size: CGFloat

    var body: some View {
        Group {
            if let url = Bundle.module.visualForgeLogoURL,
               let image = NSImage(contentsOf: url) {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
            } else {
                Image(systemName: "flame.fill")
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(ForgePalette.flameGradient)
                    .padding(size * 0.22)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
    }
}

struct ForgeFieldLabel: View {
    let title: String
    var detail: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title.uppercased())
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .tracking(1.2)
                .foregroundStyle(ForgePalette.muted)
            Spacer()
            if let detail {
                Text(detail)
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(ForgePalette.muted.opacity(0.75))
            }
        }
    }
}

struct StatusPill: View {
    let status: GenerationStatus

    var color: Color {
        switch status {
        case .complete: ForgePalette.success
        case .failed: ForgePalette.danger
        case .cancelled: ForgePalette.muted
        case .queued, .submitting, .generating, .saving: ForgePalette.ember
        }
    }

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: status.symbol)
            Text(status.title)
        }
        .font(.system(size: 11, weight: .semibold, design: .rounded))
        .foregroundStyle(color)
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(color.opacity(0.12), in: Capsule())
        .overlay(Capsule().stroke(color.opacity(0.25), lineWidth: 1))
    }
}

struct ConnectionPill: View {
    let connected: Bool

    var body: some View {
        HStack(spacing: 7) {
            Circle()
                .fill(connected ? ForgePalette.success : ForgePalette.muted)
                .frame(width: 7, height: 7)
                .shadow(color: connected ? ForgePalette.success.opacity(0.8) : .clear, radius: 5)
            Text(connected ? "Atlas Cloud ready" : "Connection needed")
        }
        .font(.system(size: 11, weight: .medium, design: .rounded))
        .foregroundStyle(connected ? ForgePalette.text.opacity(0.86) : ForgePalette.muted)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(Color.white.opacity(0.045), in: Capsule())
        .overlay(Capsule().stroke(ForgePalette.line, lineWidth: 1))
    }
}

struct PrimaryForgeButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .bold, design: .rounded))
            .foregroundStyle(Color.white)
            .padding(.horizontal, 18)
            .frame(minHeight: 44)
            .background(ForgePalette.flameGradient, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Color.white.opacity(0.18), lineWidth: 1)
            )
            .shadow(color: ForgePalette.ember.opacity(configuration.isPressed ? 0.18 : 0.38), radius: 16, y: 7)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .opacity(configuration.isPressed ? 0.88 : 1)
    }
}

struct SecondaryForgeButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold, design: .rounded))
            .foregroundStyle(ForgePalette.text.opacity(0.9))
            .padding(.horizontal, 14)
            .frame(minHeight: 38)
            .background(Color.white.opacity(configuration.isPressed ? 0.09 : 0.055))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(ForgePalette.line, lineWidth: 1)
            )
    }
}

struct DestructiveForgeButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold, design: .rounded))
            .foregroundStyle(ForgePalette.danger)
            .padding(.horizontal, 14)
            .frame(minHeight: 38)
            .background(
                ForgePalette.danger.opacity(configuration.isPressed ? 0.18 : 0.10),
                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(ForgePalette.danger.opacity(0.28), lineWidth: 1)
            )
            .opacity(configuration.isPressed ? 0.82 : 1)
    }
}

struct SectionHeading: View {
    let eyebrow: String
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(eyebrow.uppercased())
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .tracking(1.8)
                .foregroundStyle(ForgePalette.ember)
            Text(title)
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .foregroundStyle(ForgePalette.text)
            Text(subtitle)
                .font(.system(size: 13, weight: .regular, design: .rounded))
                .foregroundStyle(ForgePalette.muted)
        }
    }
}
