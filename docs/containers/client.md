# Client

This page says what the Client is and how it connects to the other parts. It is for an engineer who works across
repositories. The Client's internals are in its own repository; this page links to them.

## Role

The Client is UDAN's user-facing browser bundle. It ships through two channels
([ADR 0003](../adr/0003-distribution-channels-and-release-decoupling.md)):

- **Browser extension** (Manifest V3; Chrome today, Firefox, Edge and Safari planned): holds the panel users see,
  content scripts and background worker. Store review queues and auto-updates roll out changes over days to weeks per
  store. How its sign-in reaches Keycloak in each browser is open in
  [ADR 0004](../adr/0004-extension-sign-in-across-browsers.md).
- **Hosted `<script>` bundle:** host pages load the latest built Client directly from the UDAN-hosted static site.
  Every host page updates at once on deploy, so TEST-before-PROD is the safeguard rather than versioned URLs.

The recording, playback and API logic come from the SDK, which the Client takes from npm at an exact version. Nothing
local is committed: to try an SDK change, a development build can resolve the SDK from a local checkout
(`UDAN_SDK_PATH`) and `./udan sdk try` installs an SDK CI tarball. A PROD release must ship a non-prerelease SDK
from npm, and the Client CI guard `check-sdk-pin.sh` enforces it
([ADR 0005](../adr/0005-sdk-dev-loop-and-npm-only-prod.md),
[LOCAL, TEST and PROD](../release-and-environments.md)).

## Interfaces

| Interface | Value |
|---|---|
| SDK dependency | `@udan/digital-assistant-sdk`, exact version in `package.json`; a `-dev.` prerelease only for TEST |
| Build settings | `environments/<build>.env`, schema in `environments/env.example`; public values only |
| Sign-in | In the background worker: Keycloak authorization code + PKCE on the public client `udan-extension` |
| Server calls | Through the SDK, with a bearer token and the `UDAN-Realm` header |
| Stored sign-in | `chrome.storage.local`, one set each for TEST and PROD: `udaUserData-<env>` (session), `udanKeycloakTokens-<env>` (tokens) |
| Extension origin | `chrome-extension://<extension-id>`; the Server's CORS settings must allow it |

## How it connects

This diagram shows the Client's parts and the services they call.

```mermaid
flowchart LR
    PANEL["Panel in the host page"] -->|access token only| SDKP["SDK copy in the page"]
    WORKER["Background worker"] -->|"PKCE sign-in, refresh, logout"| KC["Keycloak, realm UDAN-Plugin"]
    WORKER -->|"session calls"| SRV["Server /api"]
    SDKP -->|"REST, bearer, UDAN-Realm"| SRV
    PANEL <-->|page events| CS["Content script"]
    CS <-->|"fixed actions only"| WORKER
```

The refresh token stays in the worker. The panel gets the short-lived access token only and asks the worker to
renew it.

One build serves TEST and PROD, chosen at runtime. The worker keeps a session and tokens for each of the two, and
runs its work for both in one queue, so tabs on different environments do not share a sign-in
([Client ADR 0009][state]).

Any script on a host page can send page events, so the content script checks them: each event maps to fixed worker
actions and has a checked shape, and a sign-in request needs a real click on the panel. A page can still request the
access token. All message names are in one file, `src/messaging/contract.ts` ([Client ADR 0006][messages]).

## Where to read more

| Topic | Client page |
|---|---|
| Build, build settings, TEST or PROD at runtime, loading the extension | [`README.md`][readme] |
| Sign-in paths, where tokens live, CORS needs | [`README.md`, "Sign-in and where the config lives"][signin] |
| Entry points, panel folders, background worker parts | [`docs/architecture/overview.md`][architecture] |
| Import rules between the panel folders | [Client ADR 0008][modules] |
| Testing a change against a local stack | [`README.md`, "Testing a change locally"][test] |
| Rules for AI agents, the public-repository rule | [`AGENTS.md`][agents] |

Cross-repository pages in this workspace: [authentication](../flows/auth-oidc.md), [SDK](sdk.md).

[readme]: https://github.com/Digital-Assistant/Digital_Assistant_Client/blob/dev/README.md
[signin]: https://github.com/Digital-Assistant/Digital_Assistant_Client/blob/dev/README.md#sign-in-and-where-the-config-lives
[test]: https://github.com/Digital-Assistant/Digital_Assistant_Client/blob/dev/README.md#testing-a-change-locally
[messages]: https://github.com/Digital-Assistant/Digital_Assistant_Client/blob/dev/docs/adr/0006-one-message-contract.md
[architecture]: https://github.com/Digital-Assistant/Digital_Assistant_Client/blob/dev/docs/architecture/overview.md
[modules]: https://github.com/Digital-Assistant/Digital_Assistant_Client/blob/dev/docs/adr/0008-panel-module-structure.md
[state]: https://github.com/Digital-Assistant/Digital_Assistant_Client/blob/dev/docs/adr/0009-state-ownership.md
[agents]: https://github.com/Digital-Assistant/Digital_Assistant_Client/blob/dev/AGENTS.md
