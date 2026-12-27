# Using FujikageQL on a network share

## Start in Finder

1. Mount the share and open a folder of RAFs. Select a file and press **Space**. Quick Look needs read access to the file. You can use it on a read-only share.
2. Switch to icon view with **⌘1**. In **View → Show View Options**, turn on **Show icon preview**.
3. If previews and thumbnails work, you’re done. If **Space** fails, [check the Quick Look extensions](support.md#preview-a-raf) and try a local copy of the same file.

## If you need custom icons

Copy a few RAFs into an empty, writable folder on the share. In FujikageQL, open **Finder Icons** and select that folder. The app includes all subfolders unless you exclude them.

Some shares store a custom icon in a separate file beside the photo. For example, `._DSCF0001.RAF` is the AppleDouble companion file for `DSCF0001.RAF`. It can also contain other Finder metadata.

| Share | What to do in FujikageQL |
| --- | --- |
| SMB | Choose **Review Test… → Run Test**. If the app detects companion files, enable **Allow ._ companion files** only if you want them. |
| NFS | Enable **Allow custom icons here** only if you accept companion files. Otherwise, keep using Quick Look without adding icons. |

If you decide to proceed, choose **Add Icons…**. Before changing any RAFs on the share, FujikageQL tests writing and removing an icon on a temporary file. It stops if the test or cleanup fails. Permission to create companion files expires when you quit the app or disconnect the share.

Reconnect the share and check the icons again. Try **Remove Icons…** on the test folder before processing a larger library. Leave any remaining `._` files in place. Deleting them or clearing all extended attributes can discard unrelated metadata.

## If you manage the server

On a ZFS server, the dataset controls how extended attributes (xattrs) are stored. The share controls how the Mac can use them. Enabling xattrs alone won’t prevent companion files.

- **NFS** — For previews, give the Mac read access to the files and access to the containing folders. If you need persistent custom icons without companion files, test an SMB share configured for Mac clients.
- **Samba** — Check the server’s Mac compatibility settings. Samba uses [fruit](https://www.samba.org/samba/docs/current/man-html/vfs_fruit.8.html) with [streams_xattr](https://www.samba.org/samba/docs/current/man-html/vfs_streams_xattr.8.html). The default `fruit:resource = file` stores resource forks in AppleDouble files, which the server may hide from Finder. Only use `fruit:resource = xattr` on a platform that supports the required large attributes and file operations.
- **OpenZFS** — On the server, run `zfs get xattr tank/photos`, substituting the dataset behind the share. If the value is `off`, Samba cannot store streams in xattrs there. Check [the dataset property documentation](https://openzfs.github.io/openzfs-docs/man/master/7/zfsprops.7.html#xattr) before changing storage settings.

### Check a test file

After **Add Icons…**, run this on the Mac with your test file’s path.

```sh
ls -l@ "/Volumes/Photos/test/DSCF0001.RAF"
```

Look for `com.apple.FinderInfo`, `com.apple.ResourceFork`, and `com.epsalmond.fujikage.stamp`. This shows what macOS can read. To check for hidden `._` files, inspect the directory on the server too.
