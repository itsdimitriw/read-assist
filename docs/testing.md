# Testing and known limitations

Last updated: 2026-09-05 for the current public source release.

## Automated verification

Run:

```sh
swift test --disable-sandbox
bash scripts/build-app.sh
```

The current suite has 43 tests across seven suites. It covers input bounds,
Unicode tokenization, exact selected-word context, request shape, stream parsing,
HTTP error mapping, cancellation, late callbacks, automatic word/passage routing,
clipboard preservation, selection gestures, Books geometry, and window placement.
Tests use simulated transport and placeholder credentials; they do not call a
live API.

The release script builds an arm64 application, validates its property list,
applies an ad-hoc signature, verifies that signature, and creates a versioned
archive plus SHA-256 checksum under `dist/`.

## Manual acceptance areas

These behaviors depend on user permissions, foreground applications, account
state, or hardware and are not claimed by the automated suite:

- real API-key save, read, and removal
- live OpenAI definition quality, billing, and latency
- Accessibility permission after installing or rebuilding the app
- selection behavior across macOS and third-party reader versions
- Books and browser/PDF selection behavior
- per-application macOS Services-menu visibility
- shortcut conflicts, multiple displays, Intel Macs, and macOS versions before 14

## Distribution limitation

The developer archive is ad-hoc signed, has no Apple Team ID, and is not
notarized. Gatekeeper may reject it on another Mac. Build from source until a
Developer ID signed and notarized release is available.

## Privacy-safe bug reports

Never attach private reading text, clipboard contents, API keys, document names,
or full system logs. Use the application's selection-diagnostics export, which
is deliberately limited to fixed labels and counters.
