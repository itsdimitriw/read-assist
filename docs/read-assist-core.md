# ReadAssistCore

`ReadAssistCore` is the reusable, Foundation-only layer behind Read Assist. It
contains bounded input validation, exact selected-word context, a small
explanation-client protocol, OpenAI Responses transport, and streaming parsing.
It does not access Accessibility, the clipboard, Keychain, SwiftUI, or AppKit.

## Swift Package dependency

After this repository has a public URL and tagged release, add it to a package:

```swift
dependencies: [
    .package(url: "https://github.com/OWNER/read-assist.git", from: "0.4.2")
]
```

Then add the product to a target:

```swift
.product(name: "ReadAssistCore", package: "read-assist")
```

## Construct a request

```swift
import ReadAssistCore

let source = "She would not countenance the proposal."
let selected = WordToken.tokenize(source).first { $0.word == "countenance" }
let request = try ReadingRequest(
    source: source,
    mode: .word,
    token: selected
)
```

For passage mode, omit the token:

```swift
let request = try ReadingRequest(source: source, mode: .passage)
```

`LunaClient` implements `ExplanationClient` and streams partial text through an
async callback. Applications are responsible for retrieving credentials from
secure storage and obtaining clear user consent before sending text.

The transport intentionally uses an ephemeral URL session, rejects redirects,
targets the fixed OpenAI Responses endpoint, and does not expose endpoint
configuration in production. Tests can inject a custom `URLSession`.

## Stability

The library is in an early release. Public API may evolve before version 1.0;
use tagged releases and review the changelog when upgrading.
