# ADR-0026: Notification keywords over the push-rules API

- **Status:** Accepted (ROADMAP M20-14; same rule as ADR-0018 and ADR-0019) · **Date:** 2026-12-01
- **Decision IDs:** D150 · **Validation:** contract test `AdapterContractTests.keywords`

## Context
Settings → Notifications offers the user's own keywords: words that make a message notify and be highlighted (SETTINGS §3,
GLOSSARY "Highlight"). On Matrix they are push rules of kind `content`. AGENTS.md §14 allows direct HTTP only where documented.

## Problem
The pinned SDK's `NotificationSettings` ([VERIFIED] grep of `matrix_sdk_ffi.swift`, package 26.11.17) has `containsKeywordsRules()`
(a yes/no), `getRawPushRules()` (read only), and `setCustomPushRule(ruleId:ruleKind:actions:conditions:)` (no pattern for a `content`
rule, so it can't make a keyword). Nothing deletes a rule. Add and remove can't be built on it.

## Considered alternatives
1. Leave keywords out.
2. Read with `getRawPushRules`, write with `setCustomPushRule`, delete over HTTP. Two paths for one feature, and the write can't carry the pattern.
3. `GET /pushrules/`, `PUT` and `DELETE /pushrules/global/content/{ruleId}` in the adapter, behind `NotificationKeywordsPort`.

## Decision
Option 3, in `MatrixNotificationKeywordsPort` only. The rule ID is the keyword as typed and `pattern` is the same text, as Element
writes them; actions are `notify`, sound `default`, `highlight`. A list shows the `content` rules that are not `default` and are enabled
(so `.m.rule.contains_user_name` is never a keyword). The server's matching applies unchanged: whole words, any capitals; `*` and `?`
are wildcards there, so Halo doesn't accept them in a keyword. The access token comes from the client for each call and goes only to
the account's own homeserver. The SDK's own rule set follows the change with the next sync.

## Rationale
Smallest change that delivers the screen; replaceable behind the port when the SDK gains calls.

## Trade-offs
A third direct-HTTP place to review in security audits. The list is read from the server, not from the SDK's replica, so it is correct
at once but needs a connection.

## Consequences
Contract test adds a keyword, reads it back, checks the rule and a notifying message on the server, removes it and reads it gone.
Encrypted rooms: the server can't match keywords in ciphertext (UNREAD_STATE §9), so a keyword notifies there only where the device
evaluates it (not verified; the screen says it may not notify).

## Verified facts and assumptions
- [VERIFIED] Dev Synapse accepts `PUT /_matrix/client/v3/pushrules/global/content/{ruleId}` with `pattern` and `actions`, lists it in `GET /pushrules/` with `default: false`, matches it case-insensitively, and lists a matching message in `GET /notifications?only=highlight` (`keywords`).
- [VERIFIED] The pinned SDK has no keyword add/list/remove.
