# QR sign-in on Halo iOS

**Status: approved and implemented.** Level 3 in [FEATURE_WORKFLOW.md](../development/FEATURE_WORKFLOW.md) (E2EE, sign-in).
The decision is ADR-0047 in [ARCHITECTURE_RATIONALE.md](../ARCHITECTURE_RATIONALE.md).

## Problem

Adding a device takes a password (or the browser) and then the recovery key. A device that is already signed in can do both: it approves
the new one and hands over the encryption secrets, so the new device starts out verified and with the message backup on.

## Confirmed (SDK commit `b93751e93`, Synapse 1.165.0, MAS 1.29.0)

| Fact | Consequence |
|---|---|
| The sign-in is an OAuth device authorization grant | Works only on servers that sign in through MAS. Password-only servers can't offer it. |
| `isLoginWithQrCodeSupported` needs OAuth and the `org.matrix.msc4108` flag; Synapse has it off by default | The server's admin must set `experimental_features.msc4108_enabled`. The MAS dev stack turns it on. |
| The FFI's `generate` makes MSC4108 codes only | The successor, MSC4388, waits for an SDK upgrade. |
| A code shown by a signed-in device names its server; one shown by a new device doesn't | Scanning on the new device needs no address. Showing a code there needs a server first, to host the exchange. |
| The approving device must hold all cross-signing secrets (`MissingSecretsBackup`) | An unverified device can't approve, nor a verified one still missing keys; each has its own message. |
| The new device gets its token *before* the secrets | An attempt that ends in between leaves a signed-in, unverified device on the account. |
| The approval page's address comes from the new device | It is untrusted input. |
| MAS 1.29.0 sends no link with the code filled in and ignores one in the address | The person types the new device's code on the page. Other servers may fill it in, so the screens explain both. |
| Synapse drops the exchange 60 s after the code is made; messages in between don't extend it (measured) | Scanning, digits, approval and keys must all fit. The screens say so before the start. Signing in to the server's page first makes it feasible. |
| The approval page uses the browser's sign-in, which can be another account | The new device then isn't on this account; the error says to switch accounts there. |
| The approval page also asks "I confirm this is my device" | A second check that Halo doesn't have to add. |

## Flows

| | New device (signed out) | Signed-in device (Settings → Devices → Link a device) |
|---|---|---|
| **A** | Scans | Shows the code, then asks for the two digits |
| **B** | Shows the code (after its server is chosen), then asks for the two digits | Scans |

The side that scanned shows two digits; the side that showed the code asks for them. The signed-in device then opens the server's
approval page in the system sign-in sheet, where the person enters (or compares) the code the new device shows and approves.

## State machine

`starting → showing code → enter digits | show digits → waiting for approval → syncing keys → done`, and from every state `failed(reason)`
or `cancelled`. The new device's `SessionCoordinator` gets a `.linking` state. It becomes `.ready` only after `wait()` returned **and** the
session is in the Keychain. Every attempt has a generation; a late callback of an older one is dropped.

## Invariants

1. **All or nothing.** If anything fails or is cancelled after the token arrived, the new device is signed out on the server and its store
   erased. Nobody ends up signed in but unverified through this path.
2. **The two digits are never skipped** or filled in. A wrong entry ends the attempt; a new one starts with a new code.
3. **Codes are read only by Halo's in-app scanner.** No link or notification can start an approval, so one can't be sent to somebody.
4. **The approval page must be HTTPS and on the origin the account's own server names** in its OAuth metadata (plain HTTP only in Debug, for
   the dev stack). Otherwise the attempt is refused.
5. **The signed-in side warns before it starts:** only link a device you have in front of you. Approving gives full access.
6. **Nothing is logged or stored:** not the code, the digits, the user code or the page's address.
7. **An account already on this device** is refused like in any other sign-in (ADR-0031).

## Modules

- `HaloDomain`: `QRSignInPort` (new device), `DeviceLinkPort` (signed-in device), the progress and failure types, the approval page rule.
- `HaloApplication`: `SessionCoordinator` gains the linking path; `DeviceLinkCoordinator` drives an approval.
- `HaloMatrixAdapter`: both ports over the SDK handlers, and the only mapping of their errors.
- `HaloDesignSystem`/features: code view (Core Image), scanner (AVFoundation), sign-in and Devices screens. No new dependency.
- The camera permission text also names scanning a code. The camera image is read on the device and not kept.

## Failure handling

Expired, declined, cancelled, wrong digits, not a Halo/Matrix code, wrong kind of code, unsupported server, unverified approver and no
connection each get their own sentence in `HaloErrorCopy`. Where the server doesn't offer it, the sign-in and Devices screens say that it
needs MAS with QR sign-in turned on. Password, browser and recovery key sign-in stay as they are.

## Tests

Core tests with fakes for every transition, cancellation after the token, late callbacks and the approval page rule. A contract test runs
two real `MatrixSessionPort`s against the MAS stack with `msc4108_enabled`, in both directions, and checks that the new device is verified.
Another draws a code and reads it back through the scanner's decoder. Not covered: the camera itself (needs two physical devices) and the
server-side sign-out after a failed attempt (the SDK refuses to revoke over the dev stack's plain HTTP).

## Known limit

If the app is killed between the token and the Keychain, the server may keep a device that nobody uses, as with browser sign-in. It shows in
Settings → Devices.

## Rejected

- **Falling back to the password inside the QR flow:** hides that the server doesn't support it.
- **Keeping a half-finished sign-in and asking for the recovery key:** a third state to explain; the ordinary sign-in already does that.
- **Opening codes from the system camera:** needs a link that anyone could send (invariant 3).
- **VisionKit's scanner:** not available on every supported device.
