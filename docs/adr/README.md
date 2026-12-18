# Decision records

This folder holds the decisions that bind more than one UDAN repository. A decision about one component lives in
that component's repository: see the Server's [`docs/adr/`][server-adr] and the SDK's [`docs/adr/`][sdk-adr].

Start a new record from [`0000-template.md`](0000-template.md). Name it `NNNN-short-title.md` with the next free
number, and add it to the table below in the same change.

| Number | Title | Status | Summary |
|---|---|---|---|
| [0000](0000-template.md) | Template | n/a | Starting point for new records |
| [0001](0001-keep-separate-repos.md) | Keep the Server, the Client and the SDK in separate repositories | accepted | The SDK stays a plain npm dependency of the Client |
| [0002](0002-workspace-meta-repository.md) | One workspace repository for cross-repository docs and local infrastructure | accepted | Repositories stay self-contained; the workspace adds the cross-repository layer |
| [0003](0003-distribution-channels-and-release-decoupling.md) | Support three client distribution channels and decouple releases | accepted | Extensions lag per store, hosted Client scripts update all at once, npm SDK pins live indefinitely |
| [0004](0004-extension-sign-in-across-browsers.md) | Let the extension's token request reach Keycloak in every browser | proposed | Keycloak web origin per id for Chromium, host access for Firefox, a spike for Safari |
| [0005](0005-sdk-dev-loop-and-npm-only-prod.md) | Try SDK changes fast in the Client, and ship only npm releases to PROD | accepted | Three SDK dev loops (local alias, CI tarball, npm `dev` prerelease for TEST) and a CI guard: PROD ships an exact, signed, non-prerelease SDK from npmjs |

[server-adr]: https://github.com/Digital-Assistant/Digital-Assistant-Server/blob/dev/docs/adr/README.md
[sdk-adr]: https://github.com/Digital-Assistant/Digital-Assistant-SDK/blob/dev/docs/adr/README.md
