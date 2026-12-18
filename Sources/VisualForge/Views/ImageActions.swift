import SwiftUI
import QuickLook
import UniformTypeIdentifiers

private struct ReferenceToken: Codable, Transferable {
    let id: UUID
    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: UTType(exportedAs: "app.visualforge.reference-order"))
    }
}

struct FavoriteButton: View {
    @EnvironmentObject private var model: VisualForgeModel
    let path: String
    var body: some View {
        let active = model.favorites.contains(path)
        Button { model.toggleFavorite(path) } label: {
            Image(systemName: active ? "star.fill" : "star")
                .foregroundStyle(active ? ForgePalette.gold : Color.white)
                .frame(width: 28, height: 28).background(.black.opacity(0.65), in: Circle())
        }.buttonStyle(.plain)
        .help(active ? "Remove from Favorites" : "Add to Favorites")
    }
}

// Limit image paste to the owning window. Text editors keep ordinary text paste.
private struct ImagePasteKeys: NSViewRepresentable {
    let paste: () -> Void
    final class Host: NSView {
        var pasteImage: (() -> Void)?
        var monitor: Any?
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let monitor { NSEvent.removeMonitor(monitor); self.monitor = nil }
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self, let window = self.window, window.isKeyWindow, event.window === window,
                      event.modifierFlags.intersection([.command, .option, .shift, .control]) == .command,
                      event.charactersIgnoringModifiers == "v" else { return event }
                let board = NSPasteboard.general
                guard board.canReadObject(forClasses: [NSImage.self], options: nil)
                        || board.availableType(from: [.fileURL]) != nil else { return event }
                if window.firstResponder is NSTextView && board.availableType(from: [.string]) != nil { return event }
                self.pasteImage?()
                return nil
            }
        }
    }
    func makeNSView(context: Context) -> Host { Host() }
    func updateNSView(_ view: Host, context: Context) { view.pasteImage = paste }
    static func dismantleNSView(_ view: Host, coordinator: ()) {
        if let monitor = view.monitor { NSEvent.removeMonitor(monitor); view.monitor = nil }
    }
}

private struct ReferenceTarget: ViewModifier {
    @EnvironmentObject private var model: VisualForgeModel
    @State private var hovering = false
    func body(content: Content) -> some View {
        content.contentShape(Rectangle())
            .background(ImagePasteKeys { model.pasteImages() }.frame(width: 0, height: 0))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(hovering ? ForgePalette.ember : .clear, lineWidth: 2).allowsHitTesting(false))
            .dropDestination(for: URL.self) { urls, _ in model.dropReferences(urls, into: model.selection) }
                isTargeted: { hovering = $0 }
            .contextMenu { Button("Paste Image") { model.pasteImages() } }
    }
}

private struct ImageInspection: ViewModifier {
    @EnvironmentObject private var model: VisualForgeModel
    let path: String
    var autoFocus = false
    var extraMenu: () -> AnyView = { AnyView(EmptyView()) }
    @State private var preview: URL?
    @FocusState private var focused: Bool
    private var url: URL { URL(fileURLWithPath: path) }
    func body(content: Content) -> some View {
        content.contentShape(Rectangle())
            .focusable().focused($focused)
            .onAppear { if autoFocus { focused = true } }
            .onChange(of: path) { if autoFocus { focused = true } }
            .simultaneousGesture(TapGesture().onEnded { focused = true })
            .onKeyPress(.space) { preview = url; return .handled }
            .onKeyPress(keys: ["c"]) { press in
                guard press.modifiers == .command else { return .ignored }
                model.copyImage(path)
                return .handled
            }
            .quickLookPreview($preview)
            .contextMenu {
                extraMenu()
                Button("Quick Look") { preview = url }
                Button("Copy Image") { model.copyImage(path) }
            }
    }
}

extension View {
    func referenceTarget() -> some View { modifier(ReferenceTarget()) }

    @ViewBuilder func inspectImage(_ path: String?) -> some View {
        if let path { modifier(ImageInspection(path: path)) } else { self }
    }

    @ViewBuilder func outputActions(_ path: String?, autoFocus: Bool = false) -> some View {
        if let path {
            modifier(ImageInspection(path: path, autoFocus: autoFocus)).onDrag { NSItemProvider(object: URL(fileURLWithPath: path) as NSURL) }
        } else { self }
    }

    @ViewBuilder func reorderReference(_ image: ReferenceImage, index: Int, primary: Bool = true,
                          move: @escaping (UUID, Int) -> Void) -> some View {
        let draggableImage = draggable(ReferenceToken(id: image.id))
            .dropDestination(for: ReferenceToken.self) { items, _ in
                guard let token = items.first else { return false }
                move(token.id, index)
                return true
            }
        let menu = Button(primary ? "Make Primary" : "Move to First Additional Slot") { move(image.id, 0) }
            .disabled(index == 0)
        if image.source == .localFile {
            draggableImage.modifier(ImageInspection(path: image.value, extraMenu: { AnyView(menu) }))
        } else { draggableImage.contextMenu { menu } }
    }
}
