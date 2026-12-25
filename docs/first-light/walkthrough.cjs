const assert = require('node:assert/strict');
const { test } = require('node:test');
const { pathToFileURL } = require('node:url');
const { join } = require('node:path');
const { chromium } = require(process.env.PLAYWRIGHT_MODULE || 'playwright');

async function walkthrough(run) {
    const browser = await chromium.launch({ executablePath: process.env.CHROMIUM_PATH });
    try {
        const page = await browser.newPage({ viewport: { width: 1080, height: 770 } });
        page.setDefaultTimeout(2500);
        const errors = [];
        page.on('pageerror', error => errors.push(error.message));
        page.on('request', request => {
            if (/^https?:/.test(request.url())) errors.push(request.url());
        });
        await page.goto(pathToFileURL(join(__dirname, 'index.html')).href);
        const button = name => page.getByRole('button', { name, exact: typeof name === 'string' });
        await run({ page, button });
        assert.deepEqual(errors, []);
    } finally {
        await browser.close();
    }
}

test('a readable RAF leads back to a Finder retry and allows reopening help', async () => {
    await walkthrough(async ({ page, button }) => {
        await button('No preview?').click();
        await button('Open a RAF…').click();
        await button(/DSCF0220.RAF/).click();
        await button('Try Another…').click();
        await button(/DSCF0218.RAF/).click();
        await button('Retry This RAF in Finder').click();
        await page.getByRole('heading', { name: 'Try DSCF0218.RAF in Finder' }).waitFor();
        await button('Still Blank in Finder').click();
        await page.getByRole('heading', { name: 'Finder still shows no preview' }).waitFor();
        await button('Check Setup Again').click();
        await button('I saw it in Finder').click();
        await page.getByRole('heading', { name: 'You can quit FujikageQL.' }).waitFor();
        await button('Finder help…').click();
        await button('Back').click();
        await page.getByRole('heading', { name: 'Select a RAF in Finder and press Space.' }).waitFor();
    });
});

test('SMB consent keeps focus and cleanup stays available after consent is revoked', async () => {
    await walkthrough(async ({ page, button }) => {
        await page.locator('#jump').selectOption('network');
        assert(await button('Add Icons…').isDisabled());
        await button('Review Test…').click();
        await button('Run Test').click();
        const consent = page.getByRole('checkbox', { name: /Allow \._ files/ });
        await consent.focus();
        await page.keyboard.press('Space');
        assert(await consent.isChecked());
        assert(await consent.evaluate(element => element === document.activeElement));

        await button('Add Icons…').click();
        await button('Add Icons').click();
        await page.waitForFunction(() => Number(document.querySelector('#changed').textContent) >= 2);
        await button('Stop').click();
        await page.getByRole('heading', { name: 'Stopping…' }).waitFor();
        await page.getByRole('heading', { name: /^Stopped after/ }).waitFor();
        assert.match(await page.getByRole('status').textContent(), /^Stopped\. [1-9]/);
        await button('Done').click();
        await consent.uncheck();
        assert(await button('Add Icons…').isDisabled());
        await button('Remove Icons…').click();
        assert.match(await page.getByRole('dialog').innerText(), /update \._ companion files/);
    });
});

test('a completed run retries only temporary failures and preserves review focus', async () => {
    await walkthrough(async ({ page, button }) => {
        await page.clock.install();
        await page.locator('#jump').selectOption('run');
        await page.getByRole('progressbar').waitFor();
        await page.clock.runFor(13_000);
        await page.getByRole('heading', { name: 'Finished with errors' }).waitFor();
        assert.equal(await page.locator('#skipped').innerText(), '8');
        assert.equal(await page.locator('#failed').innerText(), '3');
        const details = button('Skipped files and errors');
        await details.click();
        assert(await details.evaluate(element => element === document.activeElement));
        assert.match(await page.locator('#issues').innerText(), /Day 2\/DSCF0258.RAF/);
        await button('Done').click();
        await button('View Last Result').click();
        await page.getByRole('heading', { name: 'Finished with errors' }).waitFor();
        await button('Done').click();
        await button('Retry Failed Files…').click();
        await button('Retry Failed Files').click();
        assert.equal(await page.getByRole('progressbar').getAttribute('max'), '3');
        await page.clock.runFor(600);
        await page.getByRole('heading', { name: 'Finished', exact: true }).waitFor();
        assert.equal(await page.locator('#changed').innerText(), '3');
        await button('Done').click();
        assert(await button('Add Icons…').isDisabled());
    });
});

test('a minimized job continues and saved folder access can be restored', async () => {
    await walkthrough(async ({ page, button }) => {
        await page.clock.install();
        await page.locator('#jump').selectOption('offline');
        assert(await button('Add Icons…').isDisabled());
        await button('Reauthorize…').click();
        await button('Select Folder').click();
        assert(await button('Add Icons…').isEnabled());
        await button('Add Icons…').click();
        await button('Add Icons').click();
        await button('Minimize').click();
        assert(await page.getByRole('progressbar').isHidden());
        await page.clock.runFor(1000);
        await button('Restore FujikageQL').click();
        assert(Number(await page.getByRole('progressbar').getAttribute('value')) > 0);
        await button('Close').click();
        await button('Keep Going').click();
        assert(await page.getByRole('progressbar').isVisible());
    });
});

test('Space replays the opening illustration with initial heading focus', async () => {
    await walkthrough(async ({ page }) => {
        assert.equal(await page.evaluate(() => document.activeElement.tagName), 'H1');
        await page.keyboard.press('Space');
        assert(await page.locator('.preview.closed').isVisible());
    });
});

test('volume labels populate every example in the folder picker', async () => {
    await walkthrough(async ({ page, button }) => {
        await button(/Finder icons/).click();
        await button('Choose Folder…').click();
        const dialog = page.getByRole('dialog');
        assert.match(await dialog.innerText(), /Travel SSD · exFAT/);
        assert.match(await dialog.innerText(), /Camera Card · Read-only/);
        await button(/Travel SSD/).click();
        assert.match(await page.locator('.detail-path').innerText(), /exFAT/);
    });
});

test('cloud and NFS consent matches each folder’s described effects', async () => {
    await walkthrough(async ({ page, button }) => {
        await button(/Finder icons/).click();
        await button('Choose Folder…').click();
        await button(/Client Proofs/).click();
        const cloud = page.getByRole('checkbox', { name: /Allow downloads and metadata sync in Client Proofs/ });
        assert.equal(await cloud.count(), 1);
        assert(await button('Add Icons…').isDisabled());
        await cloud.check();
        await button('Add Icons…').click();
        const dialog = page.getByRole('dialog');
        assert.match(await dialog.innerText(), /download files or sync metadata/);
        assert.match(await dialog.innerText(), /\._ companion files/);
        await button('Cancel').click();
        await button('Back').click();
        await button('Add Folder…').click();
        await button(/Contact Sheets/).click();
        const nfs = page.getByRole('checkbox', { name: /Allow custom icons in Contact Sheets/ });
        assert(await button('Add Icons…').isDisabled());
        await nfs.check();
        await button('Add Icons…').click();
        assert.match(await dialog.innerText(), /\._ companion files/);
        assert.doesNotMatch(await dialog.innerText(), /download|sync/);
    });
});

test('restoring a window after minimized completion focuses the result', async () => {
    await walkthrough(async ({ page, button }) => {
        await page.clock.install();
        await page.locator('#jump').selectOption('run');
        await button('Minimize').click();
        await page.clock.runFor(13_000);
        await button('Restore FujikageQL').click();
        const result = page.getByRole('heading', { name: 'Finished with errors' });
        assert(await result.evaluate(element => element === document.activeElement));
    });
});
