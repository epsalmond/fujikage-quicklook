# FujikageQL

Select a Fujifilm RAF file in Finder and press **Space**. FujikageQL shows the JPEG your camera embedded in the file, even when the RAW data is compressed.

[Download for macOS](https://github.com/epsalmond/fujikage-quicklook/releases/latest) · [Support](docs/support.md) · [Privacy](docs/privacy.md) · [Website](https://fujikage.io/#quicklook)

![Three RAF thumbnails in Finder beside a Quick Look preview of the selected tree photograph](docs/screenshots/finder-quick-look.png)

## Install

Requires macOS 14 or later on an Intel or Apple silicon Mac.

1. Download the macOS ZIP from the [latest release](https://github.com/epsalmond/fujikage-quicklook/releases/latest) and unzip it.
2. Drag **FujikageQL.app** into **Applications**. If you’re updating, quit the old copy first and replace it.
3. Open FujikageQL, select a RAF in Finder, and press **Space**. Once previews work, you can quit the app.

If Finder shows only file details, [enable the Quick Look extensions](docs/support.md#preview-a-raf).

## Finder thumbnails

In Finder’s icon view, choose **View → Show View Options** and turn on **Show icon preview**.

If you still see generic icons, open **Finder Icons** in FujikageQL. Choose a folder, exclude any subfolders you want to skip, then select **Add Icons…**. This changes Finder metadata and leaves the photo data untouched.

Using a NAS? [Check your network share](docs/network-shares.md) before adding custom icons on SMB or NFS.

## Build from source

On Apple silicon, install Xcode and run these commands from the repository root.

```sh
brew install xcodegen
make debug SIGNING='DEVELOPMENT_TEAM= CODE_SIGN_IDENTITY=-'
```

The app is in `build/Build/Products/Debug/`. [Build, test, and install a development copy](docs/building.md).
