# Preparing releases

For a local build, follow [Building and testing](building.md). For distribution, archive once and export a notarized ZIP for GitHub or a signed package for the Mac App Store.

## Prepare the archive

1. Check the version, build number, signing settings, and copyright in `project.yml`. Confirm the build number is available in App Store Connect if you plan to upload there.
2. Install the signing identities and private keys in Keychain. The release helper uses the configured team by default. To override it, pass `TEAM=YOUR_TEAM_ID` to Make and `--team YOUR_TEAM_ID` before each Python subcommand.
3. Run the [app tests](building.md#build-and-test) and the following commands from the repository root with Xcode, XcodeGen, and Python 3 installed.

```sh
make release-script-test
make release-archive
python3 scripts/release/release.py verify --channel archive build/release/FujikageQL.xcarchive
```

The archive uses Apple Development signing. The verifier checks the app and both extensions for matching versions, signatures, team, sandbox permissions, and Intel and Apple silicon binaries. Distribute only the exported artifacts below.

Use fresh output paths for each build. For an existing archive path, choose another with `python3 scripts/release/release.py archive --archive PATH` and use that path in subsequent commands.

## GitHub download

Use a **Developer ID Application** certificate. Export locally and verify the hardened runtime and signatures.

```sh
python3 scripts/release/release.py preflight --channel direct
python3 scripts/release/release.py export --channel direct \
  --archive build/release/FujikageQL.xcarchive \
  --output build/release/direct
```

When ready to submit to Apple, use an existing `notarytool` Keychain profile. Replace the profile name and adjust the ZIP filename to match the version and build.

```sh
python3 scripts/release/release.py notarize build/release/direct/FujikageQL.app \
  --keychain-profile EXISTING_PROFILE_NAME \
  --output build/release/FujikageQL-1.0-4-macOS.zip
```

The helper waits for acceptance, staples the ticket, packages the app, and checks a fresh extraction with `codesign`, `stapler`, and Gatekeeper. It writes a SHA-256 checksum beside the final ZIP.

You can also submit the archive through Xcode’s **Developer ID** distribution flow. After Apple accepts it, export the notarized app and verify it before packaging.

```sh
xcodebuild -exportNotarizedApp -archivePath build/release/FujikageQL.xcarchive \
  -exportPath build/release/notarized
app=build/release/notarized/FujikageQL.app
python3 scripts/release/release.py verify --channel direct "$app"
xcrun stapler validate "$app"
spctl --assess --type execute --verbose "$app"
```

For the Xcode route, create a ZIP of the exported app with `ditto -c -k --sequesterRsrc --keepParent`, generate its checksum with `shasum -a 256`, and repeat the checks on a fresh extraction.

### Publish

- Tag the verified source revision. Attach the final ZIP and its `.sha256` file to the [GitHub release](https://github.com/epsalmond/fujikage-quicklook/releases).
- Download both files and check the ZIP with `shasum -a 256 -c FILENAME.zip.sha256` from the download directory.
- On a separate Mac, follow the [installation instructions](../README.md#install), preview a compressed RAF, and test adding and removing icons on disposable copies.

## Mac App Store

Use **Apple Distribution** and **Mac Installer Distribution** identities.

```sh
python3 scripts/release/release.py preflight --channel store
python3 scripts/release/release.py export --channel store \
  --archive build/release/FujikageQL.xcarchive \
  --output build/release/store
```

The helper checks the installer signature and the app inside the package, then writes a checksum. Upload the verified package separately through App Store Connect. See [App Store listing and review instructions](app-store.md).

### Signing details

- The helper supports native Mac App Store exports. TestFlight requires a separate process. For restricted entitlements, pass `--profile BUNDLE_ID=PROFILE_NAME_OR_UUID` for each affected target. The verifier checks embedded profiles for team, bundle ID, entitlements, distribution type, and expiry. See [Apple’s provisioning profile guide](https://developer.apple.com/documentation/technotes/tn3125-inside-code-signing-provisioning-profiles).
- The installer certificate may appear as `3rd Party Mac Developer Installer`. The helper resolves the identity by its SHA-1 selector and checks the certificate and team even when `pkgutil` prints `(Development)`. See [Apple’s packaging guide](https://developer.apple.com/documentation/xcode/packaging-mac-software-for-distribution).
