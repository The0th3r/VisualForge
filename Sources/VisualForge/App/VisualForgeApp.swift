import AppKit
import SwiftUI

final class VisualForgeAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        if let url = Bundle.module.visualForgeLogoURL,
           let icon = NSImage(contentsOf: url) {
            NSApplication.shared.applicationIconImage = icon
        }
    }
}

@main
struct VisualForgeApp: App {
    @NSApplicationDelegateAdaptor(VisualForgeAppDelegate.self) private var appDelegate
    @StateObject private var model = VisualForgeModel()

    var body: some Scene {
        WindowGroup("Visual Forge") {
            RootView()
                .environmentObject(model)
                .frame(minWidth: 1_080, minHeight: 700)
                .preferredColorScheme(.dark)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1_280, height: 820)
        .commands {
            CommandMenu("Navigate") {
                Button("Open Forge") { model.selection = .create }
                    .keyboardShortcut("1", modifiers: [.command])
                Button("Open Library") { model.selection = .library }
                    .keyboardShortcut("2", modifiers: [.command])
                Button("Open Connections") { model.selection = .settings }
                    .keyboardShortcut("3", modifiers: [.command])
                Button("Open Chat") { model.selection = .chat }
                    .keyboardShortcut("4", modifiers: [.command])
                Button("Open Characters") { model.selection = .characters }
                    .keyboardShortcut("5", modifiers: [.command])
            }
            CommandMenu("Forge") {
                Button(model.queueing ? "Add to Queue" : model.selection == .chat ? "Send Message" : "Start Generation") {
                    if model.selection == .chat { model.sendChat() }
                    else { model.generate() }
                }
                    .keyboardShortcut(.return, modifiers: [.command])
                    .disabled((model.selection == .chat && model.chatJob != nil) || model.selection == .characters)
                Button("Cancel Generation") { model.cancelCurrentGeneration() }
                    .keyboardShortcut(".", modifiers: [.command])
                    .disabled(!model.isGenerating)
                Divider()
                Button("Show Output Folder") { model.revealOutputFolder() }
            }
        }
    }
}
