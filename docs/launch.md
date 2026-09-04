# Three-week public launch guide

This is the maintainer's evidence checklist for turning the early source release
into a useful, trustworthy GitHub project within three weeks. It is deliberately
small: a clean source install, a reproducible developer archive, a few real
reader checks, and clear boundaries are more valuable than a broad promise.

## Ship gate

Do not call a release ready until all of these are true on a clean checkout:

```sh
swift test --disable-sandbox
swift build -c release
bash scripts/build-app.sh
cd dist
shasum -a 256 -c ReadAssist-*-arm64.zip.sha256
plutil -lint ../Resources/Info.plist
```

Record the toolchain, macOS version, commit, generated archive name, and
checksum in the release notes. State that the archive is `arm64`, ad-hoc
signed, and not notarized; source build remains the supported path. Do not
describe a local build as Apple-distributed or Gatekeeper-approved.

## Week 1 — make the first run boring

- Verify the README clone/build/install path from a clean macOS 14+ Apple-silicon
  machine.
- Capture the exact first-run sequence: API-key save/removal, Accessibility
  approval, one selected word, one selected passage, cancellation, and copy.
- Check the menu-bar fallback and confirm pasted text, edited text, and both
  Services actions remain local until **Explain**.
- Replace any environment-specific screenshots or examples with synthetic text.

## Week 2 — test the edges users will try

- Exercise Books, at least one browser page, and at least one PDF/document
  viewer after Accessibility approval.
- Test Services visibility and invocation per application, the global shortcut,
  app switching, scrolling, multiple displays, and reinstall after a rebuild.
- Record failures as app/version-specific issues. Do not infer that one reader's
  success means every reader exposes a selection.
- Run a live request only with a disposable or budget-limited API key, and note
  billing/latency separately from automated test results.

## Week 3 — make contribution and adoption obvious

- Keep the README's first screen focused on the source install and its honest
  limitations; link deeper privacy, architecture, testing, support, and core
  docs instead of duplicating them.
- Publish a tagged source release with the archive checksum and a short change
  summary. Include the known signing/Gatekeeper limitation in the release body.
- Add a minimal synthetic demo or screenshot only after checking that it
  contains no private reading text, API key, document title, or app identity.
- Triage the first issues by reproducibility: environment, selected-text source,
  expected behavior, diagnostics JSON, and whether a live request was involved.

## Evidence to keep with each release

| Area | Minimum evidence |
| --- | --- |
| Build | Test output, release-build result, archive name, SHA-256 checksum |
| Install | Bundle identifier, version, ad-hoc signature verification |
| Privacy | No key/text in repository, archive, diagnostics, or screenshots; explicit request boundary checked |
| Selection | Word, passage, fallback, cancellation, and stale-clipboard rejection |
| Services | Local preview first; **Explain** is required before a paid request |
| Compatibility | macOS version, Mac architecture, reader/document app and version |
| Reuse | `ReadAssistCore` package example builds with injected transport |

## Do not overclaim

The first launch is a source release, not a polished commercial distribution.
Keep these statements visible until the underlying evidence changes:

- There is no Developer ID-signed or notarized binary release yet.
- Reader compatibility and live AI quality are not covered by the automated
  suite.
- `store: false` does not guarantee zero provider retention.
- Users supply and pay for their own OpenAI API key.
- Public API in `ReadAssistCore` may evolve before version 1.0.
