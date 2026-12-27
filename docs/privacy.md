# FujikageQL privacy

Applies to FujikageQL 1.0 for macOS. Updated December 27, 2026.

FujikageQL is developed by Eric Psalmond.

FujikageQL processes Fujifilm RAF files on your Mac. It reads the JPEG preview embedded in a RAF to display a preview or make a thumbnail. It does not decode the RAW sensor data or upload your photos to the developer. The app has no analytics, advertising, account system, or built-in network client.

## Local settings and diagnostics

FujikageQL saves folder selections, exclusions, paths, and recent operation notes on your Mac. It uses security-scoped bookmarks to reopen folders you selected. **Forget Folder…** removes the saved entry and leaves the folder and its icons in place.

Permission to create companion files stays in memory for the selected folder on its current volume. It expires when the app session ends or the volume is unmounted.

The app writes diagnostics to the macOS system log and the following local file.

```text
~/Library/Containers/com.epsalmond.fujikage.quicklook/Data/Library/Logs/stamp.log
```

These messages can include file names, full folder paths, filesystem details, operation results, and errors. The thumbnail extension also writes file paths and errors to macOS logging, visible in Console under the subsystem `com.epsalmond.fujikage.quicklook`. Logs do not contain the photo itself. FujikageQL does not automatically send these logs to the developer. The text log is replaced after it exceeds approximately 512 KB. macOS controls retention of its own logs.

## Changes to selected files

Previewing a RAF does not write to it. Adding or removing icons changes file metadata and leaves the image data untouched.

- **Add Icons…** writes Finder metadata, a resource fork containing the icon, and a `com.epsalmond.fujikage.stamp` marker. On some volumes, the app first tests these operations on a temporary file in the selected folder and checks that cleanup succeeded.
- **Remove Icons…** checks the icon against the digest in the marker. It skips replacement icons, older stamps, and unreadable metadata. It can clear a recognized leftover marker when the icon and its resource data are already gone.

To write metadata, the app may temporarily grant the file owner write permission, then restore the original permissions.

Metadata can travel with a photo when you copy or share it. Some volumes store extended attributes in an AppleDouble `._` file beside the photo. This file can remain after icon removal because it may hold other metadata. See [Network shares](network-shares.md) for the folder permissions and storage test.

## Files and websites outside the app

Files you select on a network share or in a cloud-managed folder are accessed through macOS. Your storage service may transfer or synchronize those files and their metadata under its own policies.

Links in the Help menu open in your browser. Visiting support pages or submitting an issue involves the website or GitHub. Information you submit there is separate from the app’s local processing. [GitHub issues](https://github.com/epsalmond/fujikage-quicklook/issues) are public, so review photos, paths, and logs before posting them.

For questions about this policy, use the [FujikageQL support page](support.md).
