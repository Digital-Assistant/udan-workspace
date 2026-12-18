# Keycloak realms (dev only)

Keycloak imports these files at start (`--import-realm`, mounted at `/opt/keycloak/data/import`). An import only
seeds a fresh Keycloak: a realm that already exists in the database is skipped. To pick up a change, wipe the
Keycloak data or change the running realm through the admin API.

| File | Realm | Clients in the file |
|---|---|---|
| `udan-realm.json` | `UDAN` | `backend-service` (confidential, service accounts) |
| `udan-plugin-realm.json` | `UDAN-Plugin` | `backend-service` (confidential, no service accounts), `udan-extension` (public, PKCE S256) |

Keycloak adds its own built-in clients (`account`, `account-console`, `admin-cli`, `broker`,
`realm-management`, `security-admin-console`), default client scopes, roles and signing keys at import. The files
hold no users, no email server, no identity providers and no keys. The `master` realm is not shipped: Keycloak
creates it with its defaults and the admin user from `KEYCLOAK_ADMIN` and `KEYCLOAK_ADMIN_PASSWORD`.

`udan-extension` redirects to `https://lcnkfnijlogkgifbfhkcnmndhabnloco.chromiumapp.org/*`, the extension id that
the Client's `manifest.json` key pins for unpacked builds. Its web origin is `chrome-extension://<the same id>`:
the extension's worker posts to the token endpoint from that origin without a host permission for Keycloak, so
without it Keycloak sends no `Access-Control-Allow-Origin`, Chrome drops the tokens and the panel says "Could not
reach the sign-in service". Add other ids, as a redirect URI and a web origin each, through the admin API.
The web origin only works for browsers whose extension origin is fixed (Chromium); other browsers are open in
[ADR 0004](../../../docs/adr/README.md).

An existing Keycloak volume does not re-import the realm, so `./udan up infra` also brings `udan-extension` up to
this file: `scripts/keycloak-seed-test-users.sh` adds its missing redirect URIs and web origins through the admin
API. It only adds, so ids you added yourself stay.

## Dev secret

These values are for local development only. Never use them on a shared or public server.

| Variable | Dev value | Where it is used |
|---|---|---|
| `KC_BACKEND_SERVICE_SECRET` | `dev-only-backend-service-secret-change-me` | `secret` of `backend-service` in both realms |

The value is written literally in both JSON files and must equal the default in `infra/.env.example`.
`scripts/check-realms.sh` checks both. After the Server's cutover to this workspace, the Server reads the secret
from the `backend-service` client of `udan-realm.json` (its `sync-credentials.sh`), so a literal value keeps that
working.

To use another value, change it in both JSON files and in `infra/.env`, then re-import on a fresh Keycloak.

## Local test users

The realm files hold no users (`scripts/check-realms.sh` enforces it, and an import only seeds a fresh Keycloak).
The local test users are created through the admin API instead, so they also appear on an existing volume:
`./udan up infra` runs `scripts/keycloak-seed-test-users.sh` after Keycloak is ready. The script is idempotent, accepts
only a local Keycloak URL, and a failure only warns. Run it by hand any time:
`scripts/keycloak-seed-test-users.sh [--dry-run]`.

| Realm | Object | Settings |
|---|---|---|
| `UDAN`, `UDAN-Plugin` | Client `udan-local-test` | Public, "Direct access grants" only, no secret, no redirect URIs |
| `UDAN`, `UDAN-Plugin` | User `local-tester` | Email verified, permanent password, realm role `user` |
| `UDAN`, `UDAN-Plugin` | User `local-admin` | Email verified, permanent password, realm roles `user` and `admin` |

Realm role `user` is what the Server's `GET /api/users/me` requires; without it the Server answers 403.

| Variable | Dev value | Where it is used |
|---|---|---|
| `LOCAL_TEST_PASSWORD` | `dev-only-local-test-change-me` | Password of both users in both realms. Re-applied on every seed run |

The value is dev-only and public like `KC_BACKEND_SERVICE_SECRET`. The variable is optional: an older
`infra/.env` without it uses the default in `infra/.env.example`. To change it, edit `infra/.env` and run the script
again.

**Agents and scripts: use `./udan token`, never read `infra/.env`.** It prints one bearer token and nothing else:

```bash
TOKEN="$(./udan token)"                      # realm UDAN, user local-tester
TOKEN="$(./udan token --realm UDAN-Plugin --user local-admin)"
curl -H "Authorization: Bearer $TOKEN" -H 'UDAN-Realm: UDAN' 'http://localhost:11081/api/status/all'
```

`./udan doctor` checks that `local-tester` can sign in to each realm. `./udan clean` deletes the users with all other
data, and the next `./udan up infra` creates them again. These accounts exist only on the local stack: never create
them on a shared, TEST or PROD Keycloak.

## Service accounts

`backend-service` has service accounts (the client-credentials grant) in `UDAN` only. The Server's pre-flight
check and `./udan doctor` request a client-credentials token there. In `UDAN-Plugin` nothing uses that grant, so
it is off, as in the original realm export. `scripts/check-realms.sh` checks both settings.

## Test users

There are none. Create a local test user through the admin console or the admin API after start.
