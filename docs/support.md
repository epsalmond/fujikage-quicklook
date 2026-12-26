# FujikageQL support

FujikageQL brings Quick Look previews to Fujifilm `.raf` files, including compressed RAF files. It displays the JPEG stored in the file, rather than decoding RAW sensor data. It requires macOS 14 or later; support depends on a readable embedded JPEG, not a promise of compatibility with every camera or RAW format.

For help, bug reports, and feature requests, use [GitHub Issues](https://github.com/epsalmond/fujikage-quicklook/issues). Search existing issues first, then open an issue if you need help with something not already covered.

## Install a GitHub download

Download the ZIP from [GitHub Releases](https://github.com/epsalmond/fujikage-quicklook/releases), unzip it in Finder, and drag **FujikageQL.app** into **Applications**. Open FujikageQL once from Applications before trying a RAF preview. For updates, quit FujikageQL and replace the installed app.

## Preview a RAF

1. Open FujikageQL after installing it.
2. If Finder previews are missing, enable FujikageQL in **System Settings → General → Login Items & Extensions**. The extension controls may be in a separate **Extensions** section on your macOS version.
3. Select a RAF in Finder and press **Space**. You can also choose **Open a RAF…** in FujikageQL to check its embedded JPEG directly.

An unreadable or missing embedded JPEG produces an error. FujikageQL is a preview tool; it does not develop, edit, or convert RAW sensor data.

## Optional Finder thumbnails

Try Quick Look and Finder first. If Finder’s icon grid remains blank on a local APFS or HFS+ volume:

1. Open **Finder Icons** and choose a folder, or drop it into the app. The review screen shows its path and storage before you confirm any changes.
2. Review **Excluded Subfolders**. Use **Add Excluded Subfolder…**, Option-drag a folder, or **Exclude This Folder** to omit folders from thumbnail operations.
3. Choose **Add Icons** for the folder. This processes RAF files in it and its subfolders, respecting exclusions. Start with a small folder of duplicate files.
4. To undo applied icons, open the folder review, choose **Remove Icons…**, and confirm. **Forget Folder** only forgets the folder selection.

Applying thumbnails writes Finder metadata, a resource fork, and the FujikageQL marker. It does not rewrite the RAF image data. Existing custom icons are skipped. Removal requires the current icon’s resource fork to match the saved stamp. FujikageQL skips icons with older stamps, replacement icons, and files whose icon ownership it cannot verify. When the icon and its resource data are already gone, FujikageQL can remove a recognized leftover stamp. It preserves other metadata, including metadata in any remaining `._` file.

## Network and removable volumes

Use Finder without applying custom thumbnails first on network shares. Finder can request the thumbnail extension on NFS; applying custom icons there normally creates AppleDouble `._` files. FujikageQL skips NFS, FAT/exFAT, and detected File Provider folders unless **Allow ._ companion files** is enabled. On SMB and other uncertain volumes, choose **Review Test…** before adding icons. When storage requires a test, the app tests the icon and stamp on a temporary file in the selected folder, checks for `._` files, and verifies that the temporary files have been removed. If the test or cleanup fails, the app stops before applying thumbnails to any RAFs. SMB thumbnail behavior has not been verified across servers. Local APFS and HFS+ volumes apply thumbnails directly. Read-only volumes cannot accept metadata writes.

The metadata-file option applies to the selected folder on its current mount for this app session. Enable it again after reopening FujikageQL or remounting the volume. Whether icons persist depends on the filesystem or cloud provider. Network files must remain reachable, and cloud files may need downloading by their provider.

## Troubleshooting and GitHub support

If a saved volume is disconnected, use **Try Again** in its folder review to reconnect. Use **Reauthorize…** if access to the same folder needs restoring. Add a new folder if the location changed. If an excluded folder cannot be opened, restore access or remove and re-add that exclusion before retrying. When reporting a preview problem, include the camera model, RAF compression mode if known, macOS version, app version, error text, and whether **Open a RAF…** works. For thumbnail problems, also include the volume type and metadata-file setting.

Local thumbnail-operation diagnostics are at:

```text
~/Library/Containers/com.epsalmond.fujikage.quicklook/Data/Library/Logs/stamp.log
```

The thumbnail extension also logs to macOS Console under `com.epsalmond.fujikage.quicklook`. Logs can contain full file paths.

[GitHub Issues](https://github.com/epsalmond/fujikage-quicklook/issues) is the support channel for FujikageQL. Issues are public; review photos and logs for private information before attaching them. See the [privacy page](privacy.md) for details on local settings, logs, and file metadata.
