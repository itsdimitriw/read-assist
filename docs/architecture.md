# Architecture

Read Assist is a native Swift Package with an executable application and a
reusable core library. It has no third-party Swift package dependencies.

## Components

### ReadAssistCore

`ReadAssistCore` contains provider request construction, input validation,
context-preserving tokenization, the explanation-client protocol, an ephemeral
OpenAI transport, and bounded server-sent-event parsing. It depends only on
Foundation and is exposed as a Swift library product.

### ReadAssist application

The executable contains the SwiftUI/AppKit interface, Accessibility-based
selection capture, privacy-preserving clipboard fallback, Books-specific
selection detection, Keychain storage, global shortcut, menu-bar integration,
and macOS Services provider.

## Data flow

1. The user invokes Read Assist from the selection button or shortcut, or loads
   text manually.
2. Selection capture first uses macOS Accessibility. An explicit invocation may
   fall back to Copy while preserving and restoring clipboard items when safe.
3. The model validates text locally and classifies it as a word or passage.
4. Only an explicit trusted in-app action starts a request. macOS Services,
   pasted text, and edited text always require an Explain click.
5. `LunaClient` sends a stateless HTTPS Responses API request with `store: false`
   and streams bounded text into the local result window.
6. Closing, replacing, editing, or stopping a request cancels its task and
   prevents late callbacks from overwriting newer state.

## Trust boundaries

- Accessibility access is permission-gated by macOS and is never bypassed.
- The API key is stored in Keychain and is never written to preferences or logs.
- General clipboard access occurs only during explicit fallback actions.
- The only production network destination is the fixed OpenAI Responses endpoint.
- Diagnostics contain fixed labels, counts, booleans, version, and time—not
  selected text, clipboard values, application names, or document metadata.
