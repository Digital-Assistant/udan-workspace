# Release and environments: LOCAL, TEST and PROD

This page says how the three tiers differ for the Client and the SDK, and how a change moves from one tier to the
next. It holds facts only. Where a fact is not written down in a repository, the page says "not documented yet"
and does not guess. The decision behind it is [ADR 0005](adr/0005-sdk-dev-loop-and-npm-only-prod.md).

## The Client in each tier

| | LOCAL | TEST | PROD |
|---|---|---|---|
| SDK the Client may use | The local alias `UDAN_SDK_PATH` (development builds only), or a `--no-save` tarball from `./udan sdk try` | From npm, an exact version. A `-dev.` prerelease is allowed | From npm, an exact release version only: not a prerelease, signed, resolved from `registry.npmjs.org` |
| How the Client is built | `npm start` or `build:dev` | The CI `client-zip` of a `dev` build | The same `dev` build, promoted and never rebuilt |
| How it is delivered | Unpacked load in the browser | `Deploy to TEST` prereleases; the TEST store item | The Chrome Web Store PROD item; the hosted `<script>` bundle |
| Backend it talks to | The local stack from `./udan` | The TEST backend | The PROD backend (named by role only: no hostnames in this repository) |
| Who approves | Nobody | The developer | Reviewers on the GitHub environment `production`; npm 2FA for SDK `latest` |
| Guard that runs | None | `check-sdk-pin.sh --tier test` | `check-sdk-pin.sh --tier prod` |
| Rollback | Reload or remove the unpacked extension | `Deploy to TEST` with an older `version`; for the TEST store item not documented yet | Not documented yet |

One Client build serves TEST and PROD: the environment is chosen at runtime, and the extension keeps a separate
sign-in for each ([Client `README.md`, "TEST or PROD at runtime"][client-runtime]).

## The SDK in each tier

| Tier | How the SDK is published or obtained |
|---|---|
| LOCAL | A watch build in the SDK checkout (for `UDAN_SDK_PATH`), or the `sdk-tarball` artifact of an SDK CI run (for `./udan sdk try`) |
| TEST | npm tag `dev` for a prerelease (`<next>-dev.<run>.<sha7>`, staged, accepted by a maintainer, GitHub environment `npm-prerelease`), or tag `next` for a release candidate |
| PROD | npm tag `latest`, after the Client has passed TEST |

## The promotion path

```mermaid
flowchart LR
  C["SDK change"] --> L["LOCAL: alias or ./udan sdk try"]
  L --> T["TEST: dev prerelease or next, Client Deploy to TEST"]
  T --> R["SDK release to latest"]
  R --> G{"PROD guard: exact, non-prerelease, npmjs, signed"}
  G -->|"pass"| P["PROD: promote the same dev build"]
  G -->|"fail"| X["Release refused"]
  T -.->|"prerelease pin"| G
```

## What never happens

- Nobody commits a `file:`, `link:` or tarball pin of the SDK, or a `package.json` or `package-lock.json` change
  that `./udan sdk try` made. The command never edits them.
- A prerelease SDK never ships to PROD. The guard refuses it.
- The Client is never rebuilt between TEST and PROD. PROD promotes the build that passed TEST.
- `UDAN_SDK_PATH` is never set in CI. A production or `qa` build, and any build with `CI` set, fails when it is set.

## Where to read more

| Topic | Page |
|---|---|
| Client build, TEST or PROD at runtime, local testing | [Client `README.md`][client-readme] |
| Client rules for agents, including the SDK pin | [Client `AGENTS.md`][client-agents] |
| Client decisions | [Client ADR index][client-adr] |
| SDK releases, npm tags and promotion | [SDK `RELEASE_PROCESS.md`][sdk-release] |
| SDK rules for agents | [SDK `AGENTS.md`][sdk-agents] |
| SDK decisions | [SDK ADR index][sdk-adr] |

[client-readme]: https://github.com/Digital-Assistant/Digital_Assistant_Client/blob/dev/README.md
[client-runtime]: https://github.com/Digital-Assistant/Digital_Assistant_Client/blob/dev/README.md#test-or-prod-at-runtime
[client-agents]: https://github.com/Digital-Assistant/Digital_Assistant_Client/blob/dev/AGENTS.md
[client-adr]: https://github.com/Digital-Assistant/Digital_Assistant_Client/blob/dev/docs/adr/README.md
[sdk-release]: https://github.com/Digital-Assistant/Digital-Assistant-SDK/blob/dev/RELEASE_PROCESS.md
[sdk-agents]: https://github.com/Digital-Assistant/Digital-Assistant-SDK/blob/dev/AGENTS.md
[sdk-adr]: https://github.com/Digital-Assistant/Digital-Assistant-SDK/blob/dev/docs/adr/README.md
