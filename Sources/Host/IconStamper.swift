import AppKit
import Darwin
import Foundation

enum IconStampError: Error, LocalizedError {
    case setIconFailed(URL)
    case appleDouble(URL)
    case denied(String)
    case fileSystem(String, Int32)
    case noRAF
    case incomplete(String, Error)

    var errorDescription: String? {
        switch self {
        case .setIconFailed(let url):
            return "Finder refused to set an icon on \(url.lastPathComponent)."
        case .appleDouble(let url):
            return "Applying a thumbnail created ._ metadata for \(url.lastPathComponent)."
        case .denied(let reason):
            return reason
        case .fileSystem(let action, let code):
            let detail = NSError(domain: NSPOSIXErrorDomain, code: Int(code)).localizedDescription
            return "\(action) failed. \(detail) (errno \(code))."
        case .noRAF:
            return "No .raf files in this folder."
        case .incomplete(let action, let error):
            return "\(action) \(error.localizedDescription)"
        }
    }
}

struct StampReport: Sendable {
    var stamped = 0
    var alreadyStamped = 0
    var cleared = 0
    var skipped = 0
    var notOurs = 0
    var failed = 0
    var appleDouble = 0
    var cancelled = false
    var failedFiles: [String] = []
    var retryablePaths: Set<String> = []
    var total = 0
    var checked = 0
    var testedSidecars: Bool?
    var notes: [String] = []
    private(set) var priorityNoteCount = 0

    init(cancelled: Bool = false) {
        self.cancelled = cancelled
    }

    mutating func addPriorityNote(_ note: String) {
        notes.insert(note, at: 0)
        priorityNoteCount += 1
    }

    var remaining: Int { total - checked }
    var skippedCount: Int { skipped + notOurs + alreadyStamped }

    var message: String {
        let visible = notes.prefix(3)
        let priorities = visible.prefix(priorityNoteCount)
        let details = visible.dropFirst(priorityNoteCount)
        return (Array(priorities) + [summary] + Array(details)).joined(separator: " ")
    }

    var summary: String {
        if let testedSidecars {
            return testedSidecars
                ? "This folder uses ._ companion files. Test files were removed."
                : "The test did not create ._ companion files. Test files were removed."
        }
        var parts: [String] = []
        if stamped > 0 { parts.append("stamped \(stamped)") }
        if alreadyStamped > 0 { parts.append("already stamped \(alreadyStamped)") }
        if cleared > 0 { parts.append("cleared \(cleared)") }
        if skipped > 0 { parts.append("skipped \(skipped)") }
        if notOurs > 0 { parts.append("not ours \(notOurs)") }
        if failed > 0 {
            let shown = failedFiles.prefix(3).joined(separator: ", ")
            if shown.isEmpty {
                parts.append("failed \(failed)")
            } else if failedFiles.count > 3 {
                parts.append("failed \(failed) (\(shown), …)")
            } else {
                parts.append("failed \(failed) (\(shown))")
            }
        }
        if appleDouble > 0 { parts.append("._ sidecars \(appleDouble)") }
        if cancelled { parts.append("stopped") }
        if parts.isEmpty { return "Nothing to do." }
        return parts.joined(separator: ", ") + "."
    }
}

struct StampProgress: Equatable, Sendable {
    var listing: Bool
    var current: Int
    var total: Int
    var filename: String

    static let listing = StampProgress(listing: true, current: 0, total: 0, filename: "")

    var label: String {
        if listing { return "Listing RAF files…" }
        let width = max(3, String(total).count)
        let numbers = String(format: "Processing %0\(width)d/%d", current, total)
        if filename.isEmpty { return numbers }
        return numbers + "  " + filename
    }
}

struct StampIO: Sendable {
    var sidecarExists: @Sendable (URL) throws -> Bool = { url in
        let sidecar = IconStampPolicy.appleDoubleSidecar(for: url)
        return try sidecar.withUnsafeFileSystemRepresentation { path in
            guard let path else { throw POSIXError(.EINVAL) }
            var info = stat()
            if lstat(path, &info) == 0 { return true }
            if errno == ENOENT { return false }
            throw currentFileError("Checking for ._ metadata")
        }
    }

    var readAttribute: @Sendable (Int32, StampAttribute) throws -> Data? = { fd, name in
        let size = fgetxattr(fd, name.rawValue, nil, 0, 0, 0)
        if size == -1 && errno == ENOATTR { return nil }
        guard size >= 0 else { throw currentFileError("Reading \(name.rawValue)") }
        guard size <= 16 * 1024 * 1024 else {
            throw IconStampError.denied("\(name.rawValue) is too large to verify safely.")
        }
        var data = Data(count: size)
        let count = data.withUnsafeMutableBytes {
            fgetxattr(fd, name.rawValue, $0.baseAddress, size, 0, 0)
        }
        guard count >= 0 else { throw currentFileError("Reading \(name.rawValue)") }
        guard count == size else {
            throw IconStampError.denied("\(name.rawValue) changed while reading it.")
        }
        return data
    }

    var writeAttribute: @Sendable (Int32, StampAttribute, Data, Int32) throws -> Void = {
        fd, name, data, options in
        let result = data.withUnsafeBytes {
            fsetxattr(fd, name.rawValue, $0.baseAddress, $0.count, 0, options)
        }
        guard result == 0 else { throw currentFileError("Writing \(name.rawValue)") }
    }

    var removeAttribute: @Sendable (Int32, StampAttribute) throws -> Void = { fd, name in
        guard fremovexattr(fd, name.rawValue, 0) == 0 else {
            throw currentFileError("Removing \(name.rawValue)")
        }
    }

    var changeMode: @Sendable (Int32, mode_t) throws -> Void = { fd, mode in
        guard fchmod(fd, mode) == 0 else { throw currentFileError("Changing file permissions") }
    }

    static let live = StampIO()
}

func currentFileError(_ action: String) -> IconStampError {
    .fileSystem(action, errno)
}

struct StampFile {
    let fd: Int32

    static func withOpen<T>(_ url: URL, _ body: (StampFile) throws -> T) throws -> T {
        try url.withUnsafeFileSystemRepresentation { path in
            guard let path else { throw POSIXError(.EINVAL) }
            let fd = open(path, O_RDONLY | O_NONBLOCK | O_NOFOLLOW | O_CLOEXEC)
            guard fd != -1 else { throw currentFileError("Opening the file") }
            defer { close(fd) }
            let file = StampFile(fd: fd)
            guard try file.info().st_mode & S_IFMT == S_IFREG else {
                throw IconStampError.denied("The path does not identify a regular file.")
            }
            return try body(file)
        }
    }

    func info() throws -> stat {
        var info = stat()
        guard fstat(fd, &info) == 0 else { throw currentFileError("Reading file permissions") }
        return info
    }

    func requireSameFile(at url: URL) throws {
        let original = try info()
        var current = stat()
        guard lstat(url.path, &current) == 0 else { throw currentFileError("Checking the file’s identity") }
        guard original.st_dev == current.st_dev, original.st_ino == current.st_ino else {
            throw IconStampError.denied("The file changed while preparing its thumbnail.")
        }
    }

    /// AirDrop can land files as 0444. Change and restore permissions on the
    /// same descriptor, including when a metadata operation fails.
    func withOwnerWrite<T>(io: StampIO, _ body: () throws -> T) throws -> T {
        let mode = try info().st_mode & 0o7777
        guard mode & S_IWUSR == 0 else { return try body() }
        try io.changeMode(fd, mode | S_IWUSR)
        let result = Result { try body() }
        do {
            try io.changeMode(fd, mode)
            guard try info().st_mode & 0o7777 == mode else {
                throw IconStampError.denied("The file still has different permissions.")
            }
        } catch {
            let restore = IconStampError.incomplete("Could not restore the original file permissions.", error)
            if case .failure(let failure) = result {
                throw IconStampError.incomplete(restore.localizedDescription, failure)
            }
            throw restore
        }
        return try result.get()
    }
}

enum IconStamper {
    static let queue = DispatchQueue(
        label: "com.epsalmond.fujikage.quicklook.stamp",
        qos: .userInitiated
    )

    static func rafFiles(
        in root: URL,
        denylist: [String],
        isCancelled: @escaping @Sendable () -> Bool = { false }
    ) -> [URL] {
        guard let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else { return [] }

        var files: [URL] = []
        for case let url as URL in enumerator {
            if isCancelled() { break }
            guard IconStampPolicy.isRAF(url) else { continue }
            if IconStampPolicy.isDenied(url, prefixes: denylist) {
                continue
            }
            files.append(url)
        }
        return files
    }

    /// Exercises the actual icon and marker operations inside the granted
    /// directory. No source photo is needed, even on a folder of existing icons.
    @discardableResult
    static func probeVolume(
        in folder: URL,
        on mount: VolumeMount,
        allowSidecars: Bool,
        io: StampIO = .live,
        isCancelled: () -> Bool = { false }
    ) throws -> Bool {
        if isCancelled() { throw CancellationError() }
        do {
            let actual = try VolumeMount.inspect(folder)
            try actual.requireWritable()
            guard actual == mount else {
                throw IconStampError.denied("The folder’s volume changed before testing.")
            }
            return try withDisposableFile(in: folder) { url in
                if isCancelled() { throw CancellationError() }
                let image = NSImage(size: NSSize(width: 128, height: 128), flipped: false) { rect in
                    NSColor.blue.setFill()
                    rect.fill()
                    return true
                }
                let fork = try makeIconFork(image)
                if isCancelled() { throw CancellationError() }
                let usesSidecars = try StampFile.withOpen(url) { file in
                    try VolumeMount.checkWritable(file, expected: mount)
                    let hadSidecar = try io.sidecarExists(url)
                    guard let createdSidecar = try applyStamp(fork, to: file, url: url, io: io) else {
                        throw IconStampError.denied("The test file already has Finder metadata.")
                    }
                    guard case .cleared = try clearStamp(from: file, io: io) else {
                        throw IconStampError.denied("The test thumbnail could not be verified and cleared.")
                    }
                    let hasSidecar = try io.sidecarExists(url)
                    if (hadSidecar || createdSidecar || hasSidecar) && !allowSidecars {
                        throw IconStampError.denied("The folder stores Finder metadata in ._ files. Enable ._ metadata files for this folder to apply thumbnails.")
                    }
                    return hadSidecar || createdSidecar || hasSidecar
                }
                if isCancelled() { throw CancellationError() }
                return usesSidecars
            }
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw IconStampError.incomplete("Could not verify thumbnail metadata in \(folder.lastPathComponent).", error)
        }
    }

    static func stamp(
        files: [URL],
        denylist: [String],
        allowSidecars: Bool,
        mount: VolumeMount? = nil,
        verifyScope: () throws -> Void = {},
        io: StampIO = .live,
        progress: (@Sendable (Int, Int, String) -> Void)? = nil,
        isCancelled: (@Sendable () -> Bool)? = nil
    ) -> StampReport {
        var report = StampReport()
        report.total = files.count
        for (index, url) in files.enumerated() {
            if isCancelled?() == true {
                report.cancelled = true
                break
            }
            defer {
                report.checked = index + 1
                progress?(report.checked, files.count, url.lastPathComponent)
            }
            if IconStampPolicy.isDenied(url, prefixes: denylist) {
                report.skipped += 1
                continue
            }
            do {
                try verifyScope()
            } catch {
                recordFailure(error, for: url, in: &report)
                break
            }
            do {
                let stop = try StampFile.withOpen(url) { file in
                    try VolumeMount.checkWritable(file, expected: mount)
                    let info = try IconStampPolicy.finderInfo(at: file, io: io)
                    if info.map(IconStampPolicy.hasCustomIcon(finderInfo:)) == true {
                        report.alreadyStamped += 1
                        return false
                    }
                    let handle = FileHandle(fileDescriptor: file.fd, closeOnDealloc: false)
                    let jpeg = try RAFEmbeddedJPEG.jpegData(from: handle)
                    guard let cg = RAFEmbeddedJPEG.thumbnailImage(fromJPEG: jpeg, maxPixelSize: 1024) else {
                        throw RAFEmbeddedJPEGError.notJPEG
                    }
                    let image = NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
                    let fork = try makeIconFork(image)
                    do {
                        try verifyScope()
                    } catch {
                        recordFailure(error, for: url, in: &report)
                        return true
                    }
                    try file.requireSameFile(at: url)
                    guard let created = try applyStamp(fork, to: file, url: url, io: io) else {
                        report.skipped += 1
                        report.notes.append("\(url.lastPathComponent): Existing Finder metadata was preserved.")
                        return false
                    }
                    if created {
                        report.appleDouble += 1
                        if !allowSidecars {
                            try rollBackUnexpectedSidecar(for: url, file: file, io: io)
                            recordFailure(IconStampError.appleDouble(url), for: url, in: &report)
                            return true
                        }
                    }
                    report.stamped += 1
                    return false
                }
                if stop { break }
            } catch {
                recordFailure(error, for: url, in: &report)
                if case .incomplete? = error as? IconStampError { break }
                if case .fileSystem(_, let code)? = error as? IconStampError,
                   [EAGAIN, EBUSY, EIO, ESTALE, ETIMEDOUT].contains(code) {
                    report.retryablePaths.insert(url.standardizedFileURL.path)
                }
            }
        }
        return report
    }

    private static func rollBackUnexpectedSidecar(for url: URL, file: StampFile, io: StampIO) throws {
        do {
            guard case .cleared = try clearStamp(from: file, io: io) else {
                throw IconStampError.denied("Could not verify the icon for rollback.")
            }
            if try io.sidecarExists(url) {
                let sidecar = IconStampPolicy.appleDoubleSidecar(for: url)
                throw IconStampError.denied("The ._ file remains at \(sidecar.path).")
            }
        } catch {
            throw IconStampError.incomplete("Rollback incomplete.", error)
        }
    }

    static func clear(
        files: [URL],
        denylist: [String],
        mount: VolumeMount? = nil,
        io: StampIO = .live,
        progress: (@Sendable (Int, Int, String) -> Void)? = nil,
        isCancelled: (@Sendable () -> Bool)? = nil
    ) -> StampReport {
        var report = StampReport()
        report.total = files.count
        for (index, url) in files.enumerated() {
            if isCancelled?() == true {
                report.cancelled = true
                break
            }
            defer {
                report.checked = index + 1
                progress?(report.checked, files.count, url.lastPathComponent)
            }
            if IconStampPolicy.isDenied(url, prefixes: denylist) {
                report.skipped += 1
                continue
            }
            do {
                try StampFile.withOpen(url) { file in
                    try VolumeMount.checkWritable(file, expected: mount)
                    try file.requireSameFile(at: url)
                    switch try clearStamp(from: file, io: io) {
                    case .cleared:
                        if try io.sidecarExists(url) {
                            report.notes.append("\(url.lastPathComponent): The ._ file remains with any other metadata.")
                        }
                        report.cleared += 1
                    case .nothingToClear:
                        break
                    case .unowned(let reason):
                        report.notOurs += 1
                        if let reason { report.notes.append("\(url.lastPathComponent): \(reason)") }
                    }
                }
            } catch {
                recordFailure(error, for: url, in: &report)
            }
        }
        return report
    }

    private static func recordFailure(_ error: Error, for url: URL, in report: inout StampReport) {
        report.failed += 1
        report.failedFiles.append(url.lastPathComponent)
        let note = "\(url.lastPathComponent): \(error.localizedDescription)"
        if case .incomplete? = error as? IconStampError {
            report.addPriorityNote(note)
        } else {
            report.notes.append(note)
        }
        StampLog.error("\(url.lastPathComponent) \(error.stampDetail)")
    }

    // Ask AppKit to encode the icon on a disposable file. With known resource
    // bytes we can use descriptor-based and create-only writes on the RAF.
    private static func makeIconFork(_ image: NSImage) throws -> Data {
        try withDisposableFile(in: FileManager.default.temporaryDirectory) { url in
            guard NSWorkspace.shared.setIcon(image, forFile: url.path, options: []) else {
                throw IconStampError.setIconFailed(url)
            }
            return try StampFile.withOpen(url) { file in
                guard let info = try IconStampPolicy.finderInfo(at: file, io: .live),
                      IconStampPolicy.hasCustomIcon(finderInfo: info),
                      let fork = try StampIO.live.readAttribute(file.fd, .resourceFork), !fork.isEmpty else {
                    throw IconStampError.denied("AppKit did not create readable icon metadata.")
                }
                return fork
            }
        }
    }

    /// A nil result means the file has existing metadata that prevents stamping.
    private static func applyStamp(_ fork: Data, to file: StampFile, url: URL, io: StampIO) throws -> Bool? {
        let before = try IconStampPolicy.finderInfo(at: file, io: io)
        guard before.map(IconStampPolicy.hasCustomIcon(finderInfo:)) != true,
              try io.readAttribute(file.fd, .resourceFork) == nil else {
            return nil
        }
        if let marker = try io.readAttribute(file.fd, .marker) {
            guard try removeOrphanedMarker(marker, from: file, io: io, applyingAt: url) else { return nil }
        }
        let after = try IconStampPolicy.finderInfo(before, customIcon: true)
        let marker = StampMarker.record(for: fork)
        let sidecarExisted = try io.sidecarExists(url)
        return try file.withOwnerWrite(io: io) {
            var forkWritten = false
            var infoWritten = false
            var markerWritten = false
            do {
                try io.writeAttribute(file.fd, .resourceFork, fork, XATTR_CREATE)
                forkWritten = true
                guard try IconStampPolicy.finderInfo(at: file, io: io) == before else {
                    throw IconStampError.denied("Finder metadata changed while applying the thumbnail.")
                }
                try io.writeAttribute(file.fd, .finderInfo, after, before == nil ? XATTR_CREATE : XATTR_REPLACE)
                infoWritten = true
                try io.writeAttribute(file.fd, .marker, marker, XATTR_CREATE)
                markerWritten = true
                guard try IconStampPolicy.finderInfo(at: file, io: io) == after,
                      try io.readAttribute(file.fd, .resourceFork) == fork,
                      try io.readAttribute(file.fd, .marker) == marker else {
                    throw IconStampError.denied("The written icon and stamp marker could not be verified.")
                }
                return try io.sidecarExists(url) && !sidecarExisted
            } catch {
                let failure = error
                do {
                    // The marker, when written, lets the shared Clear path
                    // verify the complete icon again. Earlier failures may
                    // leave only a partial stamp.
                    if markerWritten {
                        guard case .cleared = try clearStamp(from: file, io: io) else {
                            throw IconStampError.denied("The icon changed during rollback.")
                        }
                    } else if forkWritten {
                        guard try io.readAttribute(file.fd, .marker) == nil,
                              try io.readAttribute(file.fd, .resourceFork) == fork else {
                            throw IconStampError.denied("The stamp or resource metadata changed during rollback.")
                        }
                        if infoWritten {
                            try removeCustomFlag(from: file, expecting: after, io: io)
                        } else if try IconStampPolicy.finderInfo(at: file, io: io).map(IconStampPolicy.hasCustomIcon(finderInfo:)) == true {
                            throw IconStampError.denied("An icon appeared during rollback. Its metadata was preserved.")
                        }
                        try removeOwnedFork(fork, from: file, io: io)
                    } else if try io.readAttribute(file.fd, .resourceFork) != nil {
                        throw IconStampError.denied("Could not identify the resource metadata after the failed write.")
                    }
                    if !sidecarExisted, try io.sidecarExists(url) {
                        throw IconStampError.denied("A ._ metadata file remains.")
                    }
                } catch {
                    throw IconStampError.incomplete(
                        "Applying the thumbnail failed. \(failure.localizedDescription) Rollback incomplete.", error
                    )
                }
                throw failure
            }
        }
    }

    private enum ClearOutcome {
        case nothingToClear
        case unowned(String?)
        case cleared
    }

    private static func clearStamp(from file: StampFile, io: StampIO) throws -> ClearOutcome {
        let info = try IconStampPolicy.finderInfo(at: file, io: io)
        guard let marker = try io.readAttribute(file.fd, .marker) else {
            return info.map(IconStampPolicy.hasCustomIcon(finderInfo:)) == true ? .unowned(nil) : .nothingToClear
        }
        if info.map(IconStampPolicy.hasCustomIcon(finderInfo:)) != true,
           try removeOrphanedMarker(marker, from: file, io: io) {
            return .cleared
        }
        guard case .icon = StampMarker(marker) else {
            return .unowned("The saved stamp cannot identify the current thumbnail. Metadata was preserved.")
        }
        guard let info, IconStampPolicy.hasCustomIcon(finderInfo: info),
              let fork = try io.readAttribute(file.fd, .resourceFork),
              StampMarker.record(for: fork) == marker else {
            return .unowned("The icon or resource metadata has changed. Metadata was preserved.")
        }
        return try file.withOwnerWrite(io: io) {
            guard try io.readAttribute(file.fd, .marker) == marker,
                  try io.readAttribute(file.fd, .resourceFork) == fork else {
                return .unowned("The icon or resource metadata changed during removal. Metadata was preserved.")
            }
            let clearedInfo = try removeCustomFlag(from: file, expecting: info, io: io)
            do {
                try removeOwnedFork(fork, from: file, io: io)
            } catch {
                let failure = error
                do {
                    // If nothing replaced our resource fork, restore the
                    // flag so the next Clear can retry the verified icon.
                    let current = try IconStampPolicy.finderInfo(at: file, io: io)
                    if try io.readAttribute(file.fd, .resourceFork) == fork,
                       current == clearedInfo || (current == nil && clearedInfo.allSatisfy({ $0 == 0 })) {
                        try io.writeAttribute(file.fd, .finderInfo, info, current == nil ? XATTR_CREATE : XATTR_REPLACE)
                    }
                } catch {
                    throw IconStampError.incomplete(
                        "Could not clear the resource metadata. \(failure.localizedDescription) Restoring the Finder flag failed.", error
                    )
                }
                throw IconStampError.incomplete("Icon removal incomplete.", failure)
            }
            guard try removeMarkerIfOrphaned(marker, from: file, io: io) else {
                throw IconStampError.denied("Icon removal incomplete. The icon or stamp metadata changed.")
            }
            return .cleared
        }
    }

    private static func removeOrphanedMarker(
        _ marker: Data, from file: StampFile, io: StampIO, applyingAt url: URL? = nil
    ) throws -> Bool {
        guard StampMarker(marker) != .unknown else { return false }
        let info = try IconStampPolicy.finderInfo(at: file, io: io)
        guard try markerIsOrphaned(marker, on: file, info: info, io: io) else { return false }
        return try file.withOwnerWrite(io: io) {
            try removeMarkerIfOrphaned(marker, from: file, io: io, applyingAt: url)
        }
    }

    private static func markerIsOrphaned(_ marker: Data, on file: StampFile, info: Data?, io: StampIO) throws -> Bool {
        guard info.map(IconStampPolicy.hasCustomIcon(finderInfo:)) != true,
              try io.readAttribute(file.fd, .resourceFork) == nil else {
            return false
        }
        return try io.readAttribute(file.fd, .marker) == marker
    }

    private static func removeMarkerIfOrphaned(
        _ marker: Data, from file: StampFile, io: StampIO, applyingAt url: URL? = nil
    ) throws -> Bool {
        let companionWasAbsent = try url.map(io.sidecarExists) == false
        let info = try IconStampPolicy.finderInfo(at: file, io: io)
        guard try markerIsOrphaned(marker, on: file, info: info, io: io) else { return false }
        do {
            try io.removeAttribute(file.fd, .marker)
        } catch {
            let message = "The remaining stamp marker could not be removed."
            // Apply can continue only when the failed removal left the known
            // marker and its surroundings intact. Clear may have changed them.
            if let url, companionWasAbsent, (try? io.sidecarExists(url)) == false,
               (try? IconStampPolicy.finderInfo(at: file, io: io) == info) == true,
               (try? markerIsOrphaned(marker, on: file, info: info, io: io)) == true {
                throw IconStampError.denied("\(message) \(error.localizedDescription)")
            }
            throw IconStampError.incomplete(message, error)
        }
        do {
            guard try io.readAttribute(file.fd, .marker) == nil else {
                throw IconStampError.denied("The stamp marker is still present.")
            }
        } catch {
            throw IconStampError.incomplete("Could not verify removal of the stamp marker.", error)
        }
        return true
    }

    private static func removeOwnedFork(_ fork: Data, from file: StampFile, io: StampIO) throws {
        guard try io.readAttribute(file.fd, .resourceFork) == fork else {
            throw IconStampError.denied("The resource metadata changed during removal.")
        }
        try io.removeAttribute(file.fd, .resourceFork)
        guard try io.readAttribute(file.fd, .resourceFork) == nil else {
            throw IconStampError.denied("The resource metadata remains after removal.")
        }
    }

    @discardableResult
    private static func removeCustomFlag(from file: StampFile, expecting info: Data, io: StampIO) throws -> Data {
        guard try IconStampPolicy.finderInfo(at: file, io: io) == info else {
            throw IconStampError.denied("Finder metadata changed during removal.")
        }
        let cleared = try IconStampPolicy.finderInfo(info, customIcon: false)
        try io.writeAttribute(file.fd, .finderInfo, cleared, XATTR_REPLACE)
        return cleared
    }

    /// Remove only the disposable fixture and its own ._ file. An unexpected
    /// entry prevents rmdir and makes the result inconclusive.
    private static func withDisposableFile<T>(in parent: URL, _ body: (URL) throws -> T) throws -> T {
        let dir = parent.appendingPathComponent(".fujikageql-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(
            at: dir, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700]
        )
        let file = dir.appendingPathComponent("thumbnail-test.raf")
        let result = Result {
            try Data().write(to: file, options: .withoutOverwriting)
            return try body(file)
        }
        var failures: [String] = []
        for url in [file, IconStampPolicy.appleDoubleSidecar(for: file)] {
            if unlink(url.path) != 0, errno != ENOENT {
                failures.append(currentFileError("Removing \(url.lastPathComponent)").localizedDescription)
            }
        }
        if rmdir(dir.path) != 0 {
            failures.append(currentFileError("Removing \(dir.lastPathComponent)").localizedDescription)
        }
        if !failures.isEmpty {
            if case .failure(let error) = result { failures.append(error.localizedDescription) }
            throw IconStampError.denied("Could not clean up the temporary thumbnail test at \(dir.path). \(failures.joined(separator: " "))")
        }
        return try result.get()
    }
}
