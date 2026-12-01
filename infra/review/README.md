# infra/review — the App Review account (D146, M22-8)

App Review signs in to a real homeserver, so Halo needs a reviewer account with something to look at. It lives on the founder's existing
Synapse, no extra server (D146 replaced D143's dedicated one). Two scripts, no compose stack:

- `seed.py` creates the reviewer, four sample accounts and the sample rooms. Run it again at any time: it reuses what exists.
- `check.py` is the M22-8 acceptance: a fresh reviewer signs in through `.well-known`, syncs, sees the rooms and messages, signs out.

What gets created (everything is named as a Halo sample; nothing else on the server is touched):

| Account | Name |
|---|---|
| reviewer (`REVIEW_USER`, default `halo-review`) | App Reviewer |
| `halo-review-sample` | Halo sample |
| `halo-review-maya`, `-leo`, `-ines` | Maya / Leo / Ines (Halo sample) |

| Room | Shows |
|---|---|
| direct chat with Halo sample | a short conversation, unread, listed as a direct chat |
| Weekend trip (Halo sample) | five people, a photo, a reply, a reaction |
| Halo stickers (sample) | a Halo sticker pack, switched on for the reviewer |
| Encrypted notes (sample) | an encrypted room, **empty**: over HTTP the sample accounts have no device keys, so the reviewer writes the first message |

Rooms are found again by the state event `one.mbm.halo.review_sample` (kept in each room with the ids of the events already sent), so a
run that stopped halfway resumes and a re-run never duplicates anything. Every account signs out at the end of a run (no device left).

## Steps for the founder

1. **Settings.** `cp infra/review/review.env.example ~/.config/halo-dev/review.env`, `chmod 600` it (or point `HALO_REVIEW_ENV` at another
   file; `review.env` is gitignored). Fill in:
   - `REVIEW_SERVER`: your server name (`example.org`, found through `https://example.org/.well-known/matrix/client`) or its base URL.
     `REVIEW_SERVER_NAME` only if the Matrix server name differs from the host.
   - `REVIEW_ADMIN_TOKEN` (an admin's access token) **or** `REVIEW_REGISTRATION_SECRET` (`registration_shared_secret` in `homeserver.yaml`;
     with MAS/OIDC in front of Synapse use the admin token). One is enough.
   - `REVIEW_USER`. Leave `REVIEW_PASSWORD` and `REVIEW_SAMPLE_PASSWORD` empty: the seed generates them and writes them back to this file only.
     Passwords, tokens and secrets are never printed.
2. **Plan.** `infra/review/seed.py --dry-run` lists what would be created. It contacts nothing.
3. **Seed.** `infra/review/seed.py`. Exit 0 is done, 1 failed (the message says where), 2 settings missing. Safe to repeat.
4. **Check.** `infra/review/check.py` prints one line per room and `ok ... signed out, no device left`. Exit 0 all seen, 1 something missing.
   Run it again after every server upgrade and on the day you submit.
5. **Also sign in once in the app** on a clean install (the dev build against this server) as the reviewer.
6. **Keep it up** while a build is in review (days to weeks): the server and its `.well-known` must answer, TLS must be valid, and the reviewer account
   must not be deactivated, locked or logged out of all devices by a cleanup job. Don't rotate its password during review. Rate limits: the reviewer
   signs in a few times; if you run a rate-limit proxy, allow it.
7. **App Store Connect, App Review Information.** Sign-in required: yes. User name: the `REVIEW_USER` value (`halo-review`). Password: the
   `REVIEW_PASSWORD` line of `review.env` (paste it into App Store Connect; never into a document in the repository). Notes:
   > Halo is a Matrix client. Enter the server address `<REVIEW_SERVER>` on the sign-in screen, then the user name and password above. The
   > account has a direct chat, a group room with a photo, a reply and a reaction, a sticker pack and an empty encrypted room. Halo has no
   > sign-up: accounts come from the person's Matrix server (guideline 5.1.1(v): deleting an account is done on that server). Report and
   > block are in a message's menu and in Room info; support: halo@mbm.one.

## After release

Remove the samples once the version is out and no review is pending. With the admin token, deactivate each account
(`POST /_synapse/admin/v1/deactivate/@halo-review:<server>` with `{"erase": true}`, and the four `halo-review-*` accounts); their rooms then have no
members and can be deleted through `DELETE /_synapse/admin/v2/rooms/<room id>` (rooms are listed by `GET /_synapse/admin/v1/rooms?search_term=sample`).
Only `halo-review*` accounts and rooms named "(sample)" or tagged `one.mbm.halo.review_sample` are ours. Keep them if the next version will be reviewed.

## Tests

`python3 scripts/test_review.py` (part of `scripts/prepush.sh`): settings parsing, passwords never printed or logged, the sample content, and
seed twice plus check against an in-memory homeserver. Verified by hand 2026-12-01 against the local `infra/dev` Synapse (`REVIEW_SERVER=http://localhost:8008`,
`REVIEW_SERVER_NAME=halo.localhost`, registration secret from its `homeserver.yaml`; both account-creation routes): seed twice (second run created
and sent nothing), check passed, then those accounts were deactivated. It has not been run against the founder's server.
