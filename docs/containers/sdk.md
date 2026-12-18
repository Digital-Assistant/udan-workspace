# SDK

This page says what the SDK is and how it connects to the other parts. It is for an engineer who works across
repositories. The SDK's internals are in its own repository; this page links to them.

## Role

The SDK is a browser library, published to npm as `@udan/digital-assistant-sdk`. It records and replays click and
hover sequences, keeps its state in one Redux store, and calls the Server through an HTTP client that adds the
bearer token and the `UDAN-Realm` header.

The SDK reaches users through three channels ([ADR 0003](../adr/0003-distribution-channels-and-release-decoupling.md)):

- Embedded in the **Client browser extension** (days to weeks of per-store rollout lag).
- Embedded in the **UDAN-hosted Client `<script>` bundle** (host pages load the latest built Client, never the SDK
  directly; all host pages update at once).
- Pinned directly from **npm by a host app** (the host app controls upgrades, so old SDK versions live indefinitely).

Third parties can build their own interface on the SDK, which is why it stays a separate repository
([ADR 0001](../adr/0001-keep-separate-repos.md)).

## Interfaces

| Interface | Value |
|---|---|
| Package | `@udan/digital-assistant-sdk` on npm, ESM and CommonJS bundles in `dist/` |
| npm tags | `latest`: a release, promoted after the Client passes TEST. `next`: a release candidate. `dev`: a prerelease `<next>-dev.<run>.<sha7>`, for trying a change in the Client on TEST; never shipped to PROD |
| Trying a change in the Client | `UDAN_SDK_PATH` (development builds), `./udan sdk try` with the CI `sdk-tarball`, or the `dev` prerelease ([ADR 0005](../adr/0005-sdk-dev-loop-and-npm-only-prod.md)) |
| Host page globals | `UDAPluginSDK`, `UDAGlobalConfig`, `UDAAuthConfig`, `UDAAuthDataConfig` |
| Required settings | `realm` and `clientId`; without them the SDK sends no request |
| Token | A token the host passes with `setAuthToken` wins; otherwise Keycloak `check-sso` in a web page, when enabled |
| Server calls | REST under `/api` with a bearer token and the `UDAN-Realm` header |

## How it connects

This diagram shows the SDK's three distribution hosts and the services it calls.

```mermaid
flowchart LR
    EXT["Client (browser extension)"] -->|embeds, passes token| SDK["SDK"]
    HOST["Host page (hosted Client script)"] -->|embeds via Client| SDK
    NPM["Host app (pinned npm SDK)"] -->|"UDAPluginSDK(config)"| SDK
    SDK -->|"REST /api, bearer, UDAN-Realm"| SRV["Server"]
    SDK -.->|"check-sso, web page only"| KC["Keycloak"]
```

## Where to read more

| Topic | SDK page |
|---|---|
| What the SDK is, how to build it | [`README.md`][readme] |
| Host page setup, runtime keys, load order | [`USAGE.md`][usage] |
| Map of the code and one request end to end | [`docs/architecture/overview.md`][arch] |
| Decisions (build-time config, branches and releases, authentication, `dist/` in CI) | [`docs/adr/README.md`][adr] |
| Releases and promotion on npm | [`RELEASE_PROCESS.md`][release] |
| Rules for AI agents | [`AGENTS.md`][agents] |

Cross-repository pages in this workspace: [authentication](../flows/auth-oidc.md),
[record a sequence](../flows/record-sequence.md), [search](../flows/search.md), [Client](client.md).

[readme]: https://github.com/Digital-Assistant/Digital-Assistant-SDK/blob/dev/README.md
[usage]: https://github.com/Digital-Assistant/Digital-Assistant-SDK/blob/dev/USAGE.md
[arch]: https://github.com/Digital-Assistant/Digital-Assistant-SDK/blob/dev/docs/architecture/overview.md
[adr]: https://github.com/Digital-Assistant/Digital-Assistant-SDK/blob/dev/docs/adr/README.md
[release]: https://github.com/Digital-Assistant/Digital-Assistant-SDK/blob/dev/RELEASE_PROCESS.md
[agents]: https://github.com/Digital-Assistant/Digital-Assistant-SDK/blob/dev/AGENTS.md
