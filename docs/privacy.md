# Privacy model

Read Assist is designed to minimize the reading data it handles.

## Data that leaves the Mac

When the user explicitly requests an explanation, the selected word or passage
is sent to OpenAI's Responses API using the user's own API key. A word request
may include text before and after the selected word from the supplied selection
so the model can interpret that exact occurrence. Surrounding document content
outside the supplied selection is not collected.

Requests set `store: false`. This controls application-level storage for the
request but is not a promise of zero provider retention. OpenAI's current API
data policies apply.

## Local handling

- The API key is stored in the user's macOS Keychain, not in project files,
  preferences, diagnostics, or reading history.
- Selected text and answers remain in memory while the result window is open.
- There is no reading history, analytics SDK, screenshot capture, response cache,
  or persistent clipboard monitor.
- Pasting, editing, and macOS Services invocations stay local until the user
  clicks Explain.
- Closing the result, editing text, or starting another lookup cancels the
  current task and clears superseded state.

## Accessibility and clipboard

With permission, Read Assist checks the focused application's Accessibility
selection after relevant user gestures. It may use an explicit Command-C
fallback only when the user invokes capture. The fallback attempts to preserve
and restore every clipboard item and refuses stale, protected, oversized, or
focus-changed results.

## Diagnostics

Exported selection diagnostics contain only fixed outcome labels, counters,
booleans, application version, and timestamp. They do not contain selected text,
clipboard contents, API keys, application names, document titles, or document
metadata.
