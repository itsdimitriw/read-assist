# Security policy

## Reporting a vulnerability

Please do not disclose a suspected vulnerability in a public issue. Use
GitHub's private vulnerability reporting feature for this repository. If that
feature is unavailable, open a public issue containing no sensitive details
and ask the maintainer for a private reporting channel.

Include the affected version, macOS version, reproduction conditions, expected
impact, and whether the issue involves Accessibility, clipboard data, Keychain,
network requests, or local Services invocation. Never include a real API key or
private reading material.

We aim to acknowledge a report within three business days. A remediation and
disclosure timeline depends on severity and reproducibility.

## Scope

Security-sensitive boundaries include:

- OpenAI API-key storage in macOS Keychain
- selected-text and clipboard capture
- macOS Accessibility permissions
- macOS Services and global shortcut invocation
- outbound HTTPS requests and streaming response parsing
- release signing and distribution

The current source-build archive is ad-hoc signed and is not notarized. This is
a distribution limitation, not a claim that Gatekeeper protections are bypassed.
