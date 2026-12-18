# 0005. Try SDK changes fast in the Client, and ship only npm releases to PROD

- **Status:** accepted
- **Date:** 2026-12-18
- **Deciders:** project owner
- **Repositories affected:** this workspace, Client, SDK

## Context

The Client takes the SDK from npm at an exact version ([ADR 0001](0001-keep-separate-repos.md),
[ADR 0003](0003-distribution-channels-and-release-decoupling.md)). That keeps releases independent, but it had a
cost: to try one SDK change inside the Client, you had to release the SDK to npm first and then bump the Client's
pin. The workspace said "There is no local linking" and offered no faster path.

Two facts shape the fix:

- The Client has no PROD build workflow. PROD ships a build made in CI on `dev`, promoted through the Client's
  `release-store.yml` with `tier=prod`. The build records the SDK it embeds in `build-info.json`.
- The SDK publishes to npm through staged publishing with maintainer approval. The trusted publisher in use names
  the GitHub environment `production`, which allows only `main`.

A faster loop must not weaken the PROD boundary: a PROD release has to stay an exact, signed, non-prerelease SDK
from `registry.npmjs.org`.

## Decision

Three loops, from fastest to slowest, and one guard.

1. **Loop 1: local alias.** In the Client, `UDAN_SDK_PATH=<SDK checkout>` makes webpack resolve the SDK from that
   checkout. It works only for development builds and `npm start`. A production or `qa` build, or any build with
   `CI` set, fails with a message when it is set. `package.json` and `package-lock.json` never change.
2. **Loop 2: CI tarball.** `./udan sdk try <tgz|--run ID|--pr N>` installs the `sdk-tarball` that the SDK's CI
   built into the Client with `--no-save`. `./udan sdk reset` restores the pinned SDK and `./udan sdk status` shows
   what is installed. Nothing is committed.
3. **Loop 3: npm `dev` prerelease.** A maintainer dispatches the SDK's `release-and-sync.yml` from `dev`. It
   publishes `<next>-dev.<run>.<sha7>` under the dist-tag `dev` with provenance, as a staged publish that a
   maintainer must accept, in the GitHub environment `npm-prerelease` (deployment branch `dev` only, with its own
   npm trusted publisher). A Client PR may pin that exact version for TEST only.

**The PROD guard.** The Client script `scripts/ci/check-sdk-pin.sh` fails unless the SDK is an exact,
non-prerelease version whose `resolved` URL is on `registry.npmjs.org`, `UDAN_SDK_PATH` is unset and (in the PROD
store release) `npm audit signatures` passes. It runs:

- in the Client's `ci.yml` with `--tier test`;
- in `release.yml` (push to `master`) with `--tier prod` on the repository pin;
- in `release-store.yml` with `--tier prod` when `tier=prod`, against the `build-info.json` of the build that is
  shipped, before any upload.

```mermaid
flowchart LR
  E["SDK edit"] --> A["Loop 1: UDAN_SDK_PATH alias, development build only"]
  E --> B["Loop 2: SDK CI sdk-tarball, ./udan sdk try"]
  E --> C["Loop 3: npm prerelease, tag dev, environment npm-prerelease"]
  C --> T["Client PR pins the prerelease, Deploy to TEST"]
  R["SDK release, tag next then latest"] --> P["Client PR pins the release"]
  T -.->|"prerelease pin"| G
  P --> G{"PROD guard: exact, non-prerelease, npmjs, signed"}
  G -->|"pass"| S["PROD store release"]
  G -->|"fail"| X["Release refused"]
```

The tiers side by side are in [Release and environments](../release-and-environments.md). The Client side is
[Client ADR 0002][client-adr] and the SDK side is [SDK ADR 0007][sdk-adr]; both are in those repositories' ADR
indexes. This decision does not change ADR 0003 or the SDK's branch and release model.

## Alternatives considered

| Alternative | Why it was rejected |
|---|---|
| `npm link` or `yalc` | Puts a link or a file path into the Client's install, which is easy to commit by mistake, and lets shared libraries such as React load twice. The alias deduplicates them and changes no committed file |
| A local Verdaccio registry | Another service to run and keep in sync for a loop that the alias and the tarball already cover |
| GitHub Packages as a second registry | A second source of the SDK, which the PROD guard would then have to allow. It also needs a token to install |
| An unstaged trusted publisher for prereleases | Drops the maintainer approval that staged publishing gives, for a package that other teams pin |
| Allowing `dev` in the SDK `production` environment | Blurs the PROD boundary: the same environment would then publish both `latest` and prereleases |

## Consequences

### Positive

- An SDK change can be tried in the Client in minutes (loops 1 and 2) or on the TEST extension (loop 3) without an
  SDK release.
- The PROD guard fails closed, in the same CI that ships the build, so a prerelease or non-npm pin cannot reach the
  Chrome Web Store by mistake.
- Committed Client code still takes the SDK from npm at an exact version, so ADR 0001 and ADR 0003 stand.

### Negative and trade-offs

- The owner must create the `npm-prerelease` environment and the second npm trusted publisher once (an unused
  trusted publisher expires after 2 days, so create it right before the first dispatch). Until then loop 3 is
  unavailable; loops 1 and 2 are not affected.
- Prereleases appear on npm under the tag `dev`. Hosts that install a bare `@dev` get unreleased code, by their own
  choice.
- The guard reads `build-info.json` and the repository pin. A build that bypasses `package-extension.sh` has no
  record to check, so that script stays the one way to package a PROD build.

[client-adr]: https://github.com/Digital-Assistant/Digital_Assistant_Client/blob/dev/docs/adr/README.md
[sdk-adr]: https://github.com/Digital-Assistant/Digital-Assistant-SDK/blob/dev/docs/adr/README.md
