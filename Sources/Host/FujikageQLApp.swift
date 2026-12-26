import AppKit
import SwiftUI

extension Notification.Name {
    static let chooseRAF = Notification.Name("FujikageQL.chooseRAF")
    static let finderHelp = Notification.Name("FujikageQL.finderHelp")
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, ObservableObject {
    @Published private(set) var pendingURLs: [URL] = []

    func application(_ application: NSApplication, open urls: [URL]) {
        pendingURLs.append(contentsOf: urls)
    }

    func takePendingURLs() -> [URL] {
        defer { pendingURLs.removeAll() }
        return pendingURLs
    }
}

@main
struct FujikageQLApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var iconStore = IconFolderStore()

    var body: some Scene {
        WindowGroup("FujikageQL") {
            ContentView()
                .environmentObject(iconStore)
                .environmentObject(appDelegate)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 580, height: 495)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Open a RAF…") {
                    NotificationCenter.default.post(name: .chooseRAF, object: nil)
                }
                .keyboardShortcut("o")
                .disabled(iconStore.busy)
                Button("Add Folder…") { iconStore.addFolder() }
                    .keyboardShortcut("o", modifiers: [.command, .shift])
                    .disabled(iconStore.busy)
                Button("Stop") { iconStore.stop() }
                    .keyboardShortcut(".")
                    .disabled(!iconStore.busy || iconStore.stopping)
            }
            CommandGroup(replacing: .help) {
                Button("Finder Help…") {
                    NotificationCenter.default.post(name: .finderHelp, object: nil)
                }
                .disabled(iconStore.busy)
                Link("Support and Source Code", destination: FirstLight.support)
            }
        }
    }
}
