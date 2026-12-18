import SwiftUI

struct StudioControls: View {
    let studio: StudioModel
    @Binding var draft: GenerationDraft
    var sprite = false
    var matching = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let layer = draft.activeLayer {
                HStack {
                    CachedLocalImage(path: layer.file.value, maximumPixelSize: 128)
                        .scaledToFit().frame(width: 56, height: 48)
                    Text(layer.key == "markup" ? "Markup on image 1" : "Mask on image 1")
                    Spacer()
                    Button("Remove") { draft.layer = nil }
                }
            }
            if studio == .turbo {
                Stepper("Width  \(draft.studioOptions.width) px", value: $draft.studioOptions.width, in: 512...2048, step: 16)
                Stepper("Height  \(draft.studioOptions.height) px", value: $draft.studioOptions.height, in: 512...2048, step: 16)
                Button("Swap dimensions") {
                    let width = draft.studioOptions.width
                    draft.studioOptions.width = draft.studioOptions.height
                    draft.studioOptions.height = width
                }
            }
            ForEach(studio.fields(edit: draft.isEditing).filter {
                (!sprite || !["background", "output_format", "size", "aspect_ratio"].contains($0.id)) &&
                (!matching || !["size", "aspect_ratio", "resolution"].contains($0.id))
            }) { field in
                Picker(field.title, selection: Binding(
                    get: { draft.studioOptions.choice(field) },
                    set: { value in
                        var values = draft.studioOptions.values
                        values[field.id] = .string(value)
                        if values["background"] == .string("transparent"), values["output_format"] == .string("jpeg") {
                            if field.id == "background" { values["output_format"] = .string("png") }
                            else { values["background"] = .string("opaque") }
                        }
                        draft.studioOptions.values = values
                    }
                )) {
                    ForEach(field.choices, id: \.self) { value in
                        Text(value.uppercased()).tag(value)
                    }
                }
            }
            ForEach(studio.switches) { field in
                Toggle(field.title, isOn: Binding(
                    get: { draft.studioOptions.flag(field) },
                    set: { draft.studioOptions.values[field.id] = .bool($0) }
                ))
            }
            if studio == .wan && !draft.isEditing {
                ForgeFieldLabel(title: "Palette", detail: "Optional · 3–10 colors · 100% total")
                TextField("#FF8833 50, #442299 30, #2244FF 20", text: $draft.studioOptions.palette)
                    .forgeField()
            }
        }
        .font(.system(size: 12, weight: .medium, design: .rounded))
    }
}
