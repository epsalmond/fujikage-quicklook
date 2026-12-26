import AppKit
import Darwin
import XCTest
import os
@testable import FujikageQL

final class IconStamperTests: XCTestCase {
    func testStampDoesNotRewriteRAFBytesAndSecondPassSkips() throws {
        let url = try writeRAF(in: try makeTempDir("stamp"))
        let before = try Data(contentsOf: url)

        let first = IconStamper.stamp(files: [url], denylist: [], allowSidecars: false)
        XCTAssertEqual(first.failed, 0, first.notes.joined(separator: "; "))
        XCTAssertEqual(first.stamped, 1)
        XCTAssertEqual(first.alreadyStamped, 0)
        XCTAssertEqual(try Data(contentsOf: url), before)
        XCTAssertTrue(try IconStampPolicy.hasCustomIcon(at: url))
        try assertCurrentStamp(url)

        let second = IconStamper.stamp(files: [url], denylist: [], allowSidecars: false)
        XCTAssertEqual(second.stamped, 0)
        XCTAssertEqual(second.alreadyStamped, 1)
        XCTAssertEqual(second.failed, 0)
        XCTAssertEqual(try Data(contentsOf: url), before)
    }

    func testAppKitResolvesTheAppliedIconAndRestoresTheOriginal() throws {
        let url = try writeRAF(in: try makeTempDir("resolved-icon"))
        let original = try XCTUnwrap(NSWorkspace.shared.icon(forFile: url.path).tiffRepresentation)
        let applied = IconStamper.stamp(files: [url], denylist: [], allowSidecars: false)
        XCTAssertEqual(applied.stamped, 1, applied.notes.joined())
        let custom = try XCTUnwrap(NSWorkspace.shared.icon(forFile: url.path).tiffRepresentation)
        XCTAssertNotEqual(custom, original)
        XCTAssertEqual(IconStamper.clear(files: [url], denylist: []).cleared, 1)
        let cleared = try XCTUnwrap(NSWorkspace.shared.icon(forFile: url.path).tiffRepresentation)
        XCTAssertEqual(cleared, original)
    }

    func testStampSkipsWhenFinderInfoAlreadyHasCustomIcon() throws {
        let url = try writeRAF(in: try makeTempDir("skip"), width: 8, height: 8)
        var info = Data(count: 32)
        info[8] = 0x04
        try setXAttr("com.apple.FinderInfo", info, at: url)
        XCTAssertTrue(try IconStampPolicy.hasCustomIcon(at: url))

        let before = try Data(contentsOf: url)
        let report = IconStamper.stamp(files: [url], denylist: [], allowSidecars: false)
        XCTAssertEqual(report.alreadyStamped, 1)
        XCTAssertEqual(report.stamped, 0)
        XCTAssertEqual(try Data(contentsOf: url), before)
    }

    func testStampHonorsDenylist() throws {
        let dir = try makeTempDir("deny")
        let url = try writeRAF(in: dir)
        let report = IconStamper.stamp(files: [url], denylist: [dir.path], allowSidecars: false)
        XCTAssertEqual(report.skipped, 1)
        XCTAssertEqual(report.stamped, 0)
        XCTAssertFalse(try IconStampPolicy.hasCustomIcon(at: url))
    }

    func testClearRemovesOnlyOurIcon() throws {
        let dir = try makeTempDir("clear")
        let ours = try writeRAF(in: dir, name: "DSCF0001.RAF")
        let theirs = try writeRAF(in: dir, name: "DSCF0002.RAF")
        let bare = try writeRAF(in: dir, name: "DSCF0003.RAF")

        XCTAssertEqual(IconStamper.stamp(files: [ours], denylist: [], allowSidecars: false).stamped, 1)
        // Someone else's icon: Finder-style, no marker.
        let cg = try XCTUnwrap(RAFEmbeddedJPEG.thumbnailImage(fromJPEG: try makeJPEG(width: 8, height: 8), maxPixelSize: 8))
        let foreign = NSImage(cgImage: cg, size: NSSize(width: 8, height: 8))
        XCTAssertTrue(NSWorkspace.shared.setIcon(foreign, forFile: theirs.path, options: []))
        XCTAssertTrue(try IconStampPolicy.hasCustomIcon(at: theirs))
        XCTAssertNil(try IconStampPolicy.stampMarker(at: theirs))

        let report = IconStamper.clear(files: [ours, theirs, bare], denylist: [])
        XCTAssertEqual(report.cleared, 1)
        XCTAssertEqual(report.notOurs, 1)
        XCTAssertEqual(report.failed, 0)
        XCTAssertEqual(report.summary, "cleared 1, not ours 1.")
        XCTAssertFalse(try IconStampPolicy.hasCustomIcon(at: ours))
        XCTAssertNil(try IconStampPolicy.stampMarker(at: ours))
        XCTAssertTrue(try IconStampPolicy.hasCustomIcon(at: theirs), "foreign icon must survive Clear")
    }

    func testClearPreservesAReplacementIcon() throws {
        let url = try writeRAF(in: try makeTempDir("replacement"))
        XCTAssertEqual(IconStamper.stamp(files: [url], denylist: [], allowSidecars: false).stamped, 1)
        let replacement = try XCTUnwrap(NSImage(named: NSImage.cautionName))
        XCTAssertTrue(NSWorkspace.shared.setIcon(replacement, forFile: url.path, options: []))

        let report = IconStamper.clear(files: [url], denylist: [])
        XCTAssertEqual(report.cleared, 0)
        XCTAssertTrue(try IconStampPolicy.hasCustomIcon(at: url))
        XCTAssertFalse(report.notes.isEmpty)
    }

    func testClearPreservesLaterSidecarAndOtherAttributes() throws {
        let url = try writeRAF(in: try makeTempDir("sidecar"))
        XCTAssertEqual(IconStamper.stamp(files: [url], denylist: [], allowSidecars: true, io: sidecarAppearsAfterStamp()).stamped, 1)
        let sidecar = IconStampPolicy.appleDoubleSidecar(for: url)
        let payload = Data([0x00, 0x05, 0x16, 0x07])
        try payload.write(to: sidecar)
        try setXAttr("com.example.later", payload, at: url)
        var info = try XCTUnwrap(readAttribute(.finderInfo, at: url))
        info[9] |= 0x02
        try setXAttr(StampAttribute.finderInfo.rawValue, info, at: url)

        let report = IconStamper.clear(files: [url], denylist: [])
        XCTAssertEqual(report.cleared, 1, report.notes.joined())
        XCTAssertEqual(try Data(contentsOf: sidecar), payload)
        let otherSize = getxattr(url.path, "com.example.later", nil, 0, 0, 0)
        XCTAssertEqual(otherSize, payload.count)
        info[8] &= ~0x04
        XCTAssertEqual(try readAttribute(.finderInfo, at: url), info)
    }

    func testClearPreservesChangedResourceFork() throws {
        let url = try writeRAF(in: try makeTempDir("resource"))
        XCTAssertEqual(IconStamper.stamp(files: [url], denylist: [], allowSidecars: false).stamped, 1)
        let later = try XCTUnwrap(readAttribute(.resourceFork, at: url)) + Data([0x01, 0x02, 0x03])
        try setXAttr(StampAttribute.resourceFork.rawValue, later, at: url)

        let report = IconStamper.clear(files: [url], denylist: [])
        XCTAssertEqual(report.notOurs, 1)
        XCTAssertEqual(report.cleared, 0)
        XCTAssertEqual(try readAttribute(.resourceFork, at: url), later)
        XCTAssertTrue(try IconStampPolicy.hasCustomIcon(at: url))
    }

    func testStampPreservesExistingResourceForkWithoutIcon() throws {
        let url = try writeRAF(in: try makeTempDir("existing-resource"))
        let payload = Data([0x01, 0x02, 0x03])
        try setXAttr(StampAttribute.resourceFork.rawValue, payload, at: url)

        let report = IconStamper.stamp(files: [url], denylist: [], allowSidecars: false)
        XCTAssertEqual(report.skipped, 1)
        XCTAssertEqual(report.stamped, 0)
        XCTAssertEqual(try readAttribute(.resourceFork, at: url), payload)
        XCTAssertFalse(try IconStampPolicy.hasCustomIcon(at: url))
    }

    func testClearSkipsBothLegacyMarkers() throws {
        let dir = try makeTempDir("legacy")
        for value in ["icon", "icon+sidecar"] {
            let url = try writeRAF(in: dir, name: value + ".raf")
            XCTAssertEqual(IconStamper.stamp(files: [url], denylist: [], allowSidecars: false).stamped, 1)
            try setXAttr(StampAttribute.marker.rawValue, Data(value.utf8), at: url)

            let report = IconStamper.clear(files: [url], denylist: [])
            XCTAssertEqual(report.notOurs, 1)
            XCTAssertTrue(try IconStampPolicy.hasCustomIcon(at: url))
            XCTAssertEqual(try IconStampPolicy.stampMarker(at: url), .legacy)
        }
    }

    func testUnreadableOwnershipStopsClearAndApply() throws {
        let url = try writeRAF(in: try makeTempDir("unreadable"))
        XCTAssertEqual(IconStamper.stamp(files: [url], denylist: [], allowSidecars: false).stamped, 1)
        for unreadable in [StampAttribute.finderInfo, .resourceFork, .marker] {
            var io = StampIO.live
            io.readAttribute = { fd, name in
                if name == unreadable { throw POSIXError(.EACCES) }
                return try StampIO.live.readAttribute(fd, name)
            }
            io.writeAttribute = { _, _, _, _ in XCTFail("Unreadable metadata must prevent writes") }
            io.removeAttribute = { _, _ in XCTFail("Unreadable metadata must prevent removal") }
            let failed = IconStamper.clear(files: [url], denylist: [], io: io)
            XCTAssertEqual(failed.failed, 1)
            XCTAssertEqual(failed.cleared, 0)
            try assertCurrentStamp(url)
        }

        var io = StampIO.live
        io.readAttribute = { _, _ in throw POSIXError(.EACCES) }
        let failed = IconStamper.stamp(files: [url], denylist: [], allowSidecars: true, io: io)
        XCTAssertEqual(failed.failed, 1)
        XCTAssertEqual(failed.stamped, 0)
        try assertCurrentStamp(url)
    }

    func testFailedClearPreservesOwnershipAndCanRetry() throws {
        let url = try writeRAF(in: try makeTempDir("clear-retry"))
        let bytes = try Data(contentsOf: url)
        XCTAssertEqual(IconStamper.stamp(files: [url], denylist: [], allowSidecars: true).stamped, 1)
        try FileManager.default.setAttributes([.posixPermissions: 0o444], ofItemAtPath: url.path)
        var io = StampIO.live
        io.removeAttribute = { _, _ in throw POSIXError(.EIO) }

        let failed = IconStamper.clear(files: [url], denylist: [], io: io)
        XCTAssertEqual(failed.failed, 1)
        XCTAssertEqual(failed.cleared, 0)
        XCTAssertEqual(failed.failedFiles, [url.lastPathComponent])
        XCTAssertTrue(try IconStampPolicy.hasCustomIcon(at: url))
        try assertCurrentStamp(url)
        XCTAssertEqual(posixMode(url), 0o444)

        let retry = IconStamper.clear(files: [url], denylist: [])
        XCTAssertEqual(retry.failed, 0)
        XCTAssertEqual(retry.cleared, 1)
        XCTAssertFalse(try IconStampPolicy.hasCustomIcon(at: url))
        XCTAssertNil(try IconStampPolicy.stampMarker(at: url))
        XCTAssertEqual(try Data(contentsOf: url), bytes)
        XCTAssertEqual(posixMode(url), 0o444)
    }

    func testClearReportsMarkerAndModeRestorationFailures() throws {
        let url = try writeRAF(in: try makeTempDir("clear-incomplete"))
        XCTAssertEqual(IconStamper.stamp(files: [url], denylist: [], allowSidecars: false).stamped, 1)
        try FileManager.default.setAttributes([.posixPermissions: 0o444], ofItemAtPath: url.path)
        var io = StampIO.live
        io.removeAttribute = { fd, name in
            if name == .marker { throw POSIXError(.EIO) }
            try StampIO.live.removeAttribute(fd, name)
        }
        io.changeMode = { fd, mode in
            if mode == 0o444 { throw POSIXError(.EACCES) }
            try StampIO.live.changeMode(fd, mode)
        }

        let report = IconStamper.clear(files: [url], denylist: [], io: io)
        XCTAssertEqual(report.failed, 1)
        XCTAssertEqual(report.cleared, 0)
        XCTAssertTrue(report.notes.joined().contains("restore the original file permissions"))
        XCTAssertTrue(report.notes.joined().contains(POSIXError(.EIO).localizedDescription))
        XCTAssertNotNil(try IconStampPolicy.stampMarker(at: url))
    }

    func testClearRetriesOrphanedMarkerAfterThumbnailRemoval() throws {
        let url = try writeRAF(in: try makeTempDir("orphan-retry"))
        XCTAssertEqual(IconStamper.stamp(files: [url], denylist: [], allowSidecars: false).stamped, 1)
        var io = StampIO.live
        io.removeAttribute = { fd, name in
            if name == .marker { throw POSIXError(.EIO) }
            try StampIO.live.removeAttribute(fd, name)
        }

        XCTAssertEqual(IconStamper.clear(files: [url], denylist: [], io: io).failed, 1)
        XCTAssertFalse(try IconStampPolicy.hasCustomIcon(at: url))
        XCTAssertNil(try readAttribute(.resourceFork, at: url))
        XCTAssertNotNil(try readAttribute(.marker, at: url))
        XCTAssertEqual(IconStamper.clear(files: [url], denylist: []).cleared, 1)
        XCTAssertNil(try readAttribute(.marker, at: url))
        XCTAssertEqual(IconStamper.stamp(files: [url], denylist: [], allowSidecars: false).stamped, 1)
    }

    func testApplyAndClearRecoverOrphanedLegacyAndCurrentMarkers() throws {
        let parent = try makeTempDir("orphan")
        let markers = [Data("icon".utf8), Data("icon+sidecar".utf8), StampMarker.record(for: Data([0xAA]))]
        let tag = Data([0x01, 0x02])
        var info = Data(count: 32)
        info[9] = 0x02
        for (index, marker) in markers.enumerated() {
            let url = try writeRAF(in: parent, name: "orphan-\(index).RAF")
            try setXAttr("com.example.tag", tag, at: url)
            try setXAttr(StampAttribute.finderInfo.rawValue, info, at: url)
            try setXAttr(StampAttribute.marker.rawValue, marker, at: url)

            XCTAssertEqual(IconStamper.clear(files: [url], denylist: []).cleared, 1)
            XCTAssertEqual(try readAttribute(.finderInfo, at: url), info)
            XCTAssertEqual(getxattr(url.path, "com.example.tag", nil, 0, 0, 0), tag.count)
            XCTAssertNil(try readAttribute(.marker, at: url))

            try setXAttr(StampAttribute.marker.rawValue, marker, at: url)
            XCTAssertEqual(IconStamper.stamp(files: [url], denylist: [], allowSidecars: false).stamped, 1)
            try assertCurrentStamp(url)
        }
    }

    func testApplyAndClearPreserveAmbiguousOrphanedMarkers() throws {
        let parent = try makeTempDir("uncertain-marker")
        let unknown = try writeRAF(in: parent, name: "unknown.RAF")
        let forked = try writeRAF(in: parent, name: "forked.RAF")
        let flagged = try writeRAF(in: parent, name: "flagged.RAF")
        let fork = Data([0xAA])
        let knownMarker = StampMarker.record(for: fork)
        let unknownMarker = Data("unknown".utf8)
        try setXAttr(StampAttribute.marker.rawValue, unknownMarker, at: unknown)
        try setXAttr(StampAttribute.marker.rawValue, knownMarker, at: forked)
        try setXAttr(StampAttribute.resourceFork.rawValue, fork, at: forked)
        var info = Data(count: 32)
        info[8] = 0x04
        try setXAttr(StampAttribute.finderInfo.rawValue, info, at: flagged)
        try setXAttr(StampAttribute.marker.rawValue, knownMarker, at: flagged)

        let urls = [unknown, forked, flagged]
        XCTAssertEqual(IconStamper.clear(files: urls, denylist: []).notOurs, 3)
        XCTAssertEqual(IconStamper.stamp(files: urls, denylist: [], allowSidecars: false).stamped, 0)
        XCTAssertEqual(try readAttribute(.marker, at: unknown), unknownMarker)
        XCTAssertEqual(try readAttribute(.marker, at: forked), knownMarker)
        XCTAssertEqual(try readAttribute(.resourceFork, at: forked), fork)
        XCTAssertEqual(try readAttribute(.marker, at: flagged), knownMarker)
        XCTAssertEqual(try readAttribute(.finderInfo, at: flagged), info)
    }

    func testApplyContinuesAfterVerifiedUnchangedOrphanRemovalFailure() throws {
        let parent = try makeTempDir("orphan-removal-failure")
        let first = try writeRAF(in: parent, name: "orphan.RAF")
        let second = try writeRAF(in: parent, name: "later.RAF")
        let marker = Data("icon".utf8)
        try setXAttr(StampAttribute.marker.rawValue, marker, at: first)
        var info = Data(count: 32)
        info[9] = 0x02
        try setXAttr(StampAttribute.finderInfo.rawValue, info, at: first)
        try FileManager.default.setAttributes([.posixPermissions: 0o444], ofItemAtPath: first.path)
        var io = StampIO.live
        io.removeAttribute = { fd, name in
            if name == .marker { throw POSIXError(.EACCES) }
            try StampIO.live.removeAttribute(fd, name)
        }

        let report = IconStamper.stamp(files: [first, second], denylist: [], allowSidecars: false, io: io)

        XCTAssertEqual(report.failedFiles, [first.lastPathComponent])
        XCTAssertEqual(report.stamped, 1, report.message)
        XCTAssertEqual(try readAttribute(.marker, at: first), marker)
        XCTAssertEqual(try readAttribute(.finderInfo, at: first), info)
        XCTAssertNil(try readAttribute(.resourceFork, at: first))
        XCTAssertEqual(posixMode(first), 0o444)
        try assertCurrentStamp(second)
    }

    func testClearRechecksOrphanedMarkerAfterWriteAccessIsPrepared() throws {
        let url = try writeRAF(in: try makeTempDir("orphan-replaced"))
        let replacement = Data("changed".utf8)
        try setXAttr(StampAttribute.marker.rawValue, Data("icon".utf8), at: url)
        try FileManager.default.setAttributes([.posixPermissions: 0o444], ofItemAtPath: url.path)
        var io = StampIO.live
        io.changeMode = { fd, mode in
            try StampIO.live.changeMode(fd, mode)
            if mode & S_IWUSR != 0 {
                try StampIO.live.writeAttribute(fd, .marker, replacement, XATTR_REPLACE)
            }
        }

        let report = IconStamper.clear(files: [url], denylist: [], io: io)
        XCTAssertEqual(report.cleared, 0)
        XCTAssertEqual(report.notOurs, 1)
        XCTAssertEqual(try readAttribute(.marker, at: url), replacement)
        XCTAssertEqual(posixMode(url), 0o444)
    }

    func testFailedSidecarRollbackRetainsOwnershipForClear() throws {
        let url = try writeRAF(in: try makeTempDir("rollback-retry"))
        var io = sidecarAppearsAfterStamp()
        io.removeAttribute = { _, _ in throw POSIXError(.EIO) }

        let report = IconStamper.stamp(files: [url], denylist: [], allowSidecars: false, io: io)
        XCTAssertEqual(report.failed, 1)
        XCTAssertEqual(report.stamped, 0)
        XCTAssertTrue(report.notes.joined().contains("Rollback incomplete"))
        XCTAssertTrue(try IconStampPolicy.hasCustomIcon(at: url))
        try assertCurrentStamp(url)
        XCTAssertEqual(IconStamper.clear(files: [url], denylist: []).cleared, 1)
    }

    func testMarkerWriteFailureRollsBackOnlyOurMetadata() throws {
        let url = try writeRAF(in: try makeTempDir("marker-failure"))
        var info = Data(count: 32)
        info[9] = 0x02
        try setXAttr(StampAttribute.finderInfo.rawValue, info, at: url)
        var io = StampIO.live
        io.writeAttribute = { fd, name, data, flags in
            if name == .marker { throw POSIXError(.EIO) }
            try StampIO.live.writeAttribute(fd, name, data, flags)
        }

        let report = IconStamper.stamp(files: [url], denylist: [], allowSidecars: false, io: io)
        XCTAssertEqual(report.failed, 1)
        XCTAssertEqual(report.stamped, 0)
        XCTAssertFalse(report.notes.joined().contains("Rollback incomplete"), report.notes.joined())
        XCTAssertNil(try readAttribute(.resourceFork, at: url))
        XCTAssertNil(try readAttribute(.marker, at: url))
        XCTAssertEqual(try readAttribute(.finderInfo, at: url), info)
    }

    func testMarkerFailurePreservesAReplacementWrittenDuringApply() throws {
        let url = try writeRAF(in: try makeTempDir("rollback-replacement"))
        let replacement = Data([0x01, 0x02, 0x03])
        var io = StampIO.live
        io.writeAttribute = { fd, name, data, flags in
            if name == .marker {
                try StampIO.live.removeAttribute(fd, .resourceFork)
                try StampIO.live.writeAttribute(fd, .resourceFork, replacement, XATTR_CREATE)
                throw POSIXError(.EIO)
            }
            try StampIO.live.writeAttribute(fd, name, data, flags)
        }

        let report = IconStamper.stamp(files: [url], denylist: [], allowSidecars: false, io: io)
        XCTAssertEqual(report.failed, 1)
        XCTAssertTrue(report.notes.joined().contains("Rollback incomplete"))
        XCTAssertEqual(try readAttribute(.resourceFork, at: url), replacement)
        XCTAssertTrue(try IconStampPolicy.hasCustomIcon(at: url))
    }

    private func sidecarAppearsAfterStamp() -> StampIO {
        StampIO(sidecarExists: { try IconStampPolicy.hasCustomIcon(at: $0) })
    }

    private func readAttribute(_ attribute: StampAttribute, at url: URL) throws -> Data? {
        try StampFile.withOpen(url) { file in try StampIO.live.readAttribute(file.fd, attribute) }
    }

    private func assertCurrentStamp(_ url: URL) throws {
        let fork = try XCTUnwrap(readAttribute(.resourceFork, at: url))
        XCTAssertEqual(try readAttribute(.marker, at: url), StampMarker.record(for: fork))
    }

    func testStampRollsBackAndStopsOnSidecarWhenNotAllowed() throws {
        let dir = try makeTempDir("rollback")
        let first = try writeRAF(in: dir, name: "DSCF0001.RAF")
        let second = try writeRAF(in: dir, name: "DSCF0002.RAF")
        let report = IconStamper.stamp(
            files: [first, second],
            denylist: [],
            allowSidecars: false,
            io: sidecarAppearsAfterStamp()
        )
        XCTAssertEqual(report.stamped, 0)
        XCTAssertEqual(report.failed, 1)
        XCTAssertEqual(report.appleDouble, 1)
        XCTAssertEqual(report.failedFiles, ["DSCF0001.RAF"])
        XCTAssertTrue(report.notes.joined().contains("._ metadata"))
        XCTAssertFalse(try IconStampPolicy.hasCustomIcon(at: first), "rolled back")
        XCTAssertNil(try IconStampPolicy.stampMarker(at: first))
        XCTAssertFalse(try IconStampPolicy.hasCustomIcon(at: second), "stopped before the second file")
    }

    func testIncompleteSidecarRollbackIsProminentAndStopsTheBatch() throws {
        let parent = try makeTempDir("rollback-status")
        let earlier = try (1...3).map { index in
            let url = try writeRAF(in: parent, name: "skip-\(index).RAF")
            try setXAttr(StampAttribute.resourceFork.rawValue, Data([0xAA]), at: url)
            return url
        }
        let failed = try writeRAF(in: parent, name: "unexpected.RAF")
        let later = try writeRAF(in: parent, name: "later.RAF")
        let sidecar = IconStampPolicy.appleDoubleSidecar(for: failed)
        let payload = Data([0x00, 0x05, 0x16, 0x07, 0xCC])
        let io = StampIO(sidecarExists: { url in
            if url == failed, try IconStampPolicy.hasCustomIcon(at: url),
               try !StampIO.live.sidecarExists(url) {
                try payload.write(to: sidecar, options: .withoutOverwriting)
            }
            return try StampIO.live.sidecarExists(url)
        })

        let report = IconStamper.stamp(files: earlier + [failed, later], denylist: [], allowSidecars: false, io: io)
        XCTAssertEqual(report.skipped, 3)
        XCTAssertEqual(report.stamped, 0)
        XCTAssertEqual(report.failed, 1)
        let firstNote = try XCTUnwrap(report.notes.first)
        XCTAssertTrue(firstNote.contains("Rollback incomplete"), report.notes.joined(separator: " | "))
        XCTAssertTrue(firstNote.contains(sidecar.path))
        XCTAssertTrue(report.message.hasPrefix(firstNote))
        XCTAssertEqual(try Data(contentsOf: sidecar), payload)
        XCTAssertFalse(try IconStampPolicy.hasCustomIcon(at: failed))
        XCTAssertNil(try IconStampPolicy.stampMarker(at: failed))
        XCTAssertNil(try IconStampPolicy.stampMarker(at: later))
    }

    func testProbeAllowsCleanVolumeAndLeavesPhotoAndDirectoryUntouched() throws {
        let dir = try makeTempDir("probe-ok")
        let url = try writeRAF(in: dir)
        XCTAssertFalse(try IconStamper.probeVolume(in: dir, on: VolumeMount.inspect(dir), allowSidecars: false))
        XCTAssertNil(try IconStampPolicy.stampMarker(at: url))
        XCTAssertFalse(try IconStampPolicy.hasCustomIcon(at: url))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dir.path), [url.lastPathComponent])
    }

    func testProbeDetectsSidecarsEvenWhenOnlyTheMarkerCreatesOne() throws {
        let dir = try makeTempDir("probe-sidecar")
        let io = StampIO(sidecarExists: { url in
            let sidecar = IconStampPolicy.appleDoubleSidecar(for: url)
            if try IconStampPolicy.stampMarker(at: url) != nil {
                try Data([0x01]).write(to: sidecar)
            }
            return try StampIO.live.sidecarExists(url)
        })
        let mount = try VolumeMount.inspect(dir)
        XCTAssertThrowsError(try IconStamper.probeVolume(in: dir, on: mount, allowSidecars: false, io: io)) {
            XCTAssertTrue($0.localizedDescription.contains("._ metadata"))
        }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dir.path), [])
        XCTAssertTrue(try IconStamper.probeVolume(in: dir, on: mount, allowSidecars: true, io: io))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dir.path), [])
    }

    func testProbeFailsClosedOnEveryInconclusiveMetadataOperation() throws {
        let dir = try makeTempDir("probe-inconclusive")
        let mount = try VolumeMount.inspect(dir)
        for attribute in [StampAttribute.finderInfo, .resourceFork, .marker] {
            var io = StampIO.live
            io.writeAttribute = { fd, name, data, flags in
                if name == attribute { throw POSIXError(.EIO) }
                try StampIO.live.writeAttribute(fd, name, data, flags)
            }
            for consent in [false, true] {
                XCTAssertThrowsError(try IconStamper.probeVolume(in: dir, on: mount, allowSidecars: consent, io: io))
                XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dir.path), [])
            }
        }
        var io = StampIO.live
        io.removeAttribute = { _, _ in throw POSIXError(.EIO) }
        XCTAssertThrowsError(try IconStamper.probeVolume(in: dir, on: mount, allowSidecars: true, io: io))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dir.path), [])
        io.sidecarExists = { _ in throw POSIXError(.EACCES) }
        XCTAssertThrowsError(try IconStamper.probeVolume(in: dir, on: mount, allowSidecars: true, io: io))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dir.path), [])
    }

    func testProbeCannotCreateAFixtureInAnUnwritableFolder() throws {
        let dir = try makeTempDir("probe-unwritable")
        let mount = try VolumeMount.inspect(dir)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: dir.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: dir.path) }

        XCTAssertThrowsError(try IconStamper.probeVolume(in: dir, on: mount, allowSidecars: true))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dir.path), [])
    }

    func testProbeReportsCleanupFailureAndPreservesUnexpectedFiles() throws {
        let dir = try makeTempDir("probe-cleanup")
        let io = StampIO(sidecarExists: { url in
            try Data([0x01]).write(to: url.deletingLastPathComponent().appendingPathComponent("unexpected"))
            return false
        })
        XCTAssertThrowsError(
            try IconStamper.probeVolume(in: dir, on: VolumeMount.inspect(dir), allowSidecars: false, io: io)
        ) {
            XCTAssertTrue($0.localizedDescription.contains("Could not clean up"), $0.localizedDescription)
        }
        let leftovers = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
        let fixtureFolder = try XCTUnwrap(leftovers.first)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: fixtureFolder.path), ["unexpected"])
    }

    func testProbeCancelsBeforeAndAfterTheTestWrites() throws {
        let dir = try makeTempDir("probe-cancelled")
        let mount = try VolumeMount.inspect(dir)
        let count = OSAllocatedUnfairLock(initialState: 0)
        for firstCancelledCheck in [1, 2, 4] {
            count.withLock { $0 = 0 }
            XCTAssertThrowsError(try IconStamper.probeVolume(in: dir, on: mount, allowSidecars: true) {
                count.withLock { value in
                    value += 1
                    return value >= firstCancelledCheck
                }
            }) { XCTAssertTrue($0 is CancellationError) }
            XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dir.path), [])
        }
    }

    func testRafFilesSkipsSidecarsDenylistAndPackages() throws {
        let root = try makeTempDir("walk")
        let nested = root.appendingPathComponent("2026/07", isDirectory: true)
        let denied = root.appendingPathComponent("2026/08", isDirectory: true)
        let package = root.appendingPathComponent("Library.photoslibrary", isDirectory: true)
        for dir in [nested, denied, package] {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        let a = try writeRAF(in: nested, name: "a.RAF")
        let b = try writeRAF(in: nested, name: "b.raf")
        _ = try writeRAF(in: denied, name: "c.RAF")
        _ = try writeRAF(in: package, name: "d.RAF")
        try Data().write(to: nested.appendingPathComponent("._a.RAF"))
        try Data().write(to: nested.appendingPathComponent("e.jpg"))

        let found = IconStamper.rafFiles(in: root, denylist: [denied.path])
        XCTAssertEqual(Set(found.map(\.lastPathComponent)), Set([a, b].map(\.lastPathComponent)))
    }

    func testStampDetailIncludesDomainAndCode() {
        let err = NSError(
            domain: NSCocoaErrorDomain,
            code: NSFileReadNoPermissionError,
            userInfo: [
                NSLocalizedDescriptionKey: "The file couldn’t be opened.",
                NSFilePathErrorKey: "/tmp/x.RAF",
                NSUnderlyingErrorKey: NSError(
                    domain: NSPOSIXErrorDomain,
                    code: Int(EACCES),
                    userInfo: [NSLocalizedDescriptionKey: "Permission denied"]
                ),
            ]
        )
        XCTAssertTrue(err.stampDetail.contains("NSCocoaErrorDomain#257"))
        XCTAssertTrue(err.stampDetail.contains("/tmp/x.RAF"))
        XCTAssertTrue(err.stampDetail.contains("NSPOSIXErrorDomain"))
    }

    func testReportSummary() {
        var report = StampReport()
        XCTAssertEqual(report.summary, "Nothing to do.")
        report.alreadyStamped = 71
        XCTAssertEqual(report.summary, "already stamped 71.")
        report.stamped = 2
        XCTAssertEqual(report.summary, "stamped 2, already stamped 71.")
        report.cancelled = true
        XCTAssertEqual(report.summary, "stamped 2, already stamped 71, stopped.")
        XCTAssertEqual(StampReport(cancelled: true).summary, "stopped.")

        var failed = StampReport()
        failed.failed = 3
        failed.failedFiles = ["_DSF9497.RAF", "_DSF9498.RAF", "_DSF9499.RAF"]
        XCTAssertEqual(failed.summary, "failed 3 (_DSF9497.RAF, _DSF9498.RAF, _DSF9499.RAF).")
        failed.failed = 4
        failed.failedFiles.append("_DSF9500.RAF")
        XCTAssertEqual(failed.summary, "failed 4 (_DSF9497.RAF, _DSF9498.RAF, _DSF9499.RAF, …).")
    }

    func testStampReadOnlyAirDropStyleFileRestoresMode() throws {
        let url = try writeRAF(in: try makeTempDir("ro"))
        try FileManager.default.setAttributes([.posixPermissions: 0o444], ofItemAtPath: url.path)
        let before = try Data(contentsOf: url)

        let first = IconStamper.stamp(files: [url], denylist: [], allowSidecars: false)
        XCTAssertEqual(first.failed, 0, first.notes.joined(separator: "; "))
        XCTAssertEqual(first.stamped, 1)
        XCTAssertTrue(try IconStampPolicy.hasCustomIcon(at: url))
        try assertCurrentStamp(url)
        XCTAssertEqual(try Data(contentsOf: url), before)
        XCTAssertEqual(posixMode(url), 0o444)

        let cleared = IconStamper.clear(files: [url], denylist: [])
        XCTAssertEqual(cleared.failed, 0)
        XCTAssertEqual(cleared.cleared, 1)
        XCTAssertFalse(try IconStampPolicy.hasCustomIcon(at: url))
        XCTAssertNil(try IconStampPolicy.stampMarker(at: url))
        XCTAssertEqual(posixMode(url), 0o444)
        XCTAssertEqual(try Data(contentsOf: url), before)
    }

    func testProgressLabelPadsToAtLeastThreeDigits() {
        XCTAssertEqual(StampProgress.listing.label, "Listing RAF files…")
        XCTAssertEqual(
            StampProgress(listing: false, current: 3, total: 100, filename: "").label,
            "Processing 003/100"
        )
        XCTAssertEqual(
            StampProgress(listing: false, current: 3, total: 100, filename: "a.RAF").label,
            "Processing 003/100  a.RAF"
        )
        XCTAssertEqual(
            StampProgress(listing: false, current: 12, total: 1000, filename: "").label,
            "Processing 0012/1000"
        )
    }

    func testCancelStopsBeforeLaterFiles() throws {
        let dir = try makeTempDir("cancel")
        let urls = try (1...3).map { try writeRAF(in: dir, name: "DSCF000\($0).RAF") }

        final class Seen: @unchecked Sendable {
            private let lock = NSLock()
            private var value = 0
            func set(_ n: Int) {
                lock.lock()
                value = n
                lock.unlock()
            }
            func get() -> Int {
                lock.lock()
                defer { lock.unlock() }
                return value
            }
        }
        let seen = Seen()
        let report = IconStamper.stamp(
            files: urls,
            denylist: [],
            allowSidecars: false,
            progress: { current, _, _ in seen.set(current) },
            isCancelled: { seen.get() >= 1 }
        )
        XCTAssertTrue(report.cancelled)
        XCTAssertEqual(report.checked, 1)
        XCTAssertEqual(report.remaining, 2)
        XCTAssertEqual(report.stamped, 1)
        XCTAssertTrue(try IconStampPolicy.hasCustomIcon(at: urls[0]))
        XCTAssertFalse(try IconStampPolicy.hasCustomIcon(at: urls[1]))
        XCTAssertFalse(try IconStampPolicy.hasCustomIcon(at: urls[2]))
    }
}
