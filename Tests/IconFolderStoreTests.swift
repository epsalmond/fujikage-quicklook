import AppKit
import Combine
import XCTest
@testable import FujikageQL

@MainActor
final class IconFolderStoreTests: XCTestCase {
    private func makeDefaults() -> UserDefaults {
        let suite = "fkql-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        addTeardownBlock { defaults.removePersistentDomain(forName: suite) }
        return defaults
    }

    func testDecodesFirstReleaseFoldersWithoutNewerKeys() throws {
        let json = """
        [{"id":"7B0B1E2A-3A4B-4C5D-8E6F-000000000001","bookmark":"","displayPath":"/Volumes/tank/raw","fstype":"smbfs"}]
        """
        let folders = try JSONDecoder().decode([IconFolder].self, from: Data(json.utf8))
        XCTAssertEqual(folders.count, 1)
        XCTAssertEqual(folders[0].kind, .stamp)
        XCTAssertFalse(folders[0].allowSidecars)
        XCTAssertEqual(folders[0].lastNote, "")
        XCTAssertEqual(folders[0].displayPath, "/Volumes/tank/raw")
    }

    func testRoundTripsThroughDefaults() throws {
        let defaults = makeDefaults()
        let folder = IconFolder(bookmark: Data([1, 2]), displayPath: "/a/b", fstype: "apfs", kind: .ignore, lastNote: "n")
        defaults.set(try JSONEncoder().encode([folder]), forKey: "iconFolders")
        let store = IconFolderStore(defaults: defaults)
        XCTAssertEqual(store.folders, [folder])
    }

    func testLegacyPathOnlyConsentRequiresANewOptIn() throws {
        let defaults = makeDefaults()
        let json = """
        [{"id":"7B0B1E2A-3A4B-4C5D-8E6F-000000000001","bookmark":"","displayPath":"/Volumes/share/raw","fstype":"smbfs","allowSidecars":true}]
        """
        defaults.set(Data(json.utf8), forKey: "iconFolders")
        XCTAssertFalse(IconFolderStore(defaults: defaults).folders[0].allowSidecars)
    }

    func testReaddingTheDisplayPathDoesNotTransferConsentToAReplacementFolder() throws {
        let parent = try makeTempDir("replacement-folder")
        let photos = parent.appendingPathComponent("photos", isDirectory: true)
        try FileManager.default.createDirectory(at: photos, withIntermediateDirectories: false)
        let defaults = makeDefaults()
        let store = IconFolderStore(defaults: defaults)
        let added = try store.add(url: photos)
        let identity = try FolderStorageIdentity.inspect(photos)
        store.setAllowSidecars(added, true)
        XCTAssertTrue(store.folders[0].allowSidecars, store.status)
        XCTAssertFalse(IconFolderStore(defaults: defaults).folders[0].allowSidecars)

        let renamed = parent.appendingPathComponent("renamed", isDirectory: true)
        try FileManager.default.moveItem(at: photos, to: renamed)
        try FileManager.default.createDirectory(at: photos, withIntermediateDirectories: false)
        XCTAssertTrue(identity.matches(renamed))
        XCTAssertFalse(identity.matches(photos))
        XCTAssertFalse(try store.add(url: photos).allowSidecars)
    }

    func testUnmountInvalidatesConsentEvenWhenTheScopeIdentityIsReused() throws {
        let root = try makeTempDir("remount")
        let identity = try FolderStorageIdentity.inspect(root)
        XCTAssertTrue(identity.matches(root))

        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.didUnmountNotification, object: nil)

        XCTAssertFalse(identity.matches(root))
    }

    func testMigratesLegacyDenylistIntoIgnoreFolders() {
        let defaults = makeDefaults()
        defaults.set("/Volumes/tank/raw/skip\n\n  /Users/eric/Pictures/old  \n", forKey: "iconDenylist")
        let store = IconFolderStore(defaults: defaults)
        XCTAssertEqual(store.folders.map(\.displayPath), ["/Volumes/tank/raw/skip", "/Users/eric/Pictures/old"])
        XCTAssertTrue(store.folders.allSatisfy { $0.kind == .ignore })
        XCTAssertEqual(store.denylist, ["/Volumes/tank/raw/skip", "/Users/eric/Pictures/old"])
        XCTAssertNil(defaults.string(forKey: "iconDenylist"), "legacy key removed after migration")
        XCTAssertNotNil(defaults.data(forKey: "iconFolders"), "migrated folders saved")
    }

    func testOrderedFoldersNestsIgnoresUnderTheirStampFolder() throws {
        let defaults = makeDefaults()
        let stampA = IconFolder(bookmark: Data(), displayPath: "/Volumes/tank/raw", fstype: "smbfs")
        let ignoreA = IconFolder(bookmark: Data(), displayPath: "/Volumes/tank/raw/2025", fstype: "", kind: .ignore)
        let stampB = IconFolder(bookmark: Data(), displayPath: "/Users/eric/Pictures", fstype: "apfs")
        let orphan = IconFolder(bookmark: Data(), displayPath: "/elsewhere", fstype: "", kind: .ignore)
        defaults.set(try JSONEncoder().encode([ignoreA, orphan, stampA, stampB]), forKey: "iconFolders")
        let store = IconFolderStore(defaults: defaults)

        XCTAssertEqual(store.orderedFolders.map(\.id), [stampA.id, ignoreA.id, stampB.id, orphan.id])
        XCTAssertTrue(store.isNestedIgnore(ignoreA))
        XCTAssertFalse(store.isNestedIgnore(orphan))
        XCTAssertFalse(store.isNestedIgnore(stampA))
    }

    func testSetKindToIgnoreClearsNoteAndRemovePersists() throws {
        let defaults = makeDefaults()
        let folder = IconFolder(bookmark: Data(), displayPath: "/a", fstype: "apfs", lastNote: "stamped 3.")
        defaults.set(try JSONEncoder().encode([folder]), forKey: "iconFolders")
        let store = IconFolderStore(defaults: defaults)

        store.setKind(folder, .ignore)
        XCTAssertEqual(store.folders[0].kind, .ignore)
        XCTAssertEqual(store.folders[0].lastNote, "")
        store.remove(folder)
        XCTAssertTrue(store.folders.isEmpty)
        XCTAssertTrue(IconFolderStore(defaults: defaults).folders.isEmpty)
    }

    func testHandleDropStagesFolderWithoutStartingWork() throws {
        let defaults = makeDefaults()
        let store = IconFolderStore(defaults: defaults)
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("fkql-drop-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }

        store.handleDrop([folder])

        XCTAssertEqual(store.folders.map(\.displayPath), [folder.path])
        XCTAssertFalse(store.busy)
        XCTAssertNil(store.progress)
        XCTAssertEqual(store.status, "Added 1 folder.")
        XCTAssertEqual(store.latestAddition, store.folders.first?.id)
    }

    func testAppliesOnAPFSWhenSelectedFolderCannotCreateFiles() async throws {
        let parent = try makeTempDir("local-no-create")
        let url = try writeRAF(in: parent)
        let facts = VolumeFacts.inspect(parent)
        try XCTSkipUnless(facts.disposition == .allow, "Requires a locally allowed volume")
        let store = IconFolderStore(defaults: makeDefaults())
        let folder = try store.add(url: parent)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: parent.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: parent.path) }

        await runStamp(store, folder)

        XCTAssertEqual(store.status, "stamped 1.")
        XCTAssertTrue(try IconStampPolicy.hasCustomIcon(at: url))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: parent.path), [url.lastPathComponent])
    }

    func testProbedFolderStillRequiresCreatePermissionWithConsent() async throws {
        let root = try makeTempDir("probe-no-create")
        let parent = root.appendingPathComponent("storage.fileprovider", isDirectory: true)
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: false)
        let url = try writeRAF(in: parent)
        let store = IconFolderStore(defaults: makeDefaults())
        let folder = try store.add(url: parent)
        store.setAllowSidecars(folder, true)
        XCTAssertTrue(store.folders[0].allowSidecars, store.status)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: parent.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: parent.path) }

        await runStamp(store, folder)

        XCTAssertTrue(store.status.contains("Could not verify thumbnail metadata"), store.status)
        XCTAssertNil(try IconStampPolicy.stampMarker(at: url))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: parent.path), [url.lastPathComponent])
    }

    func testStandaloneStorageTestRefusesFileProviderBeforeTesting() async throws {
        let root = try makeTempDir("denied-storage-test")
        let folderURL = root.appendingPathComponent("client.fileprovider", isDirectory: true)
        try FileManager.default.createDirectory(at: folderURL, withIntermediateDirectories: false)
        let store = IconFolderStore(defaults: makeDefaults())
        let folder = try store.add(url: folderURL)
        let finished = XCTestExpectation(description: "Denied storage test finished")
        let observation = store.$busy.dropFirst(2).sink { busy in
            if !busy { finished.fulfill() }
        }
        defer { observation.cancel() }

        store.testStorage(folder)
        let outcome = await XCTWaiter.fulfillment(of: [finished], timeout: 5)

        XCTAssertEqual(outcome, .completed)
        XCTAssertNil(store.storageResults[folder.id])
        XCTAssertTrue(store.latestResult?.error?.contains("File Provider") == true, store.status)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folderURL.path), [])
    }

    func testStorageTestPublishesItsOwnResultAndPreservesPhotos() async throws {
        let root = try makeTempDir("storage-result")
        let raf = try writeRAF(in: root)
        let store = IconFolderStore(defaults: makeDefaults())
        let folder = try store.add(url: root)
        let finished = XCTestExpectation(description: "Storage test finished")
        let observation = store.$busy.dropFirst(2).sink { busy in
            if !busy { finished.fulfill() }
        }
        defer { observation.cancel() }

        store.testStorage(folder)
        let outcome = await XCTWaiter.fulfillment(of: [finished], timeout: 5)

        XCTAssertEqual(outcome, .completed)
        XCTAssertNil(store.activeJob)
        XCTAssertEqual(store.latestResult?.job.operation, .testStorage)
        XCTAssertEqual(store.storageResults[folder.id], false, store.status)
        XCTAssertNil(store.folderResults[folder.id])
        XCTAssertNil(try IconStampPolicy.stampMarker(at: raf))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path), [raf.lastPathComponent])
    }

    private func runStamp(_ store: IconFolderStore, _ folder: IconFolder) async {
        let finished = XCTestExpectation(description: "Apply thumbnails finished")
        let observation = store.$busy.dropFirst(2).sink { busy in
            if !busy { finished.fulfill() }
        }
        defer { observation.cancel() }
        store.stamp(folder)
        let outcome = await XCTWaiter.fulfillment(of: [finished], timeout: 5)
        XCTAssertEqual(outcome, .completed)
        XCTAssertEqual(store.folderResults[folder.id]?.job.operation, .add)
        XCTAssertEqual(store.latestResult?.id, store.folderResults[folder.id]?.id)
    }

    func testResolvedExclusionFollowsRenamedChildAndParent() async throws {
        for renameParent in [false, true] {
            let container = try makeTempDir("excluded-rename")
            let root = container.appendingPathComponent("photos", isDirectory: true)
            let excluded = root.appendingPathComponent("private", isDirectory: true)
            try FileManager.default.createDirectory(at: excluded, withIntermediateDirectories: true)
            _ = try writeRAF(in: root, name: "allowed.RAF")
            _ = try writeRAF(in: excluded, name: "excluded.RAF")
            let store = IconFolderStore(defaults: makeDefaults())
            try store.add(url: excluded, kind: .ignore)

            let movedRoot: URL
            let movedExcluded: URL
            if renameParent {
                movedRoot = container.appendingPathComponent("renamed-photos", isDirectory: true)
                try FileManager.default.moveItem(at: root, to: movedRoot)
                movedExcluded = movedRoot.appendingPathComponent("private", isDirectory: true)
            } else {
                movedRoot = root
                movedExcluded = root.appendingPathComponent("renamed-private", isDirectory: true)
                try FileManager.default.moveItem(at: excluded, to: movedExcluded)
            }

            let found = try await store.withResolvedDenylist { denylist in
                XCTAssertEqual(denylist, [movedExcluded.path])
                return IconStamper.rafFiles(in: movedRoot, denylist: denylist)
            }
            XCTAssertEqual(found.map(\.lastPathComponent), ["allowed.RAF"])
            XCTAssertEqual(store.folders[0].displayPath, movedExcluded.path)
        }
    }

    func testUnavailableExclusionStopsWorkAndReleasesEarlierScopes() async throws {
        let root = try makeTempDir("excluded-unavailable")
        let defaults = makeDefaults()
        let access = AccessRecord()
        let store = IconFolderStore(defaults: defaults, bookmarkAccess: access.io)
        try store.add(url: root, kind: .ignore)
        var saved = store.folders
        saved.append(IconFolder(bookmark: Data([0]), displayPath: "/missing", fstype: "", kind: .ignore))
        defaults.set(try JSONEncoder().encode(saved), forKey: "iconFolders")
        let reloaded = IconFolderStore(defaults: defaults, bookmarkAccess: access.io)
        var worked = false

        do {
            try await reloaded.withResolvedDenylist { _ in worked = true }
            XCTFail("unavailable exclusion must stop the job")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("excluded folder /missing"))
        }
        XCTAssertFalse(worked)
        XCTAssertEqual(access.started, [root.path])
        XCTAssertEqual(access.stopped, [root.path])
    }

    func testSecurityScopeFailureForExclusionStopsWork() async throws {
        let root = try makeTempDir("excluded-access")
        let store = IconFolderStore(
            defaults: makeDefaults(),
            bookmarkAccess: FolderBookmarkAccess(start: { _ in false }, stop: { _ in XCTFail("no scope to stop") })
        )
        try store.add(url: root, kind: .ignore)
        var worked = false
        do {
            try await store.withResolvedDenylist { _ in worked = true }
            XCTFail("denied exclusion must stop the job")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("excluded folder"))
        }
        XCTAssertFalse(worked)
    }

    func testDeletedExcludedFolderStopsWork() async throws {
        let root = try makeTempDir("excluded-deleted")
        let excluded = root.appendingPathComponent("private", isDirectory: true)
        try FileManager.default.createDirectory(at: excluded, withIntermediateDirectories: true)
        let store = IconFolderStore(defaults: makeDefaults())
        try store.add(url: excluded, kind: .ignore)
        try FileManager.default.removeItem(at: excluded)
        var worked = false
        do {
            try await store.withResolvedDenylist { _ in worked = true }
            XCTFail("missing exclusion must stop the job")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("excluded folder"))
        }
        XCTAssertFalse(worked)
    }

    func testExclusionScopesAreHeldThroughWorkAndReleasedOnFailure() async throws {
        let root = try makeTempDir("excluded-scopes")
        let access = AccessRecord()
        let store = IconFolderStore(defaults: makeDefaults(), bookmarkAccess: access.io)
        try store.add(url: root, kind: .ignore)
        let failure = NSError(domain: "test-work", code: 1)
        do {
            try await store.withResolvedDenylist { _ in
                XCTAssertEqual(access.started, [root.path])
                XCTAssertTrue(access.stopped.isEmpty)
                throw failure
            } as Void
            XCTFail("work failure must propagate")
        } catch {
            XCTAssertEqual(error as NSError, failure)
        }
        XCTAssertEqual(access.stopped, [root.path])
    }
}

private final class AccessRecord: @unchecked Sendable {
    private let lock = NSLock()
    private var starts: [String] = []
    private var stops: [String] = []

    var io: FolderBookmarkAccess {
        FolderBookmarkAccess(start: { url in
            self.lock.lock()
            defer { self.lock.unlock() }
            self.starts.append(url.path)
            return true
        }, stop: { url in
            self.lock.lock()
            defer { self.lock.unlock() }
            self.stops.append(url.path)
        })
    }

    var started: [String] {
        lock.lock()
        defer { lock.unlock() }
        return starts
    }

    var stopped: [String] {
        lock.lock()
        defer { lock.unlock() }
        return stops
    }
}
