# infra/review — App Review Account Runbook

Seeds and verifies the Apple App Review account and sample rooms on an existing Synapse homeserver (no extra server or Docker stack).

- `seed.py`: idempotently creates the reviewer account (`REVIEW_USER`, default `halo-review`), four sample accounts (`halo-review-sample`, `-maya`, `-leo`, `-ines`), and four sample rooms tagged with `one.mbm.halo.review_sample` (direct chat, group chat with photo/reply/reaction, sticker pack room, empty encrypted room). Every account signs out at the end.
- `check.py`: signs in as the reviewer via `.well-known`, syncs, asserts every sample room and message is visible, signs out, and verifies no device remains.

## Setup & `seed.py` → `check.py` workflow
1. **Configure credentials (outside the repo):**
   ```bash
   cp infra/review/review.env.example ~/.config/halo-dev/review.env
   chmod 600 ~/.config/halo-dev/review.env
   ```
   *(Or point `HALO_REVIEW_ENV` at another gitignored file.)* Fill in:
   - `REVIEW_SERVER`: server name (`example.org`, resolved via `/.well-known/matrix/client`) or base URL (`REVIEW_SERVER_NAME` only if different from host).
   - `REVIEW_ADMIN_TOKEN` (Synapse admin token — required if MAS/OIDC sits in front of Synapse) **or** `REVIEW_REGISTRATION_SECRET`.
   - `REVIEW_USER`: leave `REVIEW_PASSWORD` and `REVIEW_SAMPLE_PASSWORD` empty so `seed.py` generates and writes them back to `review.env` only (mode `600`, never printed).
2. **Dry-run plan (no network calls):**
   ```bash
   infra/review/seed.py --dry-run
   ```
3. **Seed (idempotent; exit `0` done, `1` failed, `2` missing settings):**
   ```bash
   infra/review/seed.py
   ```
4. **Verify (re-run after every server upgrade and on submission day):**
   ```bash
   infra/review/check.py
   ```
   Expect one line per room and `ok ... signed out, no device left` (exit `0`).
5. **Manual sanity check:** sign in once on a clean install of Halo as `REVIEW_USER`.
6. **Keep available during review:** keep the homeserver, `.well-known`, and TLS valid; do not deactivate, lock, rate-limit out, or rotate `REVIEW_USER`'s password while a build is in review.
7. **App Store Connect → App Review Information:** mark sign-in required, paste `REVIEW_USER` and `REVIEW_PASSWORD` from `review.env` (never into the repo), and include instructions to enter `<REVIEW_SERVER>` on the sign-in screen (no in-app sign-up; report/block are in the message menu and Room info; support: `halo@mbm.one`).

## Cleanup after release
When no review is pending, deactivate `@halo-review:<server>` and the four `halo-review-*` accounts via `POST /_synapse/admin/v1/deactivate/<user_id>` (`{"erase": true}`), then delete their empty rooms via `DELETE /_synapse/admin/v2/rooms/<room_id>` (find them with `GET /_synapse/admin/v1/rooms?search_term=sample`).

## Unit tests
```bash
python3 scripts/test_review.py
```
