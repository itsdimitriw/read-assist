# Public roadmap

## Launch

- Publish a clean, reproducible source repository.
- Complete user-driven Books, browser/PDF, Keychain, and live-request acceptance checks.
- Add screenshots and a short demo made entirely from synthetic reading text.
- Publish the first GitHub source release with checksums and honest Gatekeeper notes.

## Reliability

- Expand automated coverage around Keychain, shortcut registration, and application lifecycle.
- Test additional displays, macOS versions, languages, and accessible reader applications.
- Improve permission-reset guidance without bypassing macOS security controls.

## Distribution

- Add Apple Developer ID signing and notarization.
- Investigate a universal Apple-silicon/Intel build based on contributor demand.
- Add an update mechanism only after its signing and supply-chain model is documented.

## Reuse

- Document `ReadAssistCore` APIs and example integration.
- Evaluate extracting privacy-safe macOS selection capture into a separate library.
- Keep provider-specific transport separate from selection and application state.

Roadmap items are intentions, not commitments. Community feedback and safety
findings may change their order.
