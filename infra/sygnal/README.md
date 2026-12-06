# infra/sygnal — Halo APNs Push Gateway

Custom APNs pushkin ([halo_pushkin.py](halo_pushkin.py)) packaged on top of `matrixdotorg/sygnal:v0.15.1` ([Dockerfile](Dockerfile)).

## Pushkin invariants
- **Count-only pushes** (no `event_id` and no `room_id`) become silent background pushes (`{"aps": {"content-available": 1}}`, `apns-push-type: background`, `apns-priority: 5`) so iOS wakes Halo to reconcile via sync without touching the badge.
- **Event pushes** stay alert pushes (`apns-push-type: alert`, `apns-priority: 10`) with `aps.mutable-content = 1`, `event_id`, and `room_id` so the NSE fetches the event via the SDK and recomputes the badge locally.
- **`aps.badge` and server counts** (`unread_count`, `missed_calls`, `counts`) are unconditionally stripped from every payload.
- **Twisted/asyncio warning:** override payload, push type, and priority only — never bypass Sygnal's `_send_notification` bridge to `aioapns` (awaiting `aioapns` directly inside Twisted breaks every send).

## Unit tests
```bash
python3 -m unittest discover -s infra/sygnal -p "test_*.py" -v
```

## Build & secret configuration
```bash
docker build -t halo-sygnal:v0.15.1 infra/sygnal
```
1. Copy [sygnal.yaml.example](sygnal.yaml.example) outside the repository and fill in `key_id`, `team_id`, `keyfile` (`/secrets/AuthKey_<KEYID>.p8`), and `platform` (`sandbox` for Xcode Debug builds, `production` for TestFlight / App Store).
2. Mount the rendered `sygnal.yaml` and APNs `.p8` key read-only under `/secrets` in the container. Never commit `sygnal.yaml` or `.p8` keys to the repository.
3. For local dev push testing, see [../dev/README.md](../dev/README.md) (`infra/dev/sygnal-config.sh` + `--profile push`).
