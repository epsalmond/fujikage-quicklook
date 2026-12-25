import CryptoKit
import Darwin
import Foundation

/// `kHasCustomIcon` in `FileInfo.finderFlags`. FinderInfo xattr is big-endian.
private let finderInfoCustomIconFlag: UInt16 = 0x0400
private let finderInfoFlagOffset = 8
enum StampAttribute: String, Sendable {
    case finderInfo = "com.apple.FinderInfo"
    case resourceFork = "com.apple.ResourceFork"
    case marker = "com.epsalmond.fujikage.stamp"
}

enum StampMarker: Equatable, Sendable {
    case legacy
    case unknown
    case icon(Data)

    private static let prefix = Data("v2:".utf8)

    init(_ bytes: Data) {
        if bytes == Data("icon".utf8) || bytes == Data("icon+sidecar".utf8) {
            self = .legacy
        } else if bytes.count == Self.prefix.count + SHA256.Digest.byteCount,
                  bytes.starts(with: Self.prefix) {
            self = .icon(Data(bytes.dropFirst(Self.prefix.count)))
        } else {
            self = .unknown
        }
    }

    static func record(for fork: Data) -> Data {
        prefix + Data(SHA256.hash(data: fork))
    }
}

enum VolumeKind: Equatable, Sendable {
    case localApple
    case fat
    case nfs
    case smb
    case fileProvider
    case otherRemote
    case unknown
}

enum StampDisposition: Equatable, Sendable {
    case allow
    case deny(String)
    case probeRequired
}

enum IconStampPolicy {
    static func kind(fstype: String, isLocal: Bool, isFileProvider: Bool) -> VolumeKind {
        if isFileProvider { return .fileProvider }
        switch fstype.lowercased() {
        case "apfs", "hfs":
            return isLocal ? .localApple : .otherRemote
        case "exfat", "msdos", "fat", "fat32":
            return .fat
        case "nfs", "nfs4":
            return .nfs
        case "smbfs", "smb", "cifs":
            return .smb
        case "afpfs", "webdav", "fuse", "osxfuse", "macfuse":
            return .otherRemote
        default:
            if isLocal { return .unknown }
            return .otherRemote
        }
    }

    static func disposition(for kind: VolumeKind) -> StampDisposition {
        switch kind {
        case .localApple:
            return .allow
        case .fat:
            return .deny("FAT/exFAT stores Finder icons as ._ sidecar files.")
        case .nfs:
            return .deny(
                "NFS from macOS usually writes ._ AppleDouble files, not ZFS xattrs. SMB with vfs_fruit is the protocol that stores Finder metadata in ZFS xattrs."
            )
        case .fileProvider:
            return .deny("File Provider volumes often strip Finder xattrs.")
        case .smb, .otherRemote, .unknown:
            return .probeRequired
        }
    }

    static func appleDoubleSidecar(for url: URL) -> URL {
        url.deletingLastPathComponent().appendingPathComponent("._" + url.lastPathComponent)
    }

    static func isAppleDoubleName(_ name: String) -> Bool {
        name.hasPrefix("._")
    }

    static func isRAF(_ url: URL) -> Bool {
        !isAppleDoubleName(url.lastPathComponent) && url.pathExtension.lowercased() == "raf"
    }

    static func isDenied(_ url: URL, prefixes: [String]) -> Bool {
        let path = url.standardizedFileURL.path
        return prefixes.contains { prefix in
            let trimmed = (prefix as NSString).standardizingPath
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return false }
            if path.caseInsensitiveCompare(trimmed) == .orderedSame { return true }
            let dir = trimmed.hasSuffix("/") ? trimmed : trimmed + "/"
            return path.lowercased().hasPrefix(dir.lowercased())
        }
    }

    static func isStampableFolder(_ url: URL) -> Bool {
        let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
        return values?.isDirectory == true && values?.isPackage != true
    }

    static func hasCustomIcon(finderInfo data: Data) -> Bool {
        guard data.count >= finderInfoFlagOffset + 2 else { return false }
        let flags = UInt16(data[data.startIndex + finderInfoFlagOffset]) << 8
            | UInt16(data[data.startIndex + finderInfoFlagOffset + 1])
        return flags & finderInfoCustomIconFlag != 0
    }

    static func finderInfo(_ data: Data?, customIcon: Bool) throws -> Data {
        var info = data ?? Data(count: 32)
        guard info.count == 32 else {
            throw IconStampError.denied("Finder metadata has an unexpected size.")
        }
        let mask = UInt8(finderInfoCustomIconFlag >> 8)
        if customIcon {
            info[finderInfoFlagOffset] |= mask
        } else {
            info[finderInfoFlagOffset] &= ~mask
        }
        return info
    }

    static func finderInfo(at file: StampFile, io: StampIO) throws -> Data? {
        let data = try io.readAttribute(file.fd, .finderInfo)
        guard data == nil || data?.count == 32 else {
            throw IconStampError.denied("Finder metadata has an unexpected size.")
        }
        return data
    }

    static func hasCustomIcon(at url: URL) throws -> Bool {
        try StampFile.withOpen(url) { file in
            try finderInfo(at: file, io: .live).map(hasCustomIcon(finderInfo:)) ?? false
        }
    }

    static func stampMarker(at url: URL) throws -> StampMarker? {
        try StampFile.withOpen(url) { file in
            try StampIO.live.readAttribute(file.fd, .marker).map(StampMarker.init)
        }
    }
}
