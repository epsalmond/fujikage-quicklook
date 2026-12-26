import AppKit
import SwiftUI

extension Notification.Name {
    static let openRAF = Notification.Name("FujikageQL.openRAF")
    static let chooseRAF = Notification.Name("FujikageQL.chooseRAF")
    static let finderHelp = Notification.Name("FujikageQL.finderHelp")
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    weak var iconStore: IconFolderStore?
    private var pendingURLs: [URL] = []

    func application(_ application: NSApplication, open urls: [URL]) {
        guard let iconStore else {
            pendingURLs.append(contentsOf: urls)
            return
        }
        let folders = urls.filter(IconStampPolicy.isStampableFolder)
        if !folders.isEmpty, !iconStore.busy {
            iconStore.handleDrop(folders)
        }
        if let url = urls.first(where: IconStampPolicy.isRAF) {
            NotificationCenter.default.post(name: .openRAF, object: url)
        }
    }

    func connect(_ store: IconFolderStore) {
        iconStore = store
        let pending = pendingURLs
        pendingURLs.removeAll()
        if !pending.isEmpty {
            application(NSApp, open: pending)
        }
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
                .task { appDelegate.connect(iconStore) }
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
