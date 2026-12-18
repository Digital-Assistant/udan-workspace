# 0004. Let the extension's token request reach Keycloak in every browser

- **Status:** proposed
- **Date:** 2026-12-18
- **Deciders:** owner to fill in
- **Repositories affected:** this workspace, Client; the stack owner's Keycloak scripts (outside this workspace)

## Context

The Client's background worker signs in with authorization code and PKCE against the public Keycloak client
`udan-extension` (realm `UDAN-Plugin`). It opens the sign-in page with `identity.launchWebAuthFlow`, then posts the
code to Keycloak's token endpoint with `fetch`. That `fetch` is a cross-origin request from the extension's own
origin, so it works only if one of these holds:

- the extension has host access to the Keycloak host, which lets the request skip CORS; or
- Keycloak answers with `Access-Control-Allow-Origin` for the extension's origin, which it does only for an origin
  listed in the client's `webOrigins`.

The Client's manifest asks for `identity` and `storage` only. An early local proof signed in without a web origin;
the Client README credits the host access that the content-script matches (`*://*/*`) give. A run on Windows
(WSL 2, 2026-12-18) failed: Keycloak answered 200 without the CORS header, Chrome dropped the tokens and the panel
said "Could not reach the sign-in service". Adding the web origin `chrome-extension://<id>` fixed it. Inferred:
host access from content-script matches is not dependable, and Chrome users can also restrict an extension's site
access. Workspace PR #7 and the stack owner's Keycloak scripts now set that web origin per extension id.

[ADR 0003](0003-distribution-channels-and-release-decoupling.md) plans Firefox, Edge and Safari next to Chrome.
A web origin only helps where the extension's origin is fixed:

| Browser | Extension origin | Fixed? | Redirect URL from `identity.getRedirectURL` |
|---|---|---|---|
| Chrome, Brave, Opera | `chrome-extension://<id>` | Yes, per extension id | `https://<id>.chromiumapp.org/` |
| Edge | `chrome-extension://<id>`, a new id per Edge Add-ons item | Yes | `https://<id>.chromiumapp.org/` (to verify on Edge) |
| Firefox | `moz-extension://<uuid>`, random per install | **No** | `https://<hash>.extensions.allizom.org/`, from the add-on id |
| Safari | `safari-web-extension://<uuid>`, random per install | **No** | None known: to verify whether Safari has `identity.launchWebAuthFlow` at all |

Two more facts shape the choice:

- Every store item has its own id, because store uploads drop the manifest `key`. Each id needs a redirect URI and,
  for Chromium, a web origin in every Keycloak (local, TEST, PROD).
- `scripts/check-realms.sh` and the realm file accept only the pinned dev id and the `chromiumapp.org` pattern.

## Decision

Proposed; the owner decides. Choose the mechanism per browser family:

1. **Chromium browsers (Chrome, Edge, Brave, Opera): keep the Keycloak web origin per extension id** (option A).
   It does not depend on any permission the user can withdraw, and it needs no manifest change.
2. **Firefox: grant host access to the Keycloak host of the build's tier** (option B), in the Firefox manifest only.
   The origin is random per install, so Keycloak cannot list it. Give the add-on a fixed gecko id so its
   redirect URL is stable, and add that `extensions.allizom.org` redirect URI to Keycloak.
3. **Safari: decide after a spike.** If Safari has no `launchWebAuthFlow`, the sign-in flow itself changes, not
   only CORS.
4. **Keep one register of extension ids per browser and tier.** The Keycloak scripts read their id lists from it,
   so a new store item is one register change. The public realm file keeps only the pinned dev id.

## Alternatives considered

| Alternative | Why it was rejected |
|---|---|
| A everywhere: web origin per id | Fails for Firefox and Safari, whose origins are random per install |
| B everywhere: host access to the Keycloak host | Shows an install warning; users can restrict site access in Chrome and revoke host permissions in Firefox; needs a manifest per tier so PROD builds do not list local hosts. Kept as the answer for Firefox only |
| C: `webOrigins: ["*"]` on `udan-extension` | Works in every browser. For a public PKCE client, CORS on the token endpoint guards little, because code and refresh token are useless without the verifier or the token itself. Rejected for now: it reads as a hole in every audit, and the realm check would have to allow it |
| D: the Server exchanges the code for the extension | Works in every browser, because the Server controls its own CORS. Adds a security-sensitive endpoint that the Server must build, run and audit |

## Consequences

### Positive

- Chromium sign-in no longer depends on site-access settings.
- Each browser gets the least-privileged mechanism that works for it.
- New store items become a register change, not a script edit.

### Negative and trade-offs

- Two mechanisms to test: web origins for Chromium, host access for Firefox.
- The Firefox manifest needs a Keycloak host per tier, so the Client build has to template it.
- The realm file, `scripts/check-realms.sh` and the Keycloak scripts must learn the Firefox redirect pattern.
- Safari stays open until the spike.

## Follow-ups when accepted

1. Client: a gecko id and a host permission per tier in `manifest-firefox.json`; update "Firefox is not supported"
   in the Client `AGENTS.md` and README. Manifest changes need the owner's OK.
2. Workspace: `scripts/check-realms.sh` and the realm file accept `https://<hash>.extensions.allizom.org/*`.
3. Keycloak scripts: read ids per browser from the register.
4. A Safari spike: does `launchWebAuthFlow` exist, and if not, which sign-in flow works.
