import AppKit
import SwiftUI

struct FinderHome: View {
    let confirmed: Bool
    let showHelp: () -> Void
    let confirmFinder: () -> Void
    let chooseRAF: () -> Void
    let showFolders: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 12) {
                QuickLookIllustration()
                    .padding(.bottom, 9)
                FirstLightHeading(confirmed ? "You can quit FujikageQL." : "Select a RAF in Finder and press Space.")
                Text(confirmed
                    ? "Finder handles Quick Look from here. Open FujikageQL again to test a file or manage Finder icons."
                    : "See the camera’s own JPEG with your film simulation, even for compressed RAFs.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: 370)
                HStack(spacing: 10) {
                    Button(confirmed ? "Finder Help…" : "No Preview?", action: showHelp)
                    Button(confirmed ? "Quit" : "I Saw It in Finder") {
                        if confirmed {
                            NSApp.terminate(nil)
                        } else {
                            confirmFinder()
                        }
                    }
                    .buttonStyle(FirstLightPrimaryButton())
                }
                .controlSize(.large)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 24)
            .padding(.top, 13)
            .padding(.bottom, 25)
            .background {
                RadialGradient(
                    colors: [Color.accentColor.opacity(0.085), .clear],
                    center: .topLeading,
                    startRadius: 18,
                    endRadius: 375
                )
            }
            Divider()
            VStack(spacing: 0) {
                FirstLightRow(icon: "photo", title: "Open a RAF…",
                              subtitle: "Test its embedded JPEG in the app.", action: chooseRAF)
                Divider()
                FirstLightRow(icon: "square.grid.2x2", title: "Finder Icons",
                              subtitle: "Add custom icons if the Finder grid stays blank.", action: showFolders)
            }
            .padding(.horizontal, 24)
            .background(FirstLight.surface)
        }
    }
}

private struct QuickLookIllustration: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var replay = false

    var body: some View {
        HStack(spacing: 19) {
            VStack(spacing: 7) {
                Image(systemName: "doc.fill")
                    .font(.system(size: 64, weight: .light))
                    .foregroundStyle(.secondary.opacity(0.28))
                    .overlay {
                        VStack(spacing: 2) {
                            Image(systemName: "photo")
                            Text("RAF").font(.system(size: 9, weight: .bold))
                        }
                        .font(.title3)
                        .foregroundStyle(.secondary)
                        .padding(.top, 8)
                    }
                Text("DSCF0218.RAF")
                    .font(.system(size: 10, weight: .medium))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .foregroundStyle(.white)
                    .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 4))
            }
            .accessibilityHidden(true)

            Button("Space") {
                replay.toggle()
            }
            .controlSize(.large)
            .accessibilityLabel("Play the Quick Look illustration")
            .help("Replay the Quick Look illustration")

            Image(systemName: "arrow.right")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            VStack(spacing: 0) {
                Text("DSCF0218.RAF")
                    .font(.system(size: 10, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .frame(height: 21)
                    .background(FirstLight.surface)
                Image("FirstLightSample")
                    .resizable()
                    .scaledToFit()
            }
            .frame(width: 216)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .shadow(color: .black.opacity(0.21), radius: 7, y: 3)
            .modifier(PreviewReplay(replay: replay, reduceMotion: reduceMotion))
            .accessibilityLabel("Example Quick Look window showing a photograph of Mount Fuji")
        }
    }
}

private struct PreviewReplay: ViewModifier {
    let replay: Bool
    let reduceMotion: Bool

    func body(content: Content) -> some View {
        if reduceMotion {
            content
        } else {
            content.phaseAnimator([false, true, false], trigger: replay) { view, hidden in
                view.opacity(hidden ? 0.10 : 1).scaleEffect(hidden ? 0.92 : 1)
            } animation: { _ in .easeInOut(duration: 0.15) }
        }
    }
}

struct FinderHelp: View {
    let chooseRAF: () -> Void
    let showFolders: () -> Void
    let confirmFinder: () -> Void

    var body: some View {
        FirstLightSection {
            FirstLightHeading("No preview when you press Space?")
            Text("macOS chooses which Quick Look extension Finder uses.")
                .foregroundStyle(.secondary)
            FirstLightPanel {
                step("Check Quick Look in System Settings.",
                     "In General → Login Items & Extensions, look for Quick Look and turn on FujikageQL. On some macOS versions, search Settings for Extensions.") {
                    Button("Open System Settings") {
                        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.systempreferences") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                }
                Divider()
                step("Try the RAF in Finder again.",
                     "Close the preview, reselect the file, then press Space.") { EmptyView() }
                Divider()
                step("Still blank? Check the file here.",
                     "An in-app preview checks whether the RAF has a readable embedded JPEG.") {
                    Button("Open a RAF…", action: chooseRAF)
                }
            }
            HStack {
                Button("Only the Icons Are Blank", action: showFolders).buttonStyle(.link)
                Spacer()
                Button("I Saw It in Finder", action: confirmFinder)
                    .buttonStyle(FirstLightPrimaryButton())
            }
        }
    }

    private func step<Actions: View>(_ title: String, _ text: String, @ViewBuilder actions: () -> Actions) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).fontWeight(.semibold)
            Text(text).foregroundStyle(.secondary)
            actions()
        }
        .padding(.vertical, 11)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct RAFPreview {
    let url: URL
    let image: NSImage
    let summary: String
}

struct RAFPreviewScreen: View {
    let preview: RAFPreview
    let openAnother: () -> Void
    let hasQueuedRAFs: Bool
    let retry: () -> Void

    var body: some View {
        FirstLightSection {
            Image(nsImage: preview.image)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: .infinity, maxHeight: 345)
                .accessibilityLabel("Embedded preview of \(preview.url.lastPathComponent)")
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Embedded JPEG").fontWeight(.semibold)
                    Text(preview.summary).foregroundStyle(.secondary)
                }
                Spacer()
                Button(hasQueuedRAFs ? "Open Next RAF" : "Open Another…", action: openAnother)
                Button("Retry This RAF in Finder", action: retry)
                    .buttonStyle(FirstLightPrimaryButton())
            }
        }
    }
}

struct FinderRetry: View {
    let url: URL
    let stillBlank: () -> Void
    let confirmFinder: () -> Void

    var body: some View {
        FirstLightSection {
            FirstLightHeading("Try \(url.lastPathComponent) in Finder")
            Text("The embedded JPEG opened here. Select the same RAF in Finder and press Space.")
                .foregroundStyle(.secondary)
            Button("Show This RAF in Finder") {
                NSWorkspace.shared.activateFileViewerSelecting([url])
            }
            HStack {
                Button("Still Blank in Finder", action: stillBlank)
                Spacer()
                Button("I Saw It in Finder", action: confirmFinder)
                    .buttonStyle(FirstLightPrimaryButton())
            }
        }
    }
}
