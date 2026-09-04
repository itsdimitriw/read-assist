# Contributing to Read Assist

Thank you for helping make reading software more accessible and trustworthy.

## Before starting

- Search existing issues before opening a new one.
- For a substantial feature or behavior change, open a proposal issue first.
- Never include selected reading text, API keys, clipboard contents, document
  titles, or other private user data in an issue, test fixture, screenshot, or
  diagnostic attachment.
- Use synthetic text in tests and examples.

## Development

Read Assist requires macOS 14 or later and Xcode with Swift 6 support.

```sh
swift test
bash scripts/build-app.sh
```

No API key is required for automated tests. Network tests must use an injected
transport and placeholder credentials; tests must never call a live provider.

## Pull requests

- Keep changes focused and add tests for behavior that can be tested without
  macOS permissions or UI automation.
- Explain privacy, Accessibility, Keychain, clipboard, or network implications.
- Update documentation when behavior or limitations change.
- Confirm `swift test` and the release build pass.
- Do not commit `.build/`, `dist/`, diagnostics output, or local configuration.

By submitting a contribution, you agree that it is licensed under Apache-2.0,
as described in the repository license.
