# Mac App Store listing

## Metadata

| Field | Value |
| --- | --- |
| Name | FujikageQL |
| Subtitle | RAF previews in Quick Look |
| Primary language | English (U.S.) |
| Platform | macOS |
| Minimum macOS | 14.0 |
| Primary category | Photo & Video |
| Secondary category | Leave unset |
| Price | Free |
| Copyright field | `2026 Eric Psalmond` |
| Support URL | `https://github.com/epsalmond/fujikage-quicklook/blob/main/docs/support.md` |
| Privacy Policy URL | `https://github.com/epsalmond/fujikage-quicklook/blob/main/docs/privacy.md` |
| Marketing URL | `https://github.com/epsalmond/fujikage-quicklook` |

## Description

```text
Preview your Fujifilm RAF files directly in Finder with FujikageQL.

Select a RAF file and press Space to see the JPEG preview already stored inside it, including in compressed RAF files. FujikageQL reads that preview without decoding RAW sensor data or rewriting the RAF image data.

QUICK LOOK PREVIEWS
Use Finder’s Spacebar preview, or choose a RAF in the app to view its embedded JPEG.

OPTIONAL FINDER THUMBNAILS
If Finder’s icon grid stays blank, add a local folder and apply custom thumbnails to its RAF files. Exclude folders you want to leave alone, and remove thumbnails applied by FujikageQL when you no longer need them. Adding a folder alone does not change its files.

LOCAL PROCESSING
No account is required. FujikageQL processes files on your Mac and does not upload photos or include analytics.

Requires macOS 14 or later and a Fujifilm RAF with a readable embedded JPEG. Custom icons use Finder metadata. On some volumes, macOS may store that metadata in companion files beside your photos.

If previews are missing, enable FujikageQL in System Settings > General > Login Items & Extensions.
```

## Keywords

```text
raf,raw,quicklook,finder,preview,thumbnail,photo,camera,compressed,jpeg
```

## Promotional text

```text
See the JPEG inside your Fujifilm RAF files in Quick Look. Add Finder thumbnails to selected local folders when you need them.
```

## App Review walkthrough

Provide a compressed RAF cleared for sharing with reviewers. Keep the original photo, recordings, and review contact details out of the repository.

1. Save a copy of the sample in a local folder. Open FujikageQL. No account, camera, or subscription is required.
2. Enable both FujikageQL extensions in Quick Look settings. Select the RAF in Finder and press Space.
3. In FujikageQL, choose Open a RAF… and select the same file to see the embedded JPEG directly.
4. To test optional thumbnails, choose Finder Icons and select the sample folder. Confirm Add Icons, check the thumbnail in Finder, then choose Remove Icons to undo the change.

## Before submission

- Check the version and build against the uploaded package. Verify the support, privacy, and marketing links.
- Review screenshots and the sample for private paths, identifying metadata, and permission to share. Check [Apple’s screenshot requirements](https://developer.apple.com/help/app-store-connect/reference/screenshot-specifications) for current sizes.
- Confirm the privacy, age rating, accessibility, content rights, and export compliance answers for the build in App Store Connect.

See [Preparing releases](releasing.md#mac-app-store) for packaging.
