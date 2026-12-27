# Building FujikageQL

For everyday use, [install the signed download](../README.md#install). The commands below build a local copy on Apple silicon. The published app also supports Intel Macs.

## Build and test

Install Xcode with Swift 6 support, open it once, and install [XcodeGen](https://github.com/yonaskolb/XcodeGen). Run the following commands from the repository root.

```sh
brew install xcodegen
make debug SIGNING='DEVELOPMENT_TEAM= CODE_SIGN_IDENTITY=-'
make test SIGNING='DEVELOPMENT_TEAM= CODE_SIGN_IDENTITY=-'
```

These commands use ad hoc signing. They don’t require a development team. The debug app is at `build/Build/Products/Debug/FujikageQL.app`.

The real-camera test skips unless you supply a readable RAF. To include it, substitute the path to a local file.

```sh
FUJIKAGE_TEST_RAF="/path/to/photo.RAF" make test SIGNING='DEVELOPMENT_TEAM= CODE_SIGN_IDENTITY=-'
```

## Install a development build

Use an Apple Development identity configured in Xcode. Replace `YOUR_TEAM_ID` with your own team ID. If you need different bundle identifiers, edit the app and extension identifiers in `project.yml` and match the two `pluginkit` identifiers in the Makefile. The Makefile regenerates the Xcode project from `project.yml` before building.

```sh
make install TEAM=YOUR_TEAM_ID
```

This replaces `~/Applications/FujikageQL.app`, registers and enables both Quick Look extensions, and opens the app. [Try a RAF in Finder](support.md#preview-a-raf) to check the installation.

## Source layout

- [RAFJPEG](../Sources/RAFJPEG) reads the 92-byte RAF header and fetches the embedded JPEG.
- [Preview](../Sources/Preview) and [Thumbnail](../Sources/Thumbnail) provide the Quick Look extensions.
- [Host](../Sources/Host) contains the Mac app and custom icon workflow.
- [Tests](../Tests) cover extraction, thumbnail drawing, and Finder metadata handling.

For signed downloads and App Store packages, see [Preparing releases](releasing.md).
