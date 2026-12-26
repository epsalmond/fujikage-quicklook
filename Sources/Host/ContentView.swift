import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    private enum Page: Hashable {
        case home, help, preview, finderRetry, finderStillBlank
        case folders, folder(UUID), result(UUID)
    }

    @EnvironmentObject private var iconStore: IconFolderStore
    @EnvironmentObject private var appDelegate: AppDelegate
    @AppStorage("confirmedFinderPreview") private var finderConfirmed = false
    @State private var page: Page = .home
    @State private var previewOrigin: Page = .home
    @State private var preview: RAFPreview?
    @State private var previewError: String?
    @State private var queuedRAFs: [URL] = []
    @State private var result: FolderResult?
    @State private var dropTargeted = false

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                screen
                    .frame(maxWidth: 660)
                    .frame(maxWidth: .infinity)
            }
            .defaultScrollAnchor(.top)
            .id(page)
        }
        .frame(minWidth: 510, minHeight: 430)
        .background(FirstLight.window)
        .background(WindowConfigurator())
        .overlay {
            if dropTargeted && !iconStore.busy {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(Color.accentColor, lineWidth: 2)
                    .padding(6)
                    .allowsHitTesting(false)
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $dropTargeted) { _ in handleDrop() }
        .onChange(of: iconStore.latestAddition) { _, id in
            if let id {
                page = .folder(id)
            }
        }
        .onChange(of: iconStore.busy) { _, busy in
            guard !busy else { return }
            if let latest = iconStore.latestResult, page == .folder(latest.job.folderID) {
                showResult(latest)
                iconStore.clearStatus()
            }
            openIncomingItems()
        }
        .onChange(of: appDelegate.pendingURLs, initial: true) { _, _ in
            openIncomingItems()
        }
        .onExitCommand {
            if iconStore.busy {
                iconStore.stop()
            } else {
                goBack()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .chooseRAF)) { _ in chooseRAF() }
        .onReceive(NotificationCenter.default.publisher(for: .finderHelp)) { _ in showHelp() }
        .alert("Couldn’t open the RAF preview", isPresented: Binding(
            get: { previewError != nil },
            set: { if !$0 { previewError = nil } }
        )) {
            if !queuedRAFs.isEmpty {
                Button("Open Next RAF", action: openNextQueuedRAF)
            }
            Button("Try Another…") { chooseRAF() }
            Button("Dismiss", role: .cancel) {}
        } message: {
            Text(previewError ?? "")
        }
    }

    private var header: some View {
        HStack {
            HStack {
                if page != .home && !iconStore.busy {
                    Button(action: goBack) { Image(systemName: "chevron.left") }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Back")
                        .help("Back")
                }
                Spacer(minLength: 0)
            }
            .frame(width: 106)
            Spacer(minLength: 0)
            HStack(spacing: 5) {
                if page == .home {
                    AppIconMark().frame(width: 23, height: 23)
                        .accessibilityHidden(true)
                }
                Text(title).fontWeight(.semibold).truncationMode(.middle)
            }
            .lineLimit(1)
            Spacer(minLength: 0)
            HStack {
                Spacer(minLength: 0)
                Menu {
                    Button("Finder Help…", action: showHelp)
                    Divider()
                    Link("Support and Source Code", destination: FirstLight.support)
                    Link("Meet Fujikage", destination: FirstLight.fujikage)
                } label: {
                    Image(systemName: "questionmark.circle")
                        .font(.system(size: 16))
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel("Help")
                .disabled(iconStore.busy)
            }
            .frame(width: 106)
        }
        .padding(.horizontal, 15)
        .frame(height: 44)
        .overlay(alignment: .bottom) {
            if page != .home { Divider() }
        }
    }

    private var title: String {
        switch page {
        case .home: "FujikageQL"
        case .help, .finderRetry, .finderStillBlank: "Finder Help"
        case .preview: preview?.url.lastPathComponent ?? "RAF Preview"
        case .folders: "Finder Icons"
        case .folder: iconStore.busy ? "Finder Icons" : "Review Folder"
        case .result: "Finder Icons"
        }
    }

    @ViewBuilder private var screen: some View {
        switch page {
        case .home:
            FinderHome(
                confirmed: finderConfirmed,
                showHelp: showHelp,
                confirmFinder: confirmFinder,
                chooseRAF: chooseRAF,
                showFolders: { page = .folders }
            )
        case .help:
            FinderHelp(
                chooseRAF: chooseRAF,
                showFolders: { page = .folders },
                confirmFinder: confirmFinder
            )
        case .preview:
            if let preview {
                RAFPreviewScreen(
                    preview: preview,
                    openAnother: queuedRAFs.isEmpty ? chooseRAF : openNextQueuedRAF,
                    hasQueuedRAFs: !queuedRAFs.isEmpty,
                    retry: { page = .finderRetry }
                )
            }
        case .finderRetry:
            if let preview {
                FinderRetry(
                    url: preview.url,
                    stillBlank: { page = .finderStillBlank },
                    confirmFinder: confirmFinder
                )
            }
        case .finderStillBlank:
            FirstLightSection {
                FirstLightHeading("Finder still shows no preview")
                Text("Check that FujikageQL is in Applications and enabled in System Settings. If it’s missing from the list, open the app from Applications once, then check again.")
                    .foregroundStyle(.secondary)
                HStack {
                    Link("Open Support…", destination: FirstLight.support)
                    Spacer()
                    Button("Check Setup Again", action: showHelp)
                        .buttonStyle(FirstLightPrimaryButton())
                }
            }
        case .folders:
            FinderFolders(dropping: dropTargeted, review: { page = .folder($0.id) })
        case .folder(let id):
            if let folder = iconStore.folders.first(where: { $0.id == id }) {
                if let job = iconStore.activeJob, job.folderID == id {
                    FolderProgressScreen(
                        folder: folder, operation: job.operation,
                        hasQueuedFinderItems: !appDelegate.pendingURLs.isEmpty
                    )
                } else {
                    FolderReview(
                        folder: folder,
                        forgetFinished: { page = .folders },
                        showResult: showResult
                    )
                    .id(folder.id)
                }
            } else {
                FinderFolders(dropping: dropTargeted, review: { page = .folder($0.id) })
            }
        case .result(let id):
            if let result {
                FolderResultScreen(
                    result: result,
                    folder: iconStore.folders.first { $0.id == id },
                    done: { page = .folder(id) }
                )
            }
        }
    }

    private func showHelp() {
        guard !iconStore.busy else { return }
        finderConfirmed = false
        page = .help
    }

    private func confirmFinder() {
        finderConfirmed = true
        page = .home
    }

    private func showResult(_ result: FolderResult) {
        self.result = result
        page = .result(result.job.folderID)
    }

    private func goBack() {
        switch page {
        case .home: return
        case .help, .folders: page = .home
        case .preview: page = previewOrigin
        case .finderRetry: page = .preview
        case .finderStillBlank: page = .finderRetry
        case .folder: page = .folders
        case .result(let id): page = .folder(id)
        }
    }

    private func handleDrop() -> Bool {
        guard !iconStore.busy else { return false }
        let urls = FolderDrop.fileURLsFromDragPasteboard()
        let folders = urls.filter(IconStampPolicy.isStampableFolder)
        if !folders.isEmpty {
            let excludes = FolderDrop.optionHeld
            page = .folders
            iconStore.handleDrop(folders, ignore: excludes)
            return true
        }
        if let raf = urls.first(where: IconStampPolicy.isRAF) {
            load(raf, from: previewEntryPage)
            return true
        }
        return false
    }

    private var previewEntryPage: Page {
        switch page {
        case .preview, .finderRetry, .finderStillBlank: previewOrigin
        default: page
        }
    }

    private func openIncomingItems() {
        guard !iconStore.busy, !appDelegate.pendingURLs.isEmpty else { return }
        let incoming = appDelegate.takePendingURLs()
        let folders = incoming.filter(IconStampPolicy.isStampableFolder)
        let rafs = incoming.filter(IconStampPolicy.isRAF)
        if !folders.isEmpty {
            if rafs.isEmpty { page = .folders }
            iconStore.handleDrop(folders, showReview: rafs.isEmpty)
        }
        if !rafs.isEmpty {
            queuedRAFs.append(contentsOf: rafs)
            openNextQueuedRAF()
        }
    }

    private func openNextQueuedRAF() {
        guard !queuedRAFs.isEmpty else { return }
        load(queuedRAFs.removeFirst(), from: previewEntryPage)
    }

    private func chooseRAF() {
        guard !iconStore.busy else { return }
        let panel = NSOpenPanel()
        panel.prompt = "Open RAF"
        let types = [UTType("com.epsalmond.fujikage.raf"), UTType("com.fuji.raw-image"), UTType(filenameExtension: "raf")]
            .compactMap { $0 }
        panel.allowedContentTypes = types.isEmpty ? [.data] : types
        guard panel.runModal() == .OK, let url = panel.url else { return }
        load(url, from: previewEntryPage)
    }

    private func load(_ url: URL, from origin: Page) {
        guard !iconStore.busy else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let jpeg = try RAFEmbeddedJPEG.jpegData(from: url)
            guard let image = NSImage(data: jpeg) else { throw RAFEmbeddedJPEGError.notJPEG }
            let size = RAFEmbeddedJPEG.displaySize(ofJPEG: jpeg).map { "\(Int($0.width)) × \(Int($0.height))" }
            let bytes = ByteCountFormatter.string(fromByteCount: Int64(jpeg.count), countStyle: .file)
            let summary = [size, bytes].compactMap { $0 }.joined(separator: " · ")
            preview = RAFPreview(url: url, image: image, summary: summary)
            previewOrigin = origin
            page = .preview
        } catch {
            previewError = "\(url.lastPathComponent): \(error.localizedDescription)"
        }
    }
}
