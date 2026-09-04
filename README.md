# Read Assist

An open-source native macOS reading companion for contextual word meanings and plain-language passage explanations. It is built with SwiftUI and AppKit—no Electron, application server, analytics SDK, or third-party Swift runtime dependencies.

Read Assist is designed for readers who want help without leaving their book, document, or browser. It reads only the text the user selects, stores the user's API key in macOS Keychain, and keeps no reading history.

**Status:** early public release · macOS 14+ · Apple silicon · bring your own OpenAI API key

- [Build from source](#build-from-source)
- [Privacy model](docs/privacy.md)
- [Architecture](docs/architecture.md)
- [ReadAssistCore integration](docs/read-assist-core.md)
- [Testing and known limitations](docs/testing.md)
- [Contributing](CONTRIBUTING.md)

## Use

1. Open `/Applications/Read Assist.app` (installed locally).
2. Click **Set up** or the gear. Enter your OpenAI API key and choose **Save & Enable**.
3. In Settings, choose **Enable Access** and allow **Read Assist** in macOS Accessibility.
4. Select text in your reading app and click the **Read Assist** button beside the selection (or press **Control–Option–R**). One word opens its meaning; multiple words open a passage explanation. The request starts immediately, with no tabs or extra Explain click. No manual Copy is needed.

**Fallback:** copy text and choose **Read Copied Text** from the menu-bar icon, or paste/type into the popup. This previews text without sending it until you click **Explain**; the same automatic word/passage choice applies. The two macOS Services actions also open a local preview and require **Explain**, preventing another local process from silently triggering a billable API request.

**Compact reader:** the explanation opens in a roughly 380 × 360 window beside the lookup instead of covering the center of the screen. Source text collapses while answering; expand it to inspect or edit the selection. Only the relevant explanation is shown. Longer answers scroll, and the window is still resizable.

**Explain more** asks for a fuller explanation. **Escape**, **Done**, or closing the popup cancels the current request and clears the current text and answer. **Stop** preserves any partial text, marked incomplete. Text and answers are selectable; completed answers also have a Copy button.

Keep Read Assist running to use the selection button and shortcut. The button is hidden until a text selection is detected; it disappears on another click, scrolling, or an app switch. Toggle **Show Button on Text Selection** from the menu-bar icon. Selection detection uses Accessibility after mouse/keyboard gestures, without automatic Copy or AI calls. If selected text is unavailable, a double-click or drag over an accessible text element can also show the button. This gesture fallback may appear even when a reader did not retain a selection; clicking it validates capture and never uses stale clipboard text. Books has an additional reading-window fallback for its inaccessible page hit-tests: selection gestures inside a book page can offer the button, excluding known toolbars, search fields, sidebars and other controls. As a gesture fallback, this can also appear over non-text content in a book; clicking it still validates selected-text capture. Other views exposing neither selections nor text elements may require the shortcut. The main window no longer stays above other apps and hides when you return to reading. It does not automatically start at login.

## If the right-click action is missing

Enable the two Read Assist actions under **System Settings → Keyboard → Keyboard Shortcuts → Services → Text**. You can assign a macOS Services keyboard shortcut there too. Some apps only show Services in their top app menu, and some document viewers do not expose it at all. Use selection + Control–Option–R in those cases. Settings includes an **Enable / Refresh Services** button. The source document must permit text selection/copying; image-only scans need OCR outside this version.

The app cannot insert commands into a reader’s custom selection popup. The shortcut first reads only the selected text through Accessibility. If unavailable, it sends Copy to the source app and restores the clipboard when safe. It never substitutes old clipboard text when capture fails. It does not automatically capture surrounding sentences. Books and Chrome PDF behavior still needs acceptance testing after granting permission.

## AI and privacy

- Uses `gpt-5.6-luna` via OpenAI Responses, `reasoning.effort: none`, streaming enabled.
- A single-word selection requests that word's meaning. Multiple-word selections (including short phrases) request a passage explanation. Surrounding text outside your selection is not captured; without a sentence, a word's intended sense may be uncertain. No whole-book access.
- Default concise answer; Explain more makes a separate request for more detail. It is another billable request.
- Key stored in macOS Keychain, not in source files, preferences, or reading history. Remove it in Settings.
- Cloud requests are off until **Save & Enable**. Settings also lets you disable requests without deleting the key.
- No saved reading history, screenshots, continuous clipboard monitoring, analytics, or disk response cache. Accessibility checks selection after mouse/keyboard selection gestures to show the button, and reads it when you invoke capture. Current text remains in memory while the popup is open and can be cleared from the menu bar.
- Sends `store: false`; that is not a promise of zero retention by OpenAI. See [OpenAI's API data policy](https://developers.openai.com/api/docs/guides/your-data).
- Only the fixed HTTPS OpenAI endpoint is used; redirects are rejected. Errors do not echo raw provider responses or API keys.
- Closing, editing, making a new lookup, or stopping cancels the connection. Cancellation cannot undo tokens already processed by the provider.
- AI can misinterpret unusual language. Prompts ask for contextual meaning, uncertainty when necessary, and no invented sources. A surrounding sentence can still be insufficient context.

Selections are limited to 12,000 characters and 24 KB UTF-8. Short responses are capped at 350 output tokens; detailed responses at 900. Oversized input is rejected, not silently truncated. Interrupted or length-limited answers are marked incomplete.

## Build from source

Requires Xcode / Swift 6 tools. No API key is needed to build or run the automated tests.

```sh
swift test
bash scripts/build-app.sh
bash scripts/install.sh
open "/Applications/Read Assist.app"
```

Quit the installed app before reinstalling. The build creates a versioned Apple-silicon archive and SHA-256 checksum under `dist/`; the installer extracts the matching version to `/Applications/Read Assist.app` and removes its temporary staging copy. The local app is ad-hoc signed, not notarized for public distribution. Rebuilding changes the ad-hoc signing identity and may require renewed Accessibility and Keychain approval. No permission checks are bypassed.

The archive produced by this script is a developer build. Gatekeeper may reject it on another Mac because it is not signed with an Apple Developer ID or notarized. Public binary releases will be marked as developer builds until notarized distribution is available; building from source is the supported path today.

### Layout

- `Sources/ReadAssistCore`: a reusable library product with input validation, exact selected-word context, OpenAI HTTP client, and streaming parser.
- `Sources/ReadAssist`: popup, settings, Keychain, menu bar, Services, global shortcut.
- `Tests`: simulated transport and model-state tests; no real API calls.
- `diagnostics`: local compatibility/QA utilities, not shipped in the app.
- `Resources/Info.plist`: bundle metadata and the two macOS Services.

See [`docs/testing.md`](docs/testing.md) for reproducible checks and current limitations.

## Selection diagnostics

If the button fails to appear, **Save Selection Diagnostics** in the menu-bar menu exports a local snapshot to `~/Library/Application Support/Read Assist/selection-diagnostics.json`. It contains only permission/monitor flags, counts, version, export time, and fixed outcome labels. No selected text, clipboard data, key values, document titles, or app names are stored. Counters stay in memory unless explicitly exported; the JSON is overwritten on each export. The local developer can request the same snapshot by posting `com.readassist.mac.export-selection-diagnostics`, without UI automation.

## Licence

The application source and documentation are licensed under the [Apache License 2.0](LICENSE). Read Assist names, logos, icons, screenshots, and other brand assets are not granted under that licence; see [NOTICE](NOTICE).
