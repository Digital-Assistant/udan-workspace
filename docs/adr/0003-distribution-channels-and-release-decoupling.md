# 0003. Support three client distribution channels and decouple releases

- **Status:** accepted
- **Date:** 2026-12-14
- **Deciders:** project owner
- **Repositories affected:** this workspace, Server, Client, SDK

## Context

UDAN ships one backend (`Digital-Assistant-Server`) and two frontend artifacts (`Digital_Assistant_Client` and
`@udan/digital-assistant-sdk`). The SDK reaches users through three separate channels with different upgrade speeds:

| Channel | Who controls the upgrade | How long old versions live |
|---|---|---|
| Browser extension (Chrome today; Firefox, Edge and Safari planned) | Each browser store's review queue, then gradual auto-update | Days to weeks, separately per store. Safari review and App Store packaging is the slowest |
| Host page loading the built Client by `<script>` from the UDAN-hosted static site | UDAN, at deploy time. Host pages never reference the SDK directly; they load the latest Client build, which embeds the latest SDK | Minutes (plus caches), and every host page updates at once |
| Host app pinning `@udan/digital-assistant-sdk` on npm | The host app's owner | Indefinitely. UDAN cannot force an upgrade |

Because the Server and its callers never deploy together, the Server must serve several client and SDK versions at
once. Once host apps pin the SDK on npm, waiting for traffic from an old version to reach zero is no longer a safe
retirement signal.

## Decision

1. **Decouple Server and client releases.** The Server stays backward-compatible across active callers using
   expand-and-contract changes and a CI OpenAPI breaking-change gate ([Server ADR 0006][server-adr-0006]). Callers
   follow the tolerant-reader rule and send client identity headers ([Server client contract][client-contract]).
2. **Protect the hosted Client `<script>` with TEST-before-PROD, not versioned URLs.** Every host page loads the
   latest Client build, so a broken build affects all host pages at once. Every PROD release must pass TEST first.
3. **Support npm pinning with a written support window.** The SDK's public npm API and wire behavior are long-lived
   contracts. Old SDK minors retire on a published schedule with advance notice rather than waiting for zero traffic
   ([Server client contract, Support window][support-window]).
4. **Account for multi-store lag in extension releases.** Never assume all extension users update on deploy day; each
   browser store reviews and rolls out updates on its own schedule.

## Alternatives considered

| Alternative | Why it was rejected |
|---|---|
| Lockstep deploys of Server and clients | Impossible for store-reviewed extensions and third-party npm consumers |
| Versioned `<script>` URLs for host pages | Adds URL and asset lifecycle overhead; TEST-before-PROD protects hosted pages without pinning host markup |
| Retire old API behavior only when traffic hits zero | Indefinite npm pins mean old versions may never drop to zero |
| Drop npm pinning support | Conflicts with [ADR 0001](0001-keep-separate-repos.md), which keeps the SDK an independent npm package |

## Consequences

### Positive

- Each repository keeps an independent release schedule without breaking live callers.
- Engineers and AI agents across all three repositories share one clear model of rollout blast radius and version
  lifetime.
- Retirement of deprecated endpoints and old SDK minors follows an explicit, predictable policy.

### Negative and trade-offs

- The Server cannot remove or reshape live response fields or endpoints in one deploy; breaking changes need
  deprecation windows or versioned routes.
- A regression in the hosted Client bundle hits all script-tag host pages immediately unless caught in TEST.
- The SDK must guard its public npm surface as a compatibility contract alongside the Server's HTTP contract.

[client-contract]: https://github.com/Digital-Assistant/Digital-Assistant-Server/blob/dev/docs/api/client-contract.md
[support-window]: https://github.com/Digital-Assistant/Digital-Assistant-Server/blob/dev/docs/api/client-contract.md#support-window
[server-adr-0006]: https://github.com/Digital-Assistant/Digital-Assistant-Server/blob/dev/docs/adr/0006-gate-breaking-api-changes-and-stop-repair-in-production.md
