# Conformance files

iOS and web each have their own code for these rules. The files hold inputs and the result both must give, one case per line.

| File | Rules | iOS (writes and checks) | Web (checks) |
| --- | --- | --- | --- |
| `read_state_v1.json`, `app_badge_v1.json` | Unread state and app badge ([UNREAD_STATE.md](../matrix/UNREAD_STATE.md)) | `ReadStateConformanceTests` | `readStateConformance.test.ts` |
| `interactive_v1.json` | Lists, expenses, wheels, cards, dice and points notices | `InteractiveConformanceTests` | `interactiveConformance.test.ts` |
| `badge_v1.json` | Badges and awards ([DESIGN.md](../badge/DESIGN.md)) | `BadgeConformanceTests` | `badgeConformance.test.ts` |

Points ledgers have theirs in `docs/coin/conformance`, effects in `docs/effects/experience/conformance`. Polls have none: the
Matrix SDK counts the votes on iOS.

When a rule changes, change iOS, write the files again, then fix the web client until its tests pass:

```bash
HALO_WRITE_VECTORS=1 swift test --package-path ios/Packages/HaloCore --filter Conformance
```
