# ReadAssistCore demo

A runnable consumer of the public `ReadAssistCore` library, pinned to v0.5.0.
Requires macOS 14+ and Swift 6. It demonstrates word tokenization, request
validation, client injection, and accumulated streaming callbacks.

```sh
cd Examples/ReadAssistCoreDemo
swift run
```

Swift fetches the public package on first resolution. The demo itself uses a
deterministic fake client: no API key, paid request, Accessibility permission,
or reading document is needed. Printed answers are fixtures, not generated AI
results. After resolving and building, run the executable directly for a
network-free demonstration:

```sh
.build/debug/ReadAssistCoreDemo
```

See the [integration guide](../../docs/read-assist-core.md) to replace the fake
with a production client and supply your own consent and credential handling.
