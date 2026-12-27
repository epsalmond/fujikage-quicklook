# First Light design prototype

This is a browser mockup used to design FujikageQL. For the Mac app, see [installation](../../README.md#install) and [support](../support.md).

Open [index.html](index.html) in a browser, keeping the files in this folder together. The prototype runs offline with sample files and in-memory state. Finder, System Settings, file selection, and icon changes are simulated. **Jump to…** below the app window loads a sample scenario and resets the session.

## Walkthrough

1. **Finder setup.** Try **No preview? → Open a RAF…**. Choose the unreadable sample, then try the readable one. **Retry This RAF in Finder** leads to instructions for the same file. **Still Blank in Finder** offers setup and support steps. **I saw it in Finder** confirms what you saw. Reopen **Finder help…** to start troubleshooting again.
2. **Local folder.** Open **Finder icons → Choose Folder… → Lake Kawaguchi**. Review the full path and exclude **Outtakes**. Add icons, stop partway, and expand the results. The **View Last Result** action brings that result back from the folder view. Temporary failures can be retried after the initial pass.
3. **Network folder.** Select **Studio Archive** and run the simulated SMB test. Confirm that adding stays disabled until you allow companion files for that folder. After adding icons, revoke consent and verify that the removal confirmation remains available and explains the effect on companion files.
4. **Access and appearance.** Use **Jump to… → Folder access needed** to try reauthorization. Use **App icon** to compare the original Fujikage sunset and the First Light sunrise at the same sizes. The appearance button switches between light and dark.

## Prototype scope

The first screen teaches the Finder Space gesture. The direct preview checks the supplied sample JPEG, and the folder action is available for blank Finder icons. Folder review shows scope and availability before adding icons. Counts and details come from the simulated run. Exclusions for these sample paths survive forgetting and reselecting a folder within a session.

The sample Mount Fuji image was generated for the design proof. The FujikageQL icon concept lives at [assets/fujikageql.svg](assets/fujikageql.svg).

## Browser checks

With Node and Playwright installed, run `node --test docs/first-light/walkthrough.cjs` from the worktree. Set `PLAYWRIGHT_MODULE` and `CHROMIUM_PATH` to use an existing Playwright installation and Chromium executable.
