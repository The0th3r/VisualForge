import SwiftUI

struct UpscalePanel: View {
    @EnvironmentObject private var model: VisualForgeModel
    let path: String
    @Binding var expanded: Bool
    let submit: (GenerationRequest) -> Void
    @State private var options = UpscaleOptions()

    var body: some View {
        DisclosureGroup("Upscale with Topaz Standard V2", isExpanded: $expanded) {
            VStack(alignment: .leading, spacing: 12) {
                Stepper("Scale \(options.factor, specifier: "%.1f")×", value: $options.factor, in: 1...4, step: 0.5)
                Picker("Enhance", selection: $options.subject) {
                    ForEach(["all", "foreground", "background"], id: \.self) { Text($0.capitalized).tag($0) }
                }
                ForEach(["denoise", "sharpen", "fix_compression"], id: \.self) { key in
                    let value = options.adjustments[key]
                    Toggle(key.replacingOccurrences(of: "_", with: " ").capitalized + (value == nil ? " · Auto" : ""),
                           isOn: Binding(get: { options.adjustments[key] != nil },
                                         set: { options.adjustments[key] = $0 ? 0.5 : nil }))
                    if value != nil {
                        Slider(value: Binding(get: { options.adjustments[key] ?? 0.5 },
                                              set: { options.adjustments[key] = $0 }), in: 0...1)
                    }
                }
                Toggle("Face enhancement", isOn: $options.face)
                if options.face {
                    Slider(value: $options.strength, in: 0...1) { Text("Strength") }
                    Slider(value: $options.creativity, in: 0...1) { Text("Creativity") }
                }
                Picker("Format", selection: $options.format) {
                    Text("PNG").tag("png")
                    Text("JPEG").tag("jpeg")
                }
                Text("Uploads this image to \(model.settings.providerName) for processing. Billed by output megapixels. Saves a new copy.")
                    .foregroundStyle(ForgePalette.muted)
                Button(model.queueing ? "Queue upscale" : "Upload and upscale") { submit(options.request(path: path)) }
                    .buttonStyle(PrimaryForgeButtonStyle())
            }
            .padding(.top, 10)
        }
        .font(.system(size: 12, weight: .medium, design: .rounded))
    }
}
