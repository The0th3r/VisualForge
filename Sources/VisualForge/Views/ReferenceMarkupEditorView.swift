import AppKit
import SwiftUI

struct ReferenceMarkupEditorView: View {
    @EnvironmentObject private var model: VisualForgeModel
    @Environment(\.dismiss) private var dismiss

    let reference: ReferenceImage
    var characterLayers: [String]? = nil
    var saveCharacterEdit: ((Data, String) async throws -> Void)? = nil

    @State private var sourceImage: NSImage?
    @State private var marks: [ImageMark] = []
    @State private var activeMark: ImageMark?
    @State private var selectedMarkID: UUID?
    @State private var transformSession: MarkTransformSession?
    @State private var selectedTool: ImageMarkupTool = .rectangle
    @State private var selectedColor = MarkupPaletteColor.palette[0]
    @State private var lineWidth = 6.0
    @State private var automaticallyNumbersMarks = true
    @State private var loadError: String?
    @State private var saveError: String?
    @State private var isSaving = false
    @State private var layer = ""
    private var masking: Bool { layer == "mask" || layer == "mask_image" }
    private var layerKeys: [String] {
        if let characterLayers { return characterLayers }
        guard model.draft.referenceImages.first?.id == reference.id else { return [] }
        return model.draft.selectedPreset?.studio?.layerKeys() ?? []
    }

    var body: some View {
        ZStack {
            ForgeBackground()
            VStack(spacing: 0) {
                header
                Divider().overlay(ForgePalette.line)
                HStack(spacing: 0) {
                    canvasStage
                    Divider().overlay(ForgePalette.line)
                    inspector
                        .frame(width: 238)
                }
                Divider().overlay(ForgePalette.line)
                footer
            }
        }
        .frame(minWidth: 960, minHeight: 700)
        .preferredColorScheme(.dark)
        .interactiveDismissDisabled(isSaving)
        .onDeleteCommand {
            deleteSelectedMark()
        }
        .task(id: reference.id) {
            if layerKeys.contains("markup") { layer = "markup" }
            await loadReferenceImage()
        }
    }

    private var header: some View {
        HStack(spacing: 13) {
            BrandLogo(size: 42)
            VStack(alignment: .leading, spacing: 3) {
                Text("REFERENCE MARKUP")
                    .font(.system(size: 9, weight: .heavy, design: .rounded))
                    .tracking(1.5)
                    .foregroundStyle(ForgePalette.ember)
                Text(reference.displayName)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(ForgePalette.text)
                    .lineLimit(1)
            }
            Spacer()
            Label("The original image is never changed", systemImage: "lock.shield.fill")
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundStyle(ForgePalette.success)
            Button { dismiss() } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 20))
            }
            .buttonStyle(.plain)
            .foregroundStyle(ForgePalette.muted)
            .disabled(isSaving)
        }
        .padding(.horizontal, 20)
        .frame(height: 72)
        .background(ForgePalette.night.opacity(0.84))
    }

    @ViewBuilder
    private var canvasStage: some View {
        GeometryReader { proxy in
            ZStack {
                Color.black.opacity(0.34)
                checkerboard.opacity(0.32)

                if let sourceImage {
                    let imageRect = ImageMarkupGeometry.aspectFitRect(
                        imageSize: sourceImage.size,
                        in: CGRect(origin: .zero, size: proxy.size).insetBy(dx: 24, dy: 24)
                    )

                    Image(nsImage: sourceImage)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .frame(width: imageRect.width, height: imageRect.height)
                        .position(x: imageRect.midX, y: imageRect.midY)

                    MarkupOverlay(
                        masking: masking,
                        marks: marks,
                        activeMark: activeMark,
                        selectedMarkID: selectedTool == .select ? selectedMarkID : nil
                    )
                        .frame(width: imageRect.width, height: imageRect.height)
                        .contentShape(Rectangle())
                        .gesture(markupGesture(canvasSize: imageRect.size))
                        .position(x: imageRect.midX, y: imageRect.midY)

                    Rectangle()
                        .stroke(ForgePalette.ember.opacity(0.34), lineWidth: 1)
                        .frame(width: imageRect.width, height: imageRect.height)
                        .position(x: imageRect.midX, y: imageRect.midY)
                        .allowsHitTesting(false)
                } else if let loadError {
                    VStack(spacing: 12) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 30))
                            .foregroundStyle(ForgePalette.danger)
                        Text("Could not open this reference")
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(ForgePalette.text)
                        Text(loadError)
                            .font(.system(size: 11, design: .rounded))
                            .foregroundStyle(ForgePalette.muted)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 380)
                        Button("Try again") {
                            Task { await loadReferenceImage() }
                        }
                        .buttonStyle(SecondaryForgeButtonStyle())
                    }
                } else {
                    VStack(spacing: 12) {
                        ProgressView().controlSize(.large).tint(ForgePalette.ember)
                        Text(reference.source == .remoteURL ? "Downloading reference…" : "Opening reference…")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(ForgePalette.muted)
                    }
                }
            }
            .clipped()
        }
    }

    private var inspector: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                if !layerKeys.isEmpty {
                    Picker("Output", selection: $layer) {
                        Text("Marked copy").tag("")
                        ForEach(layerKeys, id: \.self) { key in
                            Text(key == "markup" ? "Markup layer" : "Mask").tag(key)
                        }
                    }
                    if masking {
                        Text("Paint or draw filled shapes over the region to change. The rest is protected.")
                            .font(.caption)
                    }
                }
                VStack(alignment: .leading, spacing: 9) {
                    ForgeFieldLabel(title: "Tool")
                    ForEach(ImageMarkupTool.allCases) { tool in
                        Button {
                            selectedTool = tool
                            activeMark = nil
                            transformSession = nil
                            if tool != .select {
                                selectedMarkID = nil
                            }
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: tool.symbol)
                                    .frame(width: 18)
                                Text(tool.title)
                                Spacer()
                                if selectedTool == tool {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(ForgePalette.ember)
                                }
                            }
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(selectedTool == tool ? ForgePalette.text : ForgePalette.muted)
                            .padding(.horizontal, 11)
                            .frame(height: 38)
                            .background(
                                selectedTool == tool ? ForgePalette.ember.opacity(0.13) : Color.black.opacity(0.16),
                                in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .stroke(selectedTool == tool ? ForgePalette.ember.opacity(0.34) : ForgePalette.line)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }

                if !masking {
                VStack(alignment: .leading, spacing: 10) {
                    ForgeFieldLabel(title: "Mark color", detail: selectedColor.title)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 9), count: 4), spacing: 9) {
                        ForEach(MarkupPaletteColor.palette) { color in
                            Button {
                                selectedColor = color
                            } label: {
                                Circle()
                                    .fill(color.swiftUIColor)
                                    .frame(width: 29, height: 29)
                                    .overlay(
                                        Circle().stroke(Color.white.opacity(selectedColor == color ? 0.95 : 0.22), lineWidth: selectedColor == color ? 3 : 1)
                                    )
                                    .shadow(color: color.swiftUIColor.opacity(0.34), radius: 5)
                            }
                            .buttonStyle(.plain)
                            .help(color.title)
                        }
                    }
                }
                .disabled(selectedTool == .select)
                .opacity(selectedTool == .select ? 0.45 : 1)

                }
                VStack(alignment: .leading, spacing: 9) {
                    ForgeFieldLabel(title: "Stroke width", detail: "\(Int(lineWidth)) pt")
                    Slider(value: $lineWidth, in: 2...80, step: 1)
                        .tint(ForgePalette.ember)
                }
                .disabled(selectedTool == .select)
                .opacity(selectedTool == .select ? 0.45 : 1)

                if !masking {
                VStack(alignment: .leading, spacing: 7) {
                    Toggle("Automatic numbering", isOn: $automaticallyNumbersMarks)
                        .toggleStyle(.switch)
                        .tint(ForgePalette.ember)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(ForgePalette.text)
                    Text("When enabled, every new mark receives the next number.")
                        .font(.system(size: 9, design: .rounded))
                        .foregroundStyle(ForgePalette.muted)
                        .lineSpacing(2)
                }
                .disabled(selectedTool == .select)
                .opacity(selectedTool == .select ? 0.45 : 1)

                }
                VStack(alignment: .leading, spacing: 9) {
                    ForgeFieldLabel(title: "Marks", detail: "\(marks.count)")
                    HStack(spacing: 8) {
                        Button {
                            let removed = marks.popLast()
                            activeMark = nil
                            if removed?.id == selectedMarkID {
                                selectedMarkID = nil
                            }
                            transformSession = nil
                        } label: {
                            Label("Undo", systemImage: "arrow.uturn.backward")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(SecondaryForgeButtonStyle())
                        .disabled(marks.isEmpty)

                        Button {
                            marks.removeAll()
                            activeMark = nil
                            selectedMarkID = nil
                            transformSession = nil
                        } label: {
                            Text("Clear")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(SecondaryForgeButtonStyle())
                        .disabled(marks.isEmpty)
                    }

                    Button {
                        deleteSelectedMark()
                    } label: {
                        Label("Delete selected", systemImage: "trash")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(DestructiveForgeButtonStyle())
                    .disabled(selectedMarkID == nil)
                    .opacity(selectedMarkID == nil ? 0.45 : 1)
                }

                Label(toolHint, systemImage: "lightbulb.fill")
                    .font(.system(size: 9, design: .rounded))
                    .foregroundStyle(ForgePalette.muted)
                    .lineSpacing(2)
                    .padding(11)
                    .background(ForgePalette.violet.opacity(0.08), in: RoundedRectangle(cornerRadius: 9))
            }
            .padding(18)
        }
        .background(ForgePalette.night.opacity(0.82))
    }

    private var footer: some View {
        HStack(spacing: 10) {
            if let saveError {
                Label(saveError, systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(ForgePalette.danger)
                    .lineLimit(2)
            } else {
                Text(layer.isEmpty ? "Replace this reference with a marked PNG copy." : "Attach a separate PNG to image 1. This replaces any previous mask or markup.")
                    .font(.system(size: 10, design: .rounded))
                    .foregroundStyle(ForgePalette.muted)
                    .lineLimit(2)
            }
            Spacer()
            Button("Cancel") { dismiss() }
                .buttonStyle(SecondaryForgeButtonStyle())
                .disabled(isSaving)
            Button {
                saveMarkedCopy()
            } label: {
                HStack(spacing: 8) {
                    if isSaving {
                        ProgressView().controlSize(.small).tint(.white)
                    } else {
                        Image(systemName: "checkmark.circle.fill")
                    }
                    Text(isSaving ? "Saving…" : masking ? "Use mask" : layer.isEmpty ? "Use marked copy" : "Use markup")
                }
            }
            .buttonStyle(PrimaryForgeButtonStyle())
            .disabled(sourceImage == nil || marks.isEmpty || isSaving)
            .opacity(sourceImage == nil || marks.isEmpty || isSaving ? 0.5 : 1)
        }
        .padding(.horizontal, 18)
        .frame(minHeight: 66)
        .background(ForgePalette.night.opacity(0.90))
    }

    private var checkerboard: some View {
        Canvas { context, size in
            let cell: CGFloat = 22
            let rows = Int(ceil(size.height / cell))
            let columns = Int(ceil(size.width / cell))
            for row in 0..<rows {
                for column in 0..<columns where (row + column).isMultiple(of: 2) {
                    context.fill(
                        Path(CGRect(x: CGFloat(column) * cell, y: CGFloat(row) * cell, width: cell, height: cell)),
                        with: .color(Color.white.opacity(0.045))
                    )
                }
            }
        }
    }

    private func markupGesture(canvasSize: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if selectedTool == .select {
                    updateTransform(with: value, canvasSize: canvasSize)
                } else {
                    updateActiveMark(with: value, canvasSize: canvasSize)
                }
            }
            .onEnded { _ in
                if selectedTool == .select {
                    transformSession = nil
                } else {
                    if let mark = activeMark, mark.isMeaningful {
                        marks.append(mark)
                    }
                    activeMark = nil
                }
            }
    }

    private func updateActiveMark(
        with value: DragGesture.Value,
        canvasSize: CGSize
    ) {
        guard selectedTool != .select else { return }
        let start = ImageMarkupGeometry.normalizedPoint(value.startLocation, in: canvasSize)
        let current = ImageMarkupGeometry.normalizedPoint(value.location, in: canvasSize)

        if activeMark == nil {
            selectedMarkID = nil
            activeMark = ImageMark(
                tool: selectedTool,
                points: selectedTool == .freehand ? [start] : [start, current],
                color: selectedColor,
                lineWidthRatio: lineWidth / max(1, min(canvasSize.width, canvasSize.height)),
                number: !masking && automaticallyNumbersMarks ? nextMarkNumber : nil
            )
        }

        guard var mark = activeMark else { return }
        if mark.tool == .freehand {
            if mark.points.last != current {
                mark.points.append(current)
            }
        } else {
            mark.points = [start, current]
        }
        activeMark = mark
    }

    private func updateTransform(
        with value: DragGesture.Value,
        canvasSize: CGSize
    ) {
        if transformSession == nil {
            if let selectedMarkID,
               let selectedMark = marks.first(where: { $0.id == selectedMarkID }),
               let handle = ImageMarkupGeometry.resizeHandle(
                   at: value.startLocation,
                   for: selectedMark,
                   canvasSize: canvasSize
               ) {
                transformSession = MarkTransformSession(
                    originalMark: selectedMark,
                    operation: .resize(handle)
                )
            } else if let hitMark = marks.reversed().first(where: {
                ImageMarkupGeometry.contains(
                    value.startLocation,
                    in: $0,
                    canvasSize: canvasSize
                )
            }) {
                selectedMarkID = hitMark.id
                transformSession = MarkTransformSession(
                    originalMark: hitMark,
                    operation: .move
                )
            } else {
                selectedMarkID = nil
                return
            }
        }

        guard let transformSession,
              let index = marks.firstIndex(where: { $0.id == transformSession.originalMark.id }) else {
            return
        }
        switch transformSession.operation {
        case .move:
            marks[index] = ImageMarkupGeometry.translated(
                transformSession.originalMark,
                by: value.translation,
                canvasSize: canvasSize
            )
        case let .resize(handle):
            marks[index] = ImageMarkupGeometry.resized(
                transformSession.originalMark,
                using: handle,
                to: value.location,
                canvasSize: canvasSize
            )
        }
    }

    private var toolHint: String {
        if selectedTool == .select {
            return "Click a mark to select it. Drag the mark to move it, or drag a corner handle to resize it."
        }
        return "Drag directly on the image. Number badges use the color of their mark."
    }

    private func deleteSelectedMark() {
        guard let selectedMarkID else { return }
        marks.removeAll { $0.id == selectedMarkID }
        self.selectedMarkID = nil
        transformSession = nil
        activeMark = nil
    }

    private var nextMarkNumber: Int {
        (marks.compactMap(\.number).max() ?? 0) + 1
    }

    private func loadReferenceImage() async {
        sourceImage = nil
        loadError = nil
        saveError = nil
        do {
            let data: Data
            switch reference.source {
            case .localFile:
                data = try Data(contentsOf: URL(fileURLWithPath: reference.value))
            case .remoteURL:
                guard let url = URL(string: reference.value) else {
                    throw ForgeError.invalidReferenceImageURL
                }
                let (downloaded, response) = try await URLSession.shared.data(from: url)
                guard let http = response as? HTTPURLResponse,
                      (200...299).contains(http.statusCode) else {
                    throw ForgeError.unreadableReferenceImage(reference.displayName)
                }
                data = downloaded
            }

            guard let image = NSImage(data: data), image.size.width > 0, image.size.height > 0 else {
                throw ForgeError.unreadableReferenceImage(reference.displayName)
            }
            sourceImage = image
        } catch {
            loadError = error.localizedDescription
        }
    }

    private func saveMarkedCopy() {
        guard let sourceImage, !marks.isEmpty else { return }
        isSaving = true
        saveError = nil

        Task { @MainActor in
            do {
                let data = try ImageMarkupRenderer.pngData(image: sourceImage, marks: marks, layer: layer)
                if let saveCharacterEdit {
                    try await saveCharacterEdit(data, layer)
                } else {
                    try await model.replaceReferenceImageWithMarkedCopy(
                        reference.id, pngData: data, sourceName: reference.displayName, layer: layer
                    )
                }
                isSaving = false
                dismiss()
            } catch {
                isSaving = false
                saveError = "Could not save the marked copy: \(error.localizedDescription)"
            }
        }
    }
}

private struct MarkTransformSession {
    enum Operation {
        case move
        case resize(MarkupResizeHandle)
    }

    let originalMark: ImageMark
    let operation: Operation
}

private struct MarkupOverlay: View {
    let masking: Bool
    let marks: [ImageMark]
    let activeMark: ImageMark?
    let selectedMarkID: UUID?

    var body: some View {
        Canvas { context, size in
            for mark in marks {
                draw(mark, context: &context, size: size)
            }
            if let activeMark {
                draw(activeMark, context: &context, size: size)
            }
            if let selectedMarkID,
               let selectedMark = marks.first(where: { $0.id == selectedMarkID }) {
                drawSelection(for: selectedMark, context: &context, size: size)
            }
        }
    }

    private func draw(_ mark: ImageMark, context: inout GraphicsContext, size: CGSize) {
        guard let path = path(for: mark, size: size) else { return }
        let lineWidth = max(2, CGFloat(mark.lineWidthRatio) * min(size.width, size.height))
        let color = mark.color.swiftUIColor
        let style = StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round)
        if masking {
            let tint = GraphicsContext.Shading.color(.orange.opacity(0.55))
            if mark.tool != .freehand {
                context.fill(path, with: tint)
            } else if mark.points.count == 1, let p = mark.points.first?.point(in: size) {
                context.fill(Path(ellipseIn: CGRect(x: p.x-lineWidth/2, y: p.y-lineWidth/2, width: lineWidth, height: lineWidth)), with: tint)
            } else {
                context.stroke(path, with: tint, style: style)
            }
            return
        }
        let haloStyle = StrokeStyle(lineWidth: lineWidth + max(2, lineWidth * 0.48), lineCap: .round, lineJoin: .round)
        context.stroke(path, with: .color(.black.opacity(0.72)), style: haloStyle)
        context.stroke(path, with: .color(color), style: style)

        if mark.tool == .freehand, mark.points.count == 1,
           let point = mark.points.first?.point(in: size) {
            context.fill(
                Path(ellipseIn: CGRect(
                    x: point.x - lineWidth / 2,
                    y: point.y - lineWidth / 2,
                    width: lineWidth,
                    height: lineWidth
                )),
                with: .color(color)
            )
        }

        if let number = mark.number,
           let rawPoint = ImageMarkupGeometry.labelPoint(for: mark, canvasSize: size) {
            let radius = max(10, min(size.width, size.height) * 0.018)
            let center = CGPoint(
                x: min(max(rawPoint.x, radius + 2), size.width - radius - 2),
                y: min(max(rawPoint.y, radius + 2), size.height - radius - 2)
            )
            let badge = Path(ellipseIn: CGRect(
                x: center.x - radius,
                y: center.y - radius,
                width: radius * 2,
                height: radius * 2
            ))
            context.fill(badge, with: .color(color))
            context.stroke(badge, with: .color(.black.opacity(0.82)), lineWidth: max(2, radius * 0.16))
            context.draw(
                Text(String(number))
                    .font(.system(size: radius * 1.08, weight: .black, design: .rounded))
                    .foregroundStyle(.white),
                at: center,
                anchor: .center
            )
        }
    }

    private func drawSelection(
        for mark: ImageMark,
        context: inout GraphicsContext,
        size: CGSize
    ) {
        guard let bounds = ImageMarkupGeometry.bounds(for: mark, canvasSize: size) else { return }
        context.stroke(
            Path(bounds),
            with: .color(ForgePalette.ember.opacity(0.95)),
            style: StrokeStyle(lineWidth: 1.5, dash: [6, 4])
        )

        for handle in MarkupResizeHandle.allCases {
            guard let center = ImageMarkupGeometry.handlePoint(
                handle,
                for: mark,
                canvasSize: size
            ) else { continue }
            let rect = CGRect(x: center.x - 5, y: center.y - 5, width: 10, height: 10)
            let handlePath = Path(roundedRect: rect, cornerRadius: 2)
            context.fill(handlePath, with: .color(ForgePalette.ember))
            context.stroke(handlePath, with: .color(.white.opacity(0.95)), lineWidth: 1.5)
        }
    }

    private func path(for mark: ImageMark, size: CGSize) -> Path? {
        guard let first = mark.points.first?.point(in: size) else { return nil }
        var path = Path()

        switch mark.tool {
        case .rectangle, .circle:
            guard let rect = ImageMarkupGeometry.shapeRect(for: mark, canvasSize: size) else { return nil }
            if mark.tool == .rectangle {
                path.addRect(rect)
            } else {
                path.addEllipse(in: rect)
            }
        case .freehand:
            path.move(to: first)
            for point in mark.points.dropFirst() {
                path.addLine(to: point.point(in: size))
            }
        case .select:
            return nil
        }
        return path
    }
}

private extension MarkupPaletteColor {
    var swiftUIColor: Color {
        Color(red: red, green: green, blue: blue)
    }
}
