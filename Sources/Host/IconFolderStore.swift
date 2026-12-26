import AppKit
import Foundation

enum FolderKind: String, Codable, Equatable, Sendable {
    case stamp
    case ignore
}

struct IconFolder: Identifiable, Codable, Equatable, Sendable {
    var id: UUID
    var bookmark: Data
    var displayPath: String
    var fstype: String
    var kind: FolderKind
    var allowSidecars = false
    var lastNote: String

    init(
        id: UUID = UUID(),
        bookmark: Data,
        displayPath: String,
        fstype: String,
        kind: FolderKind = .stamp,
        lastNote: String = ""
    ) {
        self.id = id
        self.bookmark = bookmark
        self.displayPath = displayPath
        self.fstype = fstype
        self.kind = kind
        self.lastNote = lastNote
    }

    // Any legacy allowSidecars key was a path-only opt-in. Current opt-in
    // belongs to the current process and mount, so it is never encoded.
    private enum CodingKeys: String, CodingKey {
        case id, bookmark, displayPath, fstype, kind, lastNote
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        bookmark = try c.decode(Data.self, forKey: .bookmark)
        displayPath = try c.decode(String.self, forKey: .displayPath)
        fstype = try c.decode(String.self, forKey: .fstype)
        kind = try c.decodeIfPresent(FolderKind.self, forKey: .kind) ?? .stamp
        lastNote = try c.decodeIfPresent(String.self, forKey: .lastNote) ?? ""
    }
}

private final class JobHandle: @unchecked Sendable {
    let id = UUID()
    private let lock = NSLock()
    private var cancelled = false
    var onProgress: (@Sendable (StampProgress) -> Void)?

    func cancel() {
        lock.lock()
        cancelled = true
        lock.unlock()
    }

    var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelled
    }

    func report(_ progress: StampProgress) {
        onProgress?(progress)
    }
}

/// Tests can deny security-scope access without changing filesystem permissions.
struct FolderBookmarkAccess: Sendable {
    var start: @Sendable (URL) -> Bool = { $0.startAccessingSecurityScopedResource() }
    var stop: @Sendable (URL) -> Void = { $0.stopAccessingSecurityScopedResource() }

    static let live = FolderBookmarkAccess()
}

enum FolderOperation: Equatable {
    case add, remove, testStorage
}

struct FolderJob: Identifiable, Equatable {
    let id: UUID
    let folderID: UUID
    let operation: FolderOperation
}

struct FolderResult: Identifiable {
    let job: FolderJob
    let report: StampReport?
    let error: String?

    var id: UUID { job.id }
}

@MainActor
final class IconFolderStore: ObservableObject {
    @Published private(set) var folders: [IconFolder] = []
    @Published var status: String = ""
    @Published private(set) var busy = false
    @Published private(set) var progress: StampProgress?
    @Published private(set) var activeJob: FolderJob?
    @Published private(set) var stopping = false
    @Published private(set) var latestResult: FolderResult?
    @Published private(set) var folderResults: [UUID: FolderResult] = [:]
    @Published private(set) var storageResults: [UUID: Bool] = [:]
    @Published private(set) var latestAddition: UUID?

    private let foldersKey = "iconFolders"
    private let denylistKey = "iconDenylist"
    private let defaults: UserDefaults
    private let bookmarkAccess: FolderBookmarkAccess
    private var sidecarConsent: [UUID: FolderStorageIdentity] = [:]
    private var job: JobHandle?
    private var runLoop: Task<Void, Never>?

    /// Paths for display; jobs resolve the bookmarks before matching files.
    var denylist: [String] {
        folders.filter { $0.kind == .ignore }.map(\.displayPath)
    }

    var orderedFolders: [IconFolder] {
        let stamp = folders.filter { $0.kind == .stamp }
        let ignore = folders.filter { $0.kind == .ignore }
        var seen = Set<UUID>()
        var result: [IconFolder] = []
        for s in stamp {
            result.append(s)
            seen.insert(s.id)
            for ign in ignore where !seen.contains(ign.id) {
                if Self.isNested(ign.displayPath, under: s.displayPath) {
                    result.append(ign)
                    seen.insert(ign.id)
                }
            }
        }
        result.append(contentsOf: ignore.filter { !seen.contains($0.id) })
        return result
    }

    func isNestedIgnore(_ folder: IconFolder) -> Bool {
        folder.kind == .ignore && folders.contains {
            $0.kind == .stamp && Self.isNested(folder.displayPath, under: $0.displayPath)
        }
    }

    private static func isNested(_ child: String, under parent: String) -> Bool {
        IconStampPolicy.isDenied(URL(fileURLWithPath: child), prefixes: [parent])
            && (child as NSString).standardizingPath.caseInsensitiveCompare(
                (parent as NSString).standardizingPath
            ) != .orderedSame
    }

    init(defaults: UserDefaults = .standard, bookmarkAccess: FolderBookmarkAccess = .live) {
        self.defaults = defaults
        self.bookmarkAccess = bookmarkAccess
        load()
    }

    func addFolder(kind: FolderKind = .stamp, under parent: IconFolder? = nil) {
        guard !busy else { return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = kind == .ignore ? "Exclude" : "Choose"
        panel.directoryURL = parent.map { URL(fileURLWithPath: $0.displayPath, isDirectory: true) }
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            if let parent, !Self.isNested(url.path, under: parent.displayPath) {
                throw IconStampError.denied("Choose a subfolder of the selected folder.")
            }
            let folder = try add(url: url, kind: kind)
            if kind == .stamp { latestAddition = folder.id }
            status = kind == .ignore
                ? "Excluded \(url.lastPathComponent)."
                : ""
        } catch {
            status = error.localizedDescription
        }
    }

    @discardableResult
    func add(url: URL, kind: FolderKind = .stamp) throws -> IconFolder {
        let folderURL = url.standardizedFileURL
        let accessed = folderURL.startAccessingSecurityScopedResource()
        defer {
            if accessed { folderURL.stopAccessingSecurityScopedResource() }
        }
        let path = folderURL.path
        let existing = folders.first { $0.displayPath == path }
        let bookmark = try folderURL.bookmarkData(
            options: .withSecurityScope,
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
        let facts = VolumeFacts.inspect(folderURL)
        let note: String
        if kind == .ignore {
            note = existing?.kind == .ignore ? existing?.lastNote ?? "" : ""
        } else {
            switch facts.disposition {
            case .allow:
                note = facts.summary
            case .deny(let reason):
                note = "\(facts.summary). \(reason)"
            case .probeRequired:
                note = facts.summary
            }
        }
        if let existing {
            sidecarConsent.removeValue(forKey: existing.id)
            storageResults.removeValue(forKey: existing.id)
            folderResults.removeValue(forKey: existing.id)
        }
        folders.removeAll { $0.displayPath == path }
        let folder = IconFolder(
            bookmark: bookmark,
            displayPath: path,
            fstype: facts.fstype,
            kind: kind,
            lastNote: note
        )
        folders.append(folder)
        save()
        return folder
    }

    func handleDrop(_ urls: [URL], ignore: Bool = false, showReview: Bool = true) {
        let dropped = urls.filter { IconStampPolicy.isStampableFolder($0) }
        guard !dropped.isEmpty else { return }
        var added: [IconFolder] = []
        for url in dropped {
            do {
                added.append(try add(url: url, kind: ignore ? .ignore : .stamp))
            } catch {
                status = error.localizedDescription
                return
            }
        }
        let noun = added.count == 1 ? "folder" : "folders"
        status = ignore ? "Excluded \(added.count) \(noun)." : "Added \(added.count) \(noun)."
        if !ignore && showReview { latestAddition = added.last?.id }
    }

    func clearStatus() {
        status = ""
    }

    func stop() {
        if busy { stopping = true }
        job?.cancel()
        runLoop?.cancel()
    }

    func remove(_ folder: IconFolder) {
        folderResults.removeValue(forKey: folder.id)
        storageResults.removeValue(forKey: folder.id)
        sidecarConsent.removeValue(forKey: folder.id)
        folders.removeAll { $0.id == folder.id }
        save()
    }

    func setAllowSidecars(_ folder: IconFolder, _ allow: Bool) {
        guard let i = folders.firstIndex(where: { $0.id == folder.id }) else { return }
        sidecarConsent.removeValue(forKey: folder.id)
        folders[i].allowSidecars = false
        guard allow, folders[i].kind == .stamp else { return }
        do {
            let resolved = try resolveAndAccess(folders[i])
            defer { bookmarkAccess.stop(resolved) }
            let identity = try FolderStorageIdentity.inspect(resolved)
            try identity.mount.requireWritable()
            sidecarConsent[folder.id] = identity
            folders[i].allowSidecars = true
            status = "Allowed ._ metadata files for the current mount of \(resolved.lastPathComponent)."
        } catch {
            status = error.localizedDescription
        }
    }

    func setKind(_ folder: IconFolder, _ kind: FolderKind) {
        guard let i = folders.firstIndex(where: { $0.id == folder.id }) else { return }
        folders[i].kind = kind
        if kind == .ignore {
            folders[i].lastNote = ""
            folders[i].allowSidecars = false
            sidecarConsent.removeValue(forKey: folder.id)
        }
        save()
    }

    func facts(for folder: IconFolder, allowMounting: Bool = false) throws -> VolumeFacts {
        let url = try resolveAndAccess(folder, quietly: !allowMounting)
        defer { bookmarkAccess.stop(url) }
        return VolumeFacts.inspect(url)
    }

    func exclusions(in folder: IconFolder) -> [IconFolder] {
        folders.filter { $0.kind == .ignore && Self.isNested($0.displayPath, under: folder.displayPath) }
    }

    func reauthorize(_ folder: IconFolder) {
        guard !busy else { return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.prompt = "Restore Access"
        panel.message = "Choose the saved folder again."
        let savedURL = URL(fileURLWithPath: folder.displayPath, isDirectory: true).standardizedFileURL
        panel.directoryURL = savedURL.deletingLastPathComponent()
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let selectedURL = url.standardizedFileURL
        guard selectedURL.path == savedURL.path else {
            status = "Choose the original folder. To use a different location, add it as a new folder."
            return
        }
        do {
            let accessed = selectedURL.startAccessingSecurityScopedResource()
            defer { if accessed { selectedURL.stopAccessingSecurityScopedResource() } }
            let bookmark = try selectedURL.bookmarkData(
                options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil
            )
            guard let index = folders.firstIndex(where: { $0.id == folder.id }) else { return }
            folders[index].bookmark = bookmark
            setAllowSidecars(folder, false)
            storageResults.removeValue(forKey: folder.id)
            status = ""
            save()
        } catch {
            status = error.localizedDescription
        }
    }

    func stamp(_ folder: IconFolder, retrying paths: Set<String>? = nil) {
        guard folder.kind == .stamp else { return }
        replaceJob { await self.performStamp(folder, retrying: paths) }
    }

    func clear(_ folder: IconFolder) {
        replaceJob { await self.performClear(folder) }
    }

    func testStorage(_ folder: IconFolder) {
        guard folder.kind == .stamp else { return }
        replaceJob {
            self.storageResults.removeValue(forKey: folder.id)
            await self.run(folder, operation: .testStorage) { resolved, _, _, handle in
                let mount = try VolumeFacts.inspect(resolved).stampMount(allowSidecars: false)
                do {
                    let usesSidecars = try IconStamper.probeVolume(
                        in: resolved, on: mount, allowSidecars: true, isCancelled: { handle.isCancelled }
                    )
                    var report = StampReport()
                    report.testedSidecars = usesSidecars
                    return report
                } catch is CancellationError {
                    return StampReport(cancelled: true)
                }
            }
        }
    }

    /// One job at a time. A new request cancels the running job and starts
    /// once it has wound down.
    private func replaceJob(_ body: @escaping @MainActor () async -> Void) {
        job?.cancel()
        runLoop?.cancel()
        let previous = runLoop
        runLoop = Task { @MainActor in
            await previous?.value
            guard !Task.isCancelled else { return }
            await body()
        }
    }

    private func performStamp(_ folder: IconFolder, retrying paths: Set<String>?) async {
        await run(folder, operation: .add, usesSidecarConsent: true) { resolved, consent, denylist, handle in
            handle.report(.listing)
            let facts = VolumeFacts.inspect(resolved)
            let allow = consent != nil
            let mount = try facts.stampMount(allowSidecars: allow)
            let verifyScope = {
                if let consent, !consent.matches(resolved) {
                    throw IconStampError.denied("The folder or volume changed. Enable ._ metadata files again if needed.")
                }
            }
            try verifyScope()
            let files = IconStamper.rafFiles(
                in: resolved,
                denylist: denylist,
                isCancelled: { handle.isCancelled }
            )
            if handle.isCancelled { return StampReport(cancelled: true) }
            let targets = paths.map { paths in files.filter { paths.contains($0.standardizedFileURL.path) } } ?? files
            if targets.isEmpty {
                if paths != nil { throw IconStampError.denied("No failed RAFs remain in the selected scope.") }
                throw IconStampError.noRAF
            }
            StampLog.notice(
                "stamp \(resolved.path) fstype=\(facts.fstype) local=\(facts.isLocal) files=\(files.count) sidecars=\(allow)"
            )
            if facts.disposition != .allow {
                do {
                    try verifyScope()
                    try IconStamper.probeVolume(
                        in: resolved, on: mount, allowSidecars: allow, isCancelled: { handle.isCancelled }
                    )
                } catch is CancellationError {
                    return StampReport(cancelled: true)
                }
            }
            try verifyScope()
            return IconStamper.stamp(
                files: targets,
                denylist: denylist,
                allowSidecars: allow,
                mount: mount,
                verifyScope: verifyScope,
                progress: { current, total, name in
                    handle.report(StampProgress(
                        listing: false,
                        current: current,
                        total: total,
                        filename: name
                    ))
                },
                isCancelled: { handle.isCancelled }
            )
        }
    }

    private func performClear(_ folder: IconFolder) async {
        await run(folder, operation: .remove) { resolved, _, denylist, handle in
            handle.report(.listing)
            let mount = try VolumeFacts.inspect(resolved).writableMount()
            let files = IconStamper.rafFiles(
                in: resolved,
                denylist: denylist,
                isCancelled: { handle.isCancelled }
            )
            if handle.isCancelled { return StampReport(cancelled: true) }
            return IconStamper.clear(
                files: files,
                denylist: denylist,
                mount: mount,
                progress: { current, total, name in
                    handle.report(StampProgress(
                        listing: false,
                        current: current,
                        total: total,
                        filename: name
                    ))
                },
                isCancelled: { handle.isCancelled }
            )
        }
    }

    private func run(
        _ folder: IconFolder,
        operation: FolderOperation,
        usesSidecarConsent: Bool = false,
        work: @escaping @Sendable (URL, FolderStorageIdentity?, [String], JobHandle) throws -> StampReport
    ) async {
        let handle = JobHandle()
        let jobID = handle.id
        handle.onProgress = { [weak self] progress in
            Task { @MainActor in
                guard let self, self.job?.id == jobID else { return }
                self.progress = progress
            }
        }
        job = handle
        let operationJob = FolderJob(id: jobID, folderID: folder.id, operation: operation)
        activeJob = operationJob
        stopping = false
        busy = true
        progress = .listing

        let consent = usesSidecarConsent ? sidecarConsent[folder.id] : nil
        let result: FolderResult
        do {
            let resolved = try resolveAndAccess(folder)
            defer { bookmarkAccess.stop(resolved) }
            if let consent, !consent.matches(resolved) {
                sidecarConsent.removeValue(forKey: folder.id)
                if let i = folders.firstIndex(where: { $0.id == folder.id }) {
                    folders[i].allowSidecars = false
                }
                throw IconStampError.denied("The folder or volume changed. Enable ._ metadata files again if needed.")
            }
            StampLog.notice("access \(resolved.path)")
            let execute: ([String]) async throws -> StampReport = { denylist in
                try await withCheckedThrowingContinuation { continuation in
                    IconStamper.queue.async {
                        do {
                            continuation.resume(returning: try work(resolved, consent, denylist, handle))
                        } catch {
                            continuation.resume(throwing: error)
                        }
                    }
                }
            }
            let report = if operation == .testStorage {
                try await execute([])
            } else {
                try await withResolvedDenylist(execute)
            }
            result = FolderResult(job: operationJob, report: report, error: nil)
            StampLog.notice("done \(folder.displayPath) \(report.message)")
        } catch {
            result = FolderResult(job: operationJob, report: nil, error: error.localizedDescription)
            StampLog.error("job \(folder.displayPath) \(error.stampDetail)")
        }
        latestResult = result
        status = result.error ?? result.report?.message ?? ""
        if let i = folders.firstIndex(where: { $0.id == folder.id }) {
            if operation == .testStorage {
                storageResults[folder.id] = result.report?.testedSidecars
            } else {
                folderResults[folder.id] = result
                folders[i].lastNote = status
                save()
            }
        }
        if job?.id == jobID {
            busy = false
            stopping = false
            activeJob = nil
            progress = nil
            job = nil
        }
    }

    /// Hold every exclusion's scope until work finishes. If any exclusion
    /// cannot be resolved or accessed, stop rather than silently stamping it.
    func withResolvedDenylist<T: Sendable>(
        _ work: ([String]) async throws -> T
    ) async throws -> T {
        var resolved: [URL] = []
        defer { resolved.forEach { bookmarkAccess.stop($0) } }
        for folder in folders.filter({ $0.kind == .ignore }) {
            do {
                resolved.append(try resolveAndAccess(folder))
            } catch {
                throw IconStampError.denied(
                    "Could not open excluded folder \(folder.displayPath). Remove the unavailable exclusion from the list, then add the folder again."
                )
            }
        }
        return try await work(resolved.map(\.path))
    }

    /// Start the security scope before refreshing a stale bookmark. Reinstall
    /// marks bookmarks stale; `bookmarkData` without access throws
    /// "The file couldn’t be opened."
    private func resolveAndAccess(_ folder: IconFolder, quietly: Bool = false) throws -> URL {
        var stale = false
        let options: URL.BookmarkResolutionOptions = quietly
            ? [.withSecurityScope, .withoutUI, .withoutMounting] : [.withSecurityScope]
        let url = try URL(
            resolvingBookmarkData: folder.bookmark,
            options: options,
            relativeTo: nil,
            bookmarkDataIsStale: &stale
        )
        let accessed = bookmarkAccess.start(url)
        guard accessed else {
            StampLog.error("startAccessing failed \(url.path)")
            throw IconStampError.denied("Could not open \(url.path). Drop the folder again.")
        }
        guard IconStampPolicy.isStampableFolder(url) else {
            bookmarkAccess.stop(url)
            throw IconStampError.denied("Folder \(url.path) is unavailable. Drop the folder again.")
        }
        if let i = folders.firstIndex(where: { $0.id == folder.id }) {
            folders[i].displayPath = url.path
            if stale {
                do {
                    folders[i].bookmark = try url.bookmarkData(
                        options: .withSecurityScope,
                        includingResourceValuesForKeys: nil,
                        relativeTo: nil
                    )
                    StampLog.notice("refreshed stale bookmark \(url.path)")
                } catch {
                    StampLog.error("bookmark refresh \(url.path) \(error.stampDetail)")
                }
            }
        }
        return url
    }

    private func load() {
        if let data = defaults.data(forKey: foldersKey),
           let decoded = try? JSONDecoder().decode([IconFolder].self, from: data)
        {
            folders = decoded
        }
        let leftover = defaults.string(forKey: denylistKey) ?? ""
        if !leftover.isEmpty {
            for line in leftover.split(whereSeparator: \.isNewline) {
                let path = (String(line) as NSString).standardizingPath
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                guard !path.isEmpty, !folders.contains(where: { $0.displayPath == path }) else { continue }
                folders.append(
                    IconFolder(bookmark: Data(), displayPath: path, fstype: "", kind: .ignore)
                )
            }
            defaults.removeObject(forKey: denylistKey)
            save()
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(folders) {
            defaults.set(data, forKey: foldersKey)
        }
    }
}
