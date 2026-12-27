# FujikageQL support

[Install or update FujikageQL](../README.md#install) · [Network shares](network-shares.md) · [Report an issue](https://github.com/epsalmond/fujikage-quicklook/issues)

## Preview a RAF

Select a RAF in Finder and press **Space**. If you see a file information card instead of the photo, try these steps.

1. Open FujikageQL from **Applications**. Choose **No Preview?** or **Finder Help…**, then **Open System Settings**.
2. Under **General → Login Items & Extensions → Quick Look**, enable **FujikageQL Preview** and **FujikageQL Thumbnails**. If your version of macOS uses a different layout, search Settings for **Extensions**.
3. Close the preview, select the file in Finder, and press **Space** again.
4. If it’s still blank, choose **Open a RAF…** in FujikageQL and select the same file. If the photo opens, choose **Retry This RAF in Finder → Show This RAF in Finder**, then press **Space**.

If the app also can’t open the file, try a different RAF. FujikageQL needs a readable embedded JPEG. For files on a server or in cloud storage, try a local copy to check whether access is the problem.

## Optional Finder thumbnails

Quick Look previews and Finder icons work independently. In Finder’s icon view, choose **View → Show View Options** and enable **Show icon preview**. If the grid still shows generic icons, try custom icons.

1. Open **Finder Icons** and choose a folder, or drop it into the app. Selecting a folder doesn’t change your files.
2. Check the folder path. The app includes subfolders automatically. Use **Excluded Subfolders** to leave out any you want to skip.
3. Choose **Add Icons…** and confirm. The app skips existing custom icons. If some files fail, **View Last Result** shows the outcome. **Retry Failed Files…** appears when a retry is available.

To undo the changes, choose **Remove Icons…** in the folder review. FujikageQL checks each icon against its saved record and leaves replacements and unverifiable icons in place. To stop remembering the folder without removing icons, choose **Forget Folder…** from the folder menu.

## Network and removable volumes

- **SMB or NFS** — Follow the [network share checklist](network-shares.md) before adding icons.
- **FAT or exFAT** — Enable **Allow ._ companion files** only if you want the drive to store extra metadata files beside your photos.
- **Cloud folders** — **Allow downloads and metadata sync** lets the provider download files and sync icon changes. This also permits companion files.
- **Read-only volumes** — You can preview readable RAFs. Adding or removing icons requires write access.

For a disconnected volume, reconnect it and choose **Try Again**. If folder access has expired, use **Reauthorize…** to select the same folder. If you moved it, add the new location.

## Troubleshooting and GitHub support

[Open a GitHub issue](https://github.com/epsalmond/fujikage-quicklook/issues) with your macOS and FujikageQL versions, the camera model, compression setting if known, and any error message. Include whether **Open a RAF…** works and where the files are stored.

For thumbnail problems, look in Console under `com.epsalmond.fujikage.quicklook` or use **Go → Go to Folder…** in Finder to open the log folder. Look for `stamp.log`.

```text
~/Library/Containers/com.epsalmond.fujikage.quicklook/Data/Library/Logs/
```

Issues are public. Remove private paths and filenames from logs or screenshots before posting. See [Privacy](privacy.md) for what the app stores.
