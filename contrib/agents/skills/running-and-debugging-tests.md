# Paperclip Wallet tests

## Desktop and server UI

Use Node 22 and the Playwright version in
[the wallet browser workflow](../../../.github/workflows/web-ui.yml).
Run these checks from the repository root. Use an installed Chrome with
`BROWSER_CHANNEL=chrome`, or install Playwright Chromium as in CI.
Set `PLAYWRIGHT_MODULE` to the Playwright module path if it is outside the project.

```sh
node scripts/test-web.mjs
node scripts/test-web-transport.mjs
node scripts/test-receive-qr.mjs
node scripts/test-navigation-browser.cjs
```

Run the affected flow tests in `scripts/test-*-browser.cjs`. For shared UI
changes, run the full list in the workflow. Use `SCREENSHOT_DIR` with the
navigation test for compact, tablet, and desktop screenshots. Check the console,
navigation history, wallet switches, partial responses, and duplicate submissions.
Use synthetic funds and credentials for screenshots.

## Platform checks

- For StartOS and Umbrel, verify TLS with the owner's trusted CA. Check the
  installed wallet page, platform metadata, and access controls. Record the
  installed version separately from local browser results.
- For native apps, run the affected Xcode or Gradle tests. For wallet engine
  changes, run the affected Rust unit tests. Use the project's regtest harness
  for payment and recovery integration tests.
- Use [the release matrix](../../../deployment/COORDINATED-RELEASE.md) for
  platform acceptance. Report test failures and unavailable hosts separately.
  Keep credentials, wallet data, and private host logs out of test output.
