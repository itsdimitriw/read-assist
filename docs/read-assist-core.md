# ReadAssistCore

`ReadAssistCore` is the reusable, Foundation-only layer behind Read Assist. It
contains bounded input validation, exact selected-word context, a small
explanation-client protocol, OpenAI Responses transport, and streaming parsing.
It does not access Accessibility, the clipboard, Keychain, SwiftUI, or AppKit.

## Swift Package dependency

Add the public `v0.5.0` tag to a Swift package:

```swift
dependencies: [
    .package(url: "https://github.com/ai-nuke/read-assist.git", exact: "0.5.0")
]
```

Then add the product to a target:

```swift
.product(name: "ReadAssistCore", package: "read-assist")
```

The complete, runnable integration is in
[`Examples/ReadAssistCoreDemo`](../Examples/ReadAssistCoreDemo). It is a
separate Swift package so it does not depend on the macOS app target.

From the repository root, resolve the tagged package and run the deterministic
demo:

```sh
cd Examples/ReadAssistCoreDemo
swift package resolve   # the only network operation: fetch v0.5.0
swift run
```

The demo uses synthetic source text and an injected `FakeExplanationClient`.
It prints both word and passage requests, accumulated streaming updates, and
the final answer. It does not create a `LunaClient`, read an API key, or make
an HTTP request. After the dependency is cached, the following can be used for
a repeat run that only uses the checked-in `Package.resolved` revision:

```sh
swift run --disable-automatic-resolution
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
async callback. Inject that client into your own coordinator, as the example
injects `FakeExplanationClient`:

```swift
struct Reader<Client: ExplanationClient> {
    let client: Client

    func explain(_ request: ReadingRequest, apiKey: String) async throws -> String {
        try await client.explain(request, apiKey: apiKey) { partial in
            print(partial) // update UI state here
        }
    }
}

let reader = Reader(client: LunaClient())
let answer = try await reader.explain(request, apiKey: keyFromSecureStorage)
```

For tests, previews, and offline development, inject a client that conforms to
`ExplanationClient` instead. The demo's fake is deliberately deterministic and
ignores its `apiKey` argument. Applications are responsible for retrieving
credentials from secure storage and obtaining clear user consent before
sending text.

If a test needs to exercise the real client without reaching the network,
construct `LunaClient(session:)` with a `URLSession` whose custom
`URLProtocol` returns a synthetic Responses SSE stream. The production
initializer is intentionally safer: it uses an ephemeral session, rejects
redirects, targets the fixed OpenAI Responses endpoint, and does not expose
endpoint configuration.

## Stability

The library is in an early release. Public API may evolve before version 1.0;
use tagged releases and review the changelog when upgrading.
