# Security policy

Halo is an iOS Matrix client. If you think you have found a security vulnerability in it, please tell us privately
so we can fix it before it is made public.

## How to report

Email **halo@mbm.one** with the subject line `Security: <short summary>`. Please do not open a public issue or pull
request for a vulnerability, and do not post details publicly until we have agreed a date.

Please include, as far as you can:

- what you found and why it matters (what an attacker could read, change or do);
- the Halo version or build number and the iOS version, and whether it is a device or the simulator;
- the steps to reproduce it, or a small proof of concept;
- whether the homeserver, another client or a particular account setup is needed;
- how you would like to be credited, if at all.

Please do not include real account passwords, access tokens or recovery keys. Use throwaway accounts. If you need an
encrypted channel, say so in a first message and we will arrange one.

## What to expect

- We aim to acknowledge your report within 5 working days.
- We aim to tell you whether we can reproduce it, and how serious we think it is, within 15 working days.
- We will keep you informed while we fix it, and will tell you when a fixed build is available.
- We ask for a reasonable time to fix before public disclosure, and will agree a date with you. Halo is built by a
  very small team, so these are targets, not guarantees.
- We will credit you in the release notes if you want to be credited.

There is no bug bounty. We are grateful for good-faith reports and will not pursue anyone who tests only their own
accounts and devices, avoids harming other people's data and service, and reports to us first.

## Scope

In scope: the Halo app and its extensions (notification service, share extension, widgets), and the push gateway
configuration and tools in this repository.

Out of scope here:

- **Vulnerabilities in the Matrix Rust SDK or its cryptography** (`matrix-rust-sdk`, `matrix-rust-components-swift`,
  vodozemac). Please report those to the Matrix.org Foundation under its own policy
  (<https://matrix.org/security-disclosure-policy/>) or through the repository's private security advisory form. If you
  are not sure whether an issue is in Halo or in the SDK, send it to us and we will pass it on.
- Vulnerabilities in a homeserver (Synapse, Matrix Authentication Service) or in a third-party service. Please report
  those to the project concerned.
- Findings that need a jailbroken device, physical access to an unlocked phone, or a malicious operating system.

## How we handle dependencies

Dependencies are pinned to exact versions (`scripts/allowed-deps.json`, `ios/SDKVERSION.md`). Before each release, and
whenever the Matrix SDK is bumped, we check the pinned versions against public security advisories with
`scripts/advisory-check.sh`. Engineering rules on logging privacy, storage, TLS, and network boundaries are enforced by
`scripts/check-boundaries.sh`, `scripts/check-tls.sh`, `scripts/log-scan.py`, and `.swiftlint.yml`.
