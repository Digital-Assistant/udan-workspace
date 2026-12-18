# AGENTS.md - UDAN workspace

Entry point for AI agents started in the workspace root. This file explains how the UDAN repositories fit
together. Each repository has its own `AGENTS.md`: read the one for the repository you change.

**Each repository is self-contained.** It has its own `AGENTS.md`, `CONTRIBUTING.md` and docs, and you can work in
it alone. The workspace docs in [`docs/`](docs/README.md) add the cross-repository picture: overview, flows, data
model, local infrastructure and cross-repository decisions. They never replace a repository's own rules; when the
two differ on a repository's internals, the repository wins.

**If `AGENTS.local.md` exists in the workspace root, read it too.** It holds local rules for this machine and
for any extra repositories. Git ignores it.

## Repositories

| Directory | Role | Stack |
| --- | --- | --- |
| `Digital-Assistant-Server` | Core REST API: click sequences, search, votes, status. Port 11081 | Quarkus, Java 21, Gradle |
| `Digital_Assistant_Client` | Browser extension. Holds the UI code and builds from the npm SDK | TypeScript, webpack |
| `Digital-Assistant-SDK` | Browser SDK, published to npm as `@udan/digital-assistant-sdk` | TypeScript, webpack |

`repos.yaml` lists each repository's URL, branch, and build and run commands. Extra repositories join through
the gitignored `repos.local.yaml`. Never name an extra repository in a tracked file.

## How they connect

- The SDK calls the Server over REST and signs in against Keycloak (OIDC).
- The Server picks the OIDC tenant (realm) from the `UDAN-Realm` request header (`CustomTenantResolver`).
- The Server's REST base path is `/api`, for example `http://localhost:11081/api/search/all`.
- Server data: MariaDB (JDBC, Flyway migrations) and Elasticsearch (Hibernate Search). Keycloak data: Postgres.
- Nginx fronts Keycloak and static assets on local hostnames. The Server runs on the host, not in Docker.
- The Client takes the SDK from npm at an exact version. Nothing local is committed: `UDAN_SDK_PATH` and
  `./udan sdk try` are for local builds only, and CI refuses a PROD release with a prerelease or non-npm SDK.
- How LOCAL, TEST and PROD differ, and how a change is promoted:
  [`docs/release-and-environments.md`](docs/release-and-environments.md).
- The Client signs in from its background worker with PKCE against the `UDAN-Plugin` client `udan-extension`.
  Each extension id needs a redirect URI and a web origin on that client, or the token request fails CORS.
  Firefox, Edge and Safari support is planned: read [ADR 0004](docs/adr/0004-extension-sign-in-across-browsers.md)
  before changing extension sign-in or the realm's extension client.
- Cross-repository docs (overview, flows, data model, local infrastructure) are in [`docs/`](docs/README.md).

## Local stack

Use `./udan` to start, stop and check the local stack: `./udan up infra`, `./udan down`, `./udan status`,
`./udan doctor`. `./udan clean` deletes all local data: ask the owner first. `--dry-run` prints the commands
without running them. See `./udan --help`.

- Local test users `local-tester` and `local-admin` (realms `UDAN` and `UDAN-Plugin`) are created by `./udan up infra`.
  To call the Server as one of them run `./udan token [--realm R] [--user U]`; it prints only a bearer token. Never open
  `infra/.env` to find the password. Details: [`infra/keycloak/realms/README.md`](infra/keycloak/realms/README.md#local-test-users).
- `./udan sdk try <tgz|--run ID|--pr N>`: install a packed SDK (a tarball, or the `sdk-tarball` of an SDK CI run or
  pull request) into the Client with `--no-save`, to try an SDK change.
- `./udan sdk reset`: restore the SDK that the Client pins.
- `./udan sdk status`: show which SDK the Client has installed.
- None of the `sdk` commands edits `package.json` or `package-lock.json`.
- Never create, start, stop or remove containers with raw `docker` or `docker compose` commands.
- Read-only commands are fine: `docker ps`, `docker logs`, `docker inspect`.
- Reason: ad hoc containers skip the network, volumes and credentials that the scripts set up. A half-started
  stack (for example Keycloak without its network) crash-loops.

## Working across repositories

1. Branch from `dev` in every repository. Never push directly to `dev`, `master`, or `main`; only open or merge
   release or back-merge pull requests targeting `master` or `main`, or tag or publish a release, with explicit
   permission from the user.
2. Do not commit, push, or open a pull request unless asked or after receiving explicit permission from the user.
3. Do not merge a pull request on your own. You may merge a pull request (`gh pr merge`) only after taking explicit
   permission from the user for that PR (and confirming `CI Gate` is green and the branch is up to date).
4. Keep each task inside one repository where possible. If a change affects ports, hostnames, realm names or
   environment variable names, list the other repositories it affects in your summary.
5. To test an SDK change in the Client, use `UDAN_SDK_PATH` (development builds), `./udan sdk try`, or an npm
   `-dev.` prerelease for TEST. Never commit a `file:`, `link:`, tarball or prerelease-for-PROD SDK pin. The Client CI
   guard `check-sdk-pin.sh` enforces this. Details: [ADR 0005](docs/adr/0005-sdk-dev-loop-and-npm-only-prod.md),
   [`docs/release-and-environments.md`](docs/release-and-environments.md), and the SDK pin sections of the
   [Client `AGENTS.md`](https://github.com/Digital-Assistant/Digital_Assistant_Client/blob/dev/AGENTS.md) and the
   [SDK `AGENTS.md`](https://github.com/Digital-Assistant/Digital-Assistant-SDK/blob/dev/AGENTS.md).
6. This workspace is public. Never copy content, configuration values or credentials from a repository that is
   not in `repos.yaml` into a tracked file here or into a public repository.

## Agent-agnostic rule

Instructions live in `AGENTS.md` only, so every agent (opencode, Claude Code, Codex, Cursor) and every model gets
the same rules. Do not put content in tool-specific files. `CLAUDE.md` only imports `AGENTS.md` and
`AGENTS.local.md`, because Claude Code does not read `AGENTS.md` by itself. Write every rule that matters in
`AGENTS.md` (or `AGENTS.local.md` for local rules). Tool settings and hooks are extra enforcement, not the only
place.
