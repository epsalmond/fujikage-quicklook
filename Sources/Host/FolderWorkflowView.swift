import AppKit
import Combine
import SwiftUI

struct FinderFolders: View {
    @EnvironmentObject private var store: IconFolderStore
    let dropping: Bool
    let review: (IconFolder) -> Void

    var body: some View {
        FirstLightSection {
            FirstLightHeading("Blank icons in Finder?")
            Text("Thumbnails and Space previews work separately. Add custom icons to RAFs in a folder and its subfolders.")
                .foregroundStyle(.secondary)

            if store.folders.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "folder.fill")
                        .font(.system(size: 43))
                        .foregroundStyle(Color.accentColor)
                        .accessibilityHidden(true)
                    Text("Drop a folder here").font(.headline)
                    Text("You’ll review it before anything changes.")
                        .foregroundStyle(.secondary)
                    Button("Choose Folder…") { store.addFolder() }
                        .buttonStyle(FirstLightPrimaryButton())
                        .disabled(store.busy)
                }
                .frame(maxWidth: .infinity)
                .padding(24)
                .background(FirstLight.surface, in: RoundedRectangle(cornerRadius: 10))
                .overlay {
                    RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(
                            dropping ? Color.accentColor : Color(nsColor: .separatorColor),
                            style: StrokeStyle(lineWidth: 1, dash: [5, 4])
                        )
                        .allowsHitTesting(false)
                }
            } else {
                HStack {
                    Text("Saved Folders").font(.headline)
                    Spacer()
                    Button("Add Folder…") { store.addFolder() }
                        .disabled(store.busy)
                }
                FirstLightPanel {
                    ForEach(store.orderedFolders) { folder in
                        if folder.id != store.orderedFolders.first?.id { Divider() }
                        FirstLightRow(
                            icon: folder.kind == .ignore ? "folder.badge.minus" : "folder",
                            title: folder.name,
                            subtitle: folder.kind == .ignore ? "Excluded · \(folder.displayPath)" : folder.displayPath
                        ) { review(folder) }
                        .disabled(store.busy)
                        .padding(.leading, store.isNestedIgnore(folder) ? 16 : 0)
                    }
                }
            }
            Menu("Exclusions") {
                Button("Add Excluded Folder…") { store.addFolder(kind: .ignore) }
            }
            .fixedSize()
            .disabled(store.busy)
            if !store.status.isEmpty {
                Text(store.status).foregroundStyle(.secondary).textSelection(.enabled)
            }
        }
    }
}

struct FolderReview: View {
    private enum Confirmation: String, Identifiable {
        case add, remove, test, forget, retry
        var id: Self { self }
    }

    @EnvironmentObject private var store: IconFolderStore
    let folder: IconFolder
    let forgetFinished: () -> Void
    let showResult: (FolderResult) -> Void

    @State private var facts: VolumeFacts?
    @State private var accessError: String?
    @State private var confirmation: Confirmation?
    @State private var showExclusions = false

    private var canWrite: Bool { facts?.mount?.isReadOnly == false }

    private var needsConsent: Bool {
        guard let facts, canWrite else { return false }
        if case .deny = facts.disposition { return true }
        return store.storageResults[folder.id] == true
    }

    private var canAdd: Bool {
        guard canWrite, !needsConsent || folder.allowSidecars else { return false }
        return facts?.disposition != .probeRequired || store.storageResults[folder.id] != nil
    }

    private var canTest: Bool {
        guard let facts, canWrite else { return false }
        return facts.disposition == .probeRequired
    }

    private var latestFolderResult: FolderResult? { store.folderResults[folder.id] }

    var body: some View {
        FirstLightSection {
            heading
            if let accessError {
                notice("Folder unavailable", detail: accessError) {
                    HStack {
                        Button("Try Again") { refresh(allowMounting: true) }
                        Button("Reauthorize…", action: reauthorize)
                    }
                }
            } else if folder.kind == .ignore {
                notice("Excluded folder", detail: "Thumbnail operations skip this folder and its contents.") {
                    Button("Include This Folder") {
                        store.setKind(folder, .stamp)
                        refresh()
                    }
                }
            } else {
                policy
                scope
                actions
            }
            if !store.status.isEmpty, store.status != folder.lastNote {
                Text(store.status).foregroundStyle(.secondary)
                    .font(.callout)
                    .textSelection(.enabled)
            }
        }
        .onAppear { refresh() }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didMountNotification)
            .merge(with: NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didUnmountNotification))
            .receive(on: RunLoop.main)) { _ in refresh() }
        .sheet(isPresented: $showExclusions) { exclusions }
        .alert(confirmationTitle(confirmation), isPresented: Binding(
            get: { confirmation != nil },
            set: { if !$0 { confirmation = nil } }
        ), presenting: confirmation) { choice in
            Button(confirmationButton(choice), role: choice == .remove || choice == .forget ? .destructive : nil) {
                perform(choice)
            }
            Button("Cancel", role: .cancel) {}
        } message: { choice in
            Text(confirmationDetails(choice))
        }
    }

    private var heading: some View {
        HStack(spacing: 12) {
            Image(systemName: folder.kind == .ignore ? "folder.badge.minus" : "folder.fill")
                .font(.system(size: 37))
                .foregroundStyle(Color.accentColor)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                FirstLightHeading(folder.name)
                Text(folder.displayPath)
                    .textSelection(.enabled)
                    .foregroundStyle(.secondary)
                if let facts {
                    Text(facts.summary).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Menu {
                Button("Show in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: folder.displayPath)])
                }
                if folder.kind == .stamp {
                    Button("Exclude This Folder") { store.setKind(folder, .ignore) }
                }
                if accessError != nil {
                    Button("Reauthorize…", action: reauthorize)
                }
                Divider()
                Button("Forget Folder…", role: .destructive) { confirmation = .forget }
            } label: {
                Image(systemName: "ellipsis.circle").font(.system(size: 20))
            }
            .accessibilityLabel("Manage Folder")
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
        }
    }

    @ViewBuilder private var policy: some View {
        if let facts {
            if facts.mount?.isReadOnly == true {
                notice("This volume is read-only.", detail: "Choose a writable folder to add or remove icons.") { EmptyView() }
            } else if facts.mount == nil {
                notice("Storage unavailable", detail: "Reconnect the volume and try again.") {
                    Button("Try Again") { refresh(allowMounting: true) }
                }
            } else if needsConsent || canTest {
                notice(storageTitle(facts), detail: storageDetail(facts)) {
                    if canTest {
                        Button("Review Test…") { confirmation = .test }
                    }
                    if needsConsent || folder.allowSidecars {
                        Toggle(
                            consentLabel(facts),
                            isOn: Binding(
                                get: { folder.allowSidecars },
                                set: { store.setAllowSidecars(folder, $0) }
                            )
                        )
                        Text(consentDescription(facts))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private var scope: some View {
        FirstLightPanel {
            pair("Include Subfolders", value: "Always")
            Divider()
            HStack {
                Text("Excluded Subfolders")
                Spacer()
                let count = store.exclusions(in: folder).count
                Button(count == 0 ? "Choose…" : "\(count) Excluded…") {
                    showExclusions = true
                }
                .buttonStyle(.link)
            }
            .padding(.vertical, 10)
            Divider()
            pair("Adding Icons", value: canAdd ? "Ready to Scan" : "Disabled")
        }
    }

    private var actions: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                Button("Remove Icons…") { confirmation = .remove }
                    .disabled(!canWrite || store.busy)
                Spacer()
                if let report = latestFolderResult?.report,
                   latestFolderResult?.job.operation == .add,
                   !report.cancelled, report.remaining == 0, !report.retryablePaths.isEmpty {
                    Button("Retry Failed Files…") { confirmation = .retry }
                        .disabled(!canAdd || store.busy)
                }
                Button("Add Icons…") { confirmation = .add }
                    .buttonStyle(FirstLightPrimaryButton())
                    .disabled(!canAdd || store.busy)
            }
            if let result = latestFolderResult {
                Button("View Last Result") { showResult(result) }.buttonStyle(.link)
            } else if !folder.lastNote.isEmpty, folder.lastNote != facts?.summary {
                Text(folder.lastNote).font(.callout).foregroundStyle(.secondary)
            }
        }
    }

    private var exclusions: some View {
        FirstLightSection {
            FirstLightHeading("Excluded Subfolders")
            Text("Thumbnail operations skip these folders and everything inside them.")
                .foregroundStyle(.secondary)
            if store.exclusions(in: folder).isEmpty {
                Text("No subfolders excluded.").foregroundStyle(.secondary)
            } else {
                ScrollView {
                    FirstLightPanel {
                        ForEach(store.exclusions(in: folder)) { item in
                            HStack {
                                Text(item.displayPath).textSelection(.enabled)
                                Spacer()
                                Menu {
                                    Button("Reauthorize…") { store.reauthorize(item) }
                                    Button("Stop Excluding", role: .destructive) { store.remove(item) }
                                } label: {
                                    Image(systemName: "ellipsis.circle")
                                }
                                .accessibilityLabel("Manage Exclusion")
                                .menuStyle(.borderlessButton)
                                .menuIndicator(.hidden)
                            }
                            .padding(.vertical, 8)
                        }
                    }
                }
                .frame(maxHeight: 220)
            }
            if !store.status.isEmpty {
                Text(store.status).foregroundStyle(.secondary)
            }
            HStack {
                Button("Add Excluded Subfolder…") { store.addFolder(kind: .ignore, under: folder) }
                Spacer()
                Button("Done") { showExclusions = false }.keyboardShortcut(.defaultAction)
            }
        }
        .frame(width: 490)
    }

    private func pair(_ title: String, value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).foregroundStyle(.secondary)
        }
        .padding(.vertical, 10)
    }

    private func notice<Actions: View>(
        _ title: String, detail: String, @ViewBuilder actions: () -> Actions
    ) -> some View {
        FirstLightPanel {
            HStack(alignment: .top, spacing: 9) {
                Image(systemName: "info.circle")
                    .foregroundStyle(Color.accentColor)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 7) {
                    Text(title).fontWeight(.semibold)
                    Text(detail).foregroundStyle(.secondary)
                    actions()
                }
            }
            .padding(.vertical, 11)
        }
    }

    private func refresh(allowMounting: Bool = false) {
        do {
            facts = try store.facts(for: folder, allowMounting: allowMounting)
            accessError = nil
        } catch {
            facts = nil
            accessError = error.localizedDescription
        }
    }

    private func reauthorize() {
        store.reauthorize(folder)
        if let refreshed = store.folders.first(where: { $0.id == folder.id }) {
            do {
                facts = try store.facts(for: refreshed)
                accessError = nil
            } catch {
                facts = nil
                accessError = error.localizedDescription
            }
        }
    }

    private func storageTitle(_ facts: VolumeFacts) -> String {
        if facts.kind == .nfs { return "Try Finder first." }
        if facts.kind == .fileProvider { return "This is a cloud folder." }
        if needsConsent { return "Companion files may appear." }
        if store.storageResults[folder.id] == false { return "Storage test complete." }
        return "Test this storage before adding icons."
    }

    private func storageDetail(_ facts: VolumeFacts) -> String {
        if facts.kind == .nfs { return "Finder may show thumbnails on NFS without custom icons." }
        if facts.kind == .fileProvider { return "Adding icons can download files or sync metadata across devices." }
        if needsConsent { return "This folder may store Finder metadata in a ._ file beside each RAF." }
        if store.storageResults[folder.id] == false { return "The test files were removed. Adding icons will test the storage again." }
        return "FujikageQL checks how this volume handles Finder metadata before adding icons."
    }

    private func consentLabel(_ facts: VolumeFacts) -> String {
        switch facts.kind {
        case .nfs: "Allow custom icons here"
        case .fileProvider: "Allow downloads and metadata sync"
        default: "Allow ._ companion files"
        }
    }

    private func consentDescription(_ facts: VolumeFacts) -> String {
        let scope = "Applies to this folder on the current mount for this session."
        return facts.kind == .nfs || facts.kind == .fileProvider
            ? "Also allows ._ companion files. \(scope)" : scope
    }

    private func confirmationTitle(_ choice: Confirmation?) -> String {
        guard let choice else { return "" }
        switch choice {
        case .add: return "Add icons in \(folder.name)?"
        case .remove: return "Remove icons from \(folder.name)?"
        case .test: return "Test metadata in \(folder.name)?"
        case .forget: return "Forget \(folder.name)?"
        case .retry: return "Retry failed files in \(folder.name)?"
        }
    }

    private func confirmationButton(_ choice: Confirmation) -> String {
        switch choice {
        case .add: "Add Icons"
        case .remove: "Remove Icons"
        case .test: "Run Test"
        case .forget: "Forget Folder"
        case .retry: "Retry Failed Files"
        }
    }

    private func confirmationDetails(_ choice: Confirmation) -> String {
        switch choice {
        case .add, .retry:
            let action = choice == .add ? "Scan this folder and its included subfolders."
                : "Retry eligible failed files still inside this folder’s current scope."
            let risks = folder.allowSidecars ? " This folder allows ._ companion files." : ""
            let cloud = facts?.kind == .fileProvider ? " Adding icons can download files or sync metadata." : ""
            return "\(folder.displayPath)\n\n\(action) Existing custom icons are skipped. Image data stays untouched.\(cloud)\(risks)"
        case .remove:
            return "\(folder.displayPath)\n\nRemove verified FujikageQL icons from this folder and its included subfolders. Removal can update ._ companion files while preserving unrelated metadata."
        case .test:
            return "FujikageQL will create a temporary file, test the icon metadata, then verify cleanup. The test may create a temporary ._ companion file. Your RAFs stay untouched."
        case .forget:
            return "Saved access will be removed. Exclusions and existing Finder icons stay in place."
        }
    }

    private func perform(_ choice: Confirmation) {
        store.clearStatus()
        switch choice {
        case .add: store.stamp(folder)
        case .remove: store.clear(folder)
        case .test: store.testStorage(folder)
        case .forget:
            store.remove(folder)
            forgetFinished()
        case .retry:
            if let paths = latestFolderResult?.report?.retryablePaths, !paths.isEmpty {
                store.stamp(folder, retrying: paths)
            }
        }
    }
}

struct FolderProgressScreen: View {
    @EnvironmentObject private var store: IconFolderStore
    let folder: IconFolder
    let operation: FolderOperation
    let hasQueuedFinderItems: Bool

    var body: some View {
        FirstLightSection {
            FirstLightHeading(store.stopping ? "Stopping…" : title)
            Text(folder.displayPath).foregroundStyle(.secondary)
            if let progress = store.progress, !progress.listing {
                ProgressView(value: Double(progress.current), total: Double(progress.total))
                    .accessibilityLabel(title)
                HStack {
                    Text(progress.filename).lineLimit(1).truncationMode(.middle)
                    Spacer()
                    Text("\(progress.current) of \(progress.total)").monospacedDigit()
                }
                .foregroundStyle(.secondary)
            } else {
                ProgressView(operation == .testStorage ? "Checking Finder metadata…" : "Preparing the folder…")
            }
            if hasQueuedFinderItems {
                Text("Finder items are waiting to open.")
                    .foregroundStyle(.secondary)
            }
            HStack {
                Text(store.stopping ? "Waiting for the operation to finish." : "Completed changes will be kept if you stop.")
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Stop") { store.stop() }.disabled(store.stopping)
            }
        }
    }

    private var title: String {
        switch operation {
        case .add: "Adding icons"
        case .remove: "Removing icons"
        case .testStorage: "Testing storage"
        }
    }
}

struct FolderResultScreen: View {
    let result: FolderResult
    let folder: IconFolder?
    let done: () -> Void

    var body: some View {
        FirstLightSection {
            FirstLightHeading(title)
            if let folder {
                Text(folder.displayPath).foregroundStyle(.secondary).textSelection(.enabled)
            }
            if let error = result.error {
                Text(error).textSelection(.enabled)
            } else if let report = result.report {
                if result.job.operation == .testStorage {
                    Text(report.cancelled ? "The test stopped." : report.message)
                } else {
                    if report.total > 0 {
                        ProgressView(value: Double(report.checked), total: Double(report.total))
                            .accessibilityLabel("RAFs checked")
                            .accessibilityValue("\(report.checked) of \(report.total)")
                    }
                    HStack(spacing: 0) {
                        metric(result.job.operation == .add ? "Added" : "Removed",
                               value: result.job.operation == .add ? report.stamped : report.cleared)
                        Divider()
                        metric("Skipped", value: report.skippedCount)
                        Divider()
                        metric("Failed", value: report.failed)
                        Divider()
                        metric("Remaining", value: report.remaining)
                    }
                    .frame(height: 59)
                    .background(FirstLight.surface, in: RoundedRectangle(cornerRadius: 9))
                    ForEach(report.notes.prefix(report.priorityNoteCount).indices, id: \.self) { index in
                        Text(report.notes[index])
                            .foregroundStyle(.primary)
                            .textSelection(.enabled)
                    }
                    let details = Array(report.notes.dropFirst(report.priorityNoteCount))
                    if !details.isEmpty {
                        DisclosureGroup("Skipped Files and Errors") {
                            VStack(alignment: .leading, spacing: 7) {
                                ForEach(details.indices, id: \.self) { index in
                                    Text(details[index])
                                        .foregroundStyle(.secondary)
                                        .textSelection(.enabled)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, 6)
                        }
                    }
                    if report.remaining > 0 {
                        Text("Completed changes were kept. Remaining RAFs were untouched.")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            HStack {
                Spacer()
                Button("Done", action: done)
                    .buttonStyle(FirstLightPrimaryButton())
                    .keyboardShortcut(.defaultAction)
            }
        }
    }

    private var title: String {
        guard let report = result.report else { return "Couldn’t complete the operation" }
        if report.cancelled { return result.job.operation == .testStorage ? "Test stopped" : "Stopped after \(report.checked) RAFs" }
        if result.job.operation == .testStorage { return "Storage test complete" }
        if report.remaining > 0 { return "Stopped with errors" }
        return report.failed > 0 ? "Finished with errors" : "Finished"
    }

    private func metric(_ title: String, value: Int) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(value.formatted()).font(.title3.weight(.semibold)).monospacedDigit()
            Text(title).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, 11)
        .accessibilityElement(children: .combine)
    }
}

private extension IconFolder {
    var name: String { URL(fileURLWithPath: displayPath).lastPathComponent }
}
