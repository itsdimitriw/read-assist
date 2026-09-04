# Reading selected text on macOS: Accessibility, Copy fallback, and testing

Read Assist needs the text a reader selected in another app. That sounds simple,
but focus changes, delayed Copy operations, and clipboard contents make it a
state-management problem. This note explains the implementation and its limits
so another Swift developer can inspect or adapt it.

## Prefer the Accessibility selection

[`SelectionCapturer`](../Sources/ReadAssist/SelectionCapture.swift) first checks
Accessibility permission and confirms that the captured source process still
owns focus. It asks that process for its focused Accessibility element and tries
`AXSelectedText`, followed by `AXSelectedTextRange` with `AXStringForRange`.
The search examines at most three elements along the parent chain.

An exposed selection can be returned without touching the clipboard. Secure
text fields and elements reporting protected content are rejected. This depends
on what the source application exposes: it is not a guarantee that all readers,
PDFs, or protected content can be detected or read.

## A Copy fallback needs a transaction

If Accessibility does not return text, an explicit capture invocation can try
Copy. Read Assist waits for shortcut modifiers to be released, checks focus
again, and materializes the current clipboard items and types before sending
the Copy event to the captured process.

The snapshot is bounded to 16 MB. If an item cannot be read, or the clipboard
changes during snapshotting, capture fails before issuing Copy.

After Copy, the implementation waits for a change in the pasteboard's
`changeCount`. It does not treat the text that was already there as the newly
selected passage. When capture ends, it restores the snapshot only if the
clipboard still has the expected change count. A newer clipboard change should
not be overwritten by a late restoration.

There is a limit here: a changed pasteboard is evidence of a write, not proof
of which process wrote it. Another app writing at the same time can race with
Copy. Focus checks and conditional restoration reduce risk but cannot make the
global pasteboard an isolated channel. Prefer Accessibility or a deliberate
Services/manual preview when available.

## Capture and sending are different actions

Obtaining text should not by itself grant every entry point permission to make
a cloud request. [`ReadingModel`](../Sources/ReadAssist/ReadingModel.swift)
keeps preview and request state separate. In Read Assist, Services input,
pasted text, and edited text require an **Explain** click. The selection button
and shortcut are explicit explanation actions and can start the request after
capture.

Integrations using the library must define their own consent boundary:
`ReadAssistCore` validates and transports requests but does not enforce a UI
consent policy. It also does not provide Keychain or Accessibility access.

## Make the failure cases reproducible

The app injects a `SelectionEnvironment` rather than coupling the entire
capture algorithm to the real desktop. The
[`SelectionCaptureTests`](../Tests/ReadAssistTests/SelectionCaptureTests.swift)
exercise direct Accessibility selection, focus changes, protected fields,
failed Copy, clipboard restoration, and cancellation.

Run the focused suite without an API key:

```sh
swift test --disable-sandbox --filter SelectionCaptureTests
```

Those tests establish the behavior of the simulated cases. They do not establish
that a particular Books, browser, or PDF version supports selection capture.
For that, record a real app/version result in the
[compatibility matrix issue](https://github.com/ai-nuke/read-assist/issues/1),
using synthetic text and excluding private document information.

## Reuse the part you need

For capture work, start with the application implementation and its injected
environment. For request validation, exact word context, or explanation-client
integration, start with the [ReadAssistCore guide](read-assist-core.md) and
[runnable example](../Examples/ReadAssistCoreDemo).

The app source is Apache-2.0 licensed. Review the [privacy model](privacy.md)
and [known limitations](testing.md) before adapting the workflow.
