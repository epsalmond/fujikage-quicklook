# FujikageQL

Select a Fujifilm `.RAF` file in Finder and press **Space**. FujikageQL shows the JPEG embedded in the file, even for compressed RAFs. If Finder shows generic icons, you can add photo thumbnails to the RAFs in a folder you choose.

[Download for macOS](https://github.com/epsalmond/fujikage-quicklook/releases/latest) · [Website](https://fujikage.io/#quicklook) · [Support and usage](docs/support.md) · [Privacy](docs/privacy.md)

![Three RAF thumbnails in Finder beside a Quick Look preview of the selected tree photograph](docs/screenshots/finder-quick-look.png)

## Install

FujikageQL runs on Apple silicon and Intel Macs with macOS 14 or later.

Download the [latest macOS ZIP](https://github.com/epsalmond/fujikage-quicklook/releases/latest), unzip it in Finder, and drag **FujikageQL.app** into **Applications**. Open the app once, then follow the [preview instructions](docs/support.md#preview-a-raf) to enable its Quick Look extensions if needed. To update, quit FujikageQL and replace the installed app.

## Preview

FujikageQL is a native Mac app that hosts the Quick Look extensions. It runs independently of Fujikage for iPad.

For a preview, FujikageQL reads only the 92-byte header and the embedded JPEG. It leaves the RAW sensor data untouched.

Header layout matches exiftool `Image::ExifTool::FujiFilm::RAFHeader` in `FujiFilm.pm` and dcraw `parse_fuji`: magic `FUJIFILMCCD-RAW` at byte 0, JPEG offset `u32-BE` at `0x54`, length at `0x58`.

The preview extension claims Apple's `com.fuji.raw-image` and an exported `com.epsalmond.fujikage.raf` (conforms to `public.data`). It does not replace Apple's type.

A thumbnail extension ships in the same bundle and range-reads the same JPEG. QuickLookThumbnailing calls it when Finder asks.

## Finder icons

Stamp local APFS and HFS+ if the icon grid stays empty. Finder icon view on those volumes still uses Apple's RAW thumbnailer for `com.fuji.raw-image` and does not ask FujikageQL. Stamp writes `com.apple.FinderInfo` plus an icns resource fork as extended attributes. Already-stamped files are skipped. RAF bytes do not change.

Do not apply custom thumbnails to network shares. On NFS, Finder asks the thumbnail extension and icons fill in with no xattrs. Applying them there would write `._` AppleDouble files. The host skips NFS unless `Allow ._ companion files` is on. macOS NFS writes `._` files, not ZFS attributes. SMB with vfs_fruit is the ZFS path.

The thumbnailer only runs on a Mac with FujikageQL enabled. Applied custom thumbnails travel with the file.

SMB is untested for the thumbnailer. Try without applying custom thumbnails first. On SMB and other volumes that require a test, the host writes and removes a thumbnail on a temporary file in the selected folder. It checks for `._` files and verifies cleanup before processing RAFs. FAT, exFAT, and File Provider skip unless sidecars are on. The option applies to the selected folder on its current mount for the current app session.

Open **Finder Icons** and choose a folder, or drop it into the window. Review its path and excluded subfolders before confirming **Add Icons…**. Option-drop or choose **Exclude This Folder** to omit a folder from thumbnail operations.

Add Icons also writes a `com.epsalmond.fujikage.stamp` xattr that records a digest of the icon’s resource fork. Remove Icons clears the icon only when the saved stamp still matches. Icons with older stamps, replacement icons, and unreadable metadata stay in place. A `._` file can remain after the icon is removed.

AirDrop often lands files mode `0444`. Applying thumbnails adds owner-write for the attribute write, then restores the original mode.

## Build

macOS 14 or later. Xcode with an Apple Development identity. [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

Signing team is `KA3Y4C7M3R`. Bundle id is `com.epsalmond.fujikage.quicklook`. If that is not your team, set `TEAM` and the bundle ids in `Makefile` and `project.yml` before building. The pluginkit ids in the Makefile must match.

```
make test
make install
```

`make test` and `make install` are arm64. `make install` builds Release, copies `~/Applications/FujikageQL.app`, registers the extensions with pluginkit, and opens the app.

`make reset-ql` reloads Quick Look and Finder.

For local preparation of universal GitHub-download and Mac App Store artifacts, see [Releasing](docs/releasing.md). The ordinary `make release` build uses development signing.

If spacebar preview is missing: System Settings → General → Login Items & Extensions, enable FujikageQL.

## Check

```
make test
qlmanage -p /path/to/file.RAF
```

Thumbnail failures are in `~/Library/Containers/com.epsalmond.fujikage.quicklook/Data/Library/Logs/stamp.log`. `Open a RAF…` extracts the same JPEG the preview extension uses.

`FUJIKAGE_TEST_RAF=/path/to/DSCF0001.RAF make test` also runs the real-camera-file test; without it that test skips.

XcodeGen reads `project.yml`. Swift 6, warnings as errors. JPEG parse is `Sources/RAFJPEG`. Preview and thumbnail extensions are `Sources/Preview` and `Sources/Thumbnail`. The drop-target host and stamper are `Sources/Host`. Tests are in `Tests/`.

## Interface design

[First Light’s interactive design](docs/first-light/README.md) documents the Finder setup, preview troubleshooting, and optional icon workflow.
