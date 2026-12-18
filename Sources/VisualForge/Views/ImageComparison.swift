import SwiftUI

struct CompareButton: View {
    let record: GenerationRecord
    let path: String
    var iconOnly = false
    @State private var presented = false

    var body: some View {
        Button { presented = true } label: {
            if iconOnly { Image(systemName: "rectangle.split.2x1") }
            else { Label("Compare", systemImage: "rectangle.split.2x1") }
        }
        .help("Compare with an earlier image")
        .sheet(isPresented: $presented) {
            let inputs = (record.referenceImages ?? []).filter {
                $0.source == .localFile && ReferenceImage.isAvailable($0.value)
            }.map(\.value)
            ImageComparison(after: path, inputs: inputs + record.localPaths.filter { $0 != path })
        }
    }
}

private struct ImageComparison: View {
    let after: String
    let inputs: [String]
    @Environment(\.dismiss) private var dismiss
    @State private var selected: String?
    @State private var picking = false
    @State private var split = 0.5
    @State private var zoom = 1.0
    @State private var pan = CGSize.zero
    @GestureState private var translation = CGSize.zero
    private var before: String? { selected ?? inputs.first }

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Text("Compare").font(.title2.bold())
                Spacer()
                if !inputs.isEmpty {
                    Menu("Sources") {
                        ForEach(inputs.indices, id: \.self) { i in
                            Button(URL(fileURLWithPath: inputs[i]).lastPathComponent) { selected = inputs[i] }
                        }
                    }.fixedSize()
                }
                Button("Choose from Library…") { picking = true }
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            if let before {
                HStack {
                    Text("Before · " + URL(fileURLWithPath: before).lastPathComponent)
                    Spacer()
                    Text("After · " + URL(fileURLWithPath: after).lastPathComponent)
                }.font(.caption).lineLimit(1).truncationMode(.middle)
                GeometryReader { area in
                    let size = area.size
                    let x = size.width * split
                    ZStack(alignment: .leading) {
                        picture(after, size)
                        picture(before, size).mask(alignment: .leading) {
                            Rectangle().frame(width: x)
                        }
                        Rectangle().fill(.white).frame(width: 2)
                            .overlay {
                                Image(systemName: "arrow.left.and.right")
                                    .padding(7).background(ForgePalette.ember, in: Circle())
                            }
                            .frame(width: 34).contentShape(Rectangle())
                            .offset(x: x - 17)
                            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("comparison"))
                                .onChanged { split = min(1, max(0, $0.location.x / max(size.width, 1))) })
                    }
                    .coordinateSpace(name: "comparison")
                    .clipped()
                }
                HStack {
                    Text("Drag the divider to compare. Drag an image to pan.").font(.caption)
                    Spacer()
                    Image(systemName: "magnifyingglass")
                    Slider(value: $zoom, in: 1...6).frame(width: 150)
                    Text(zoom, format: .percent.precision(.fractionLength(0))).monospacedDigit()
                    Button("Reset") { reset() }
                }
            } else {
                ContentUnavailableView("Choose a before image", systemImage: "photo.stack",
                    description: Text("Select a library image to compare with this result."))
            }
        }
        .padding(20).frame(width: 880, height: 610)
        .foregroundStyle(ForgePalette.text).background(ForgeBackground())
        .sheet(isPresented: $picking) {
            LibraryReferencePicker(chooseComparison: { selected = $0 })
        }
        .onChange(of: before) { reset() }
        .onChange(of: zoom) { old, new in
            let factor = old > 1 ? (new - 1) / (old - 1) : 0
            pan = CGSize(width: pan.width * factor, height: pan.height * factor)
        }
    }

    private func reset() { zoom = 1; split = 0.5; pan = .zero }

    private func picture(_ path: String, _ size: CGSize) -> some View {
        func bounded(_ delta: CGSize) -> CGSize {
            let x = size.width * (zoom - 1) / 2
            let y = size.height * (zoom - 1) / 2
            return CGSize(width: min(x, max(-x, pan.width + delta.width)),
                          height: min(y, max(-y, pan.height + delta.height)))
        }
        return CachedLocalImage(path: path, maximumPixelSize: 4096)
            .scaledToFit().frame(width: size.width, height: size.height)
            .scaleEffect(zoom).offset(bounded(translation)).background(Color.black)
            .contentShape(Rectangle())
            .gesture(DragGesture().updating($translation) { value, state, _ in state = value.translation }
                .onEnded { pan = bounded($0.translation) })
    }
}
