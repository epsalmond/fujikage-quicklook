import AppKit
import Darwin
import Foundation

/// Identity of the current mount, independent of its display path.
struct VolumeMount: Equatable, Sendable {
    let fstype: String
    let source: String
    let fsID0: Int32
    let fsID1: Int32
    let isLocal: Bool
    let isReadOnly: Bool

    init(_ stats: statfs) {
        var name = stats.f_fstypename
        fstype = withUnsafeBytes(of: &name) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        var from = stats.f_mntfromname
        source = withUnsafeBytes(of: &from) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        fsID0 = stats.f_fsid.val.0
        fsID1 = stats.f_fsid.val.1
        isLocal = stats.f_flags & UInt32(MNT_LOCAL) != 0
        isReadOnly = stats.f_flags & UInt32(MNT_RDONLY) != 0
    }

    static func inspect(_ url: URL) throws -> VolumeMount {
        var stats = statfs()
        guard statfs(url.path, &stats) == 0 else {
            throw currentFileError("Checking the folder’s volume")
        }
        return VolumeMount(stats)
    }

    static func checkWritable(_ file: StampFile, expected: VolumeMount?) throws {
        var stats = statfs()
        guard fstatfs(file.fd, &stats) == 0 else {
            throw currentFileError("Checking the file’s volume")
        }
        let actual = VolumeMount(stats)
        try actual.requireWritable()
        if let expected, actual != expected {
            throw IconStampError.denied("The file is on a different volume from the thumbnail folder.")
        }
    }

    func requireWritable() throws {
        if isReadOnly { throw IconStampError.denied("Volume is read-only.") }
    }
}

struct VolumeFacts: Equatable, Sendable {
    let mount: VolumeMount?
    let isFileProvider: Bool
    let kind: VolumeKind
    let disposition: StampDisposition

    var fstype: String { mount?.fstype ?? "unknown" }
    var isLocal: Bool { mount?.isLocal ?? false }

    var summary: String {
        guard let mount else { return "Volume unavailable" }
        var parts = [fstype, mount.isLocal ? "local" : "remote"]
        if mount.isReadOnly { parts.append("read-only") }
        if isFileProvider { parts.append("File Provider") }
        return parts.joined(separator: ", ")
    }

    static func inspect(_ url: URL) -> VolumeFacts {
        let mount = try? VolumeMount.inspect(url)
        // There is no resource key for File Provider storage.
        let isFileProvider = url.path.contains("/Library/CloudStorage/") || url.path.contains(".fileprovider")
        let kind = IconStampPolicy.kind(
            fstype: mount?.fstype ?? "unknown",
            isLocal: mount?.isLocal ?? false,
            isFileProvider: isFileProvider
        )
        let disposition: StampDisposition
        if let mount {
            disposition = mount.isReadOnly ? .deny("Volume is read-only.") : IconStampPolicy.disposition(for: kind)
        } else {
            disposition = .deny("Could not identify the folder’s volume.")
        }
        return VolumeFacts(mount: mount, isFileProvider: isFileProvider, kind: kind, disposition: disposition)
    }

    func writableMount() throws -> VolumeMount {
        guard let mount else { throw IconStampError.denied("Could not identify the folder’s volume.") }
        try mount.requireWritable()
        return mount
    }

    func stampMount(allowSidecars: Bool) throws -> VolumeMount {
        let mount = try writableMount()
        if case .deny(let reason) = disposition, !allowSidecars {
            throw IconStampError.denied(reason)
        }
        return mount
    }
}

/// Consent is valid only for this scope and its current mount in this app
/// process. Mount events invalidate it even if macOS later recycles an fsid.
struct FolderStorageIdentity: Equatable, Sendable {
    let mount: VolumeMount
    let device: dev_t
    let inode: ino_t
    let birthSeconds: Int
    let birthNanos: Int
    let mountGeneration: UInt64

    static func inspect(_ url: URL) throws -> FolderStorageIdentity {
        let generation = MountGeneration.shared.current
        let mount = try VolumeMount.inspect(url)
        var info = stat()
        guard stat(url.path, &info) == 0 else { throw currentFileError("Checking the folder’s identity") }
        guard info.st_mode & S_IFMT == S_IFDIR, info.st_ino != 0, generation == MountGeneration.shared.current else {
            throw IconStampError.denied("Could not verify the folder’s storage identity.")
        }
        return FolderStorageIdentity(
            mount: mount, device: info.st_dev, inode: info.st_ino,
            birthSeconds: info.st_birthtimespec.tv_sec, birthNanos: info.st_birthtimespec.tv_nsec,
            mountGeneration: generation
        )
    }

    func matches(_ url: URL) -> Bool {
        (try? Self.inspect(url)) == self
    }
}

private final class MountGeneration: @unchecked Sendable {
    static let shared = MountGeneration()
    private let lock = NSLock()
    private var count: UInt64 = 0
    private var observers: [NSObjectProtocol] = []

    private init() {
        let center = NSWorkspace.shared.notificationCenter
        observers = [
            NSWorkspace.willUnmountNotification, NSWorkspace.didUnmountNotification, NSWorkspace.didMountNotification
        ].map { name in
            center.addObserver(forName: name, object: nil, queue: nil) { [weak self] _ in
                guard let self else { return }
                lock.withLock { count &+= 1 }
            }
        }
    }

    var current: UInt64 { lock.withLock { count } }
}
