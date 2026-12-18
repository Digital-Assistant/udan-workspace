# Cross-platform verification

The UDAN local setup now targets Linux, macOS and Windows through WSL 2. Only Linux has been run. This page gives
you the context and the checklist to verify it on a Mac or on Windows.

Run each command and report the first failure with its output.

## Decisions

- **macOS:** Homebrew prerequisites are required (`brew install bash coreutils jq`). The core scripts carry small
  portability fixes, so nobody has to put `gnubin` on `PATH`.
- **Windows:** WSL 2 only. Clone the workspace inside the WSL filesystem, not under `/mnt/<drive>`. See
  [`windows-setup.md`](windows-setup.md).
- **All systems:** `.gitattributes` enforces LF line endings. `scripts/seed-dev-env.mjs` seeds the local env files
  of the Client and the SDK.

## What was fixed

Stock macOS ships Bash 3.2, BSD tools and LibreSSL. It has no `timeout`. The table lists the gaps in the public
repositories and how each one is handled.

| Where | Gap on macOS | Handling |
| --- | --- | --- |
| `udan`, `scripts/check.sh`, `scripts/check-unknown-repos.sh` | Bash 4 syntax (`declare -A`, `mapfile`) fails under Bash 3.2 | Require `brew install bash`, so `#!/usr/bin/env bash` finds Bash 5 |
| `scripts/infra-certs.sh` | GNU `date -d` made `cert_valid_for()` fail, so dev certificates were regenerated on every `./udan up infra` | Fixed: it uses `openssl x509 -checkend` |
| `scripts/test-udan.sh`, `scripts/test-infra-env-certs.sh`, `scripts/test-check-realms.sh` | GNU `stat -c` and `sed -i` fail on BSD tools | Fixed: portable `file_mode` and `sed_inplace` helpers |
| `scripts/fix-line-endings.sh` | `sed -i` fails on BSD `sed` | Fixed: it rewrites through a temporary file |
| Server `pre-flight-check.sh` | No `timeout` command, so the check failed at once | Fixed: it uses `timeout`, falls back to `gtimeout`, and prints an install hint when neither exists |

## What already works

- `port_in_use` in `udan` falls back from `ss` to `/dev/tcp/127.0.0.1/<port>`.
- `readlink -f` works on macOS 12.3 and later.
- Every infrastructure image publishes a `linux/arm64` build, so Apple Silicon needs no emulation.
- The Docker VM needs 6 to 8 GB of RAM for Elasticsearch and the rest of the stack.

## Checklist: macOS

Start from a clean clone of the workspace.

1. Run `brew install bash coreutils jq`. Run `bash --version` and confirm major version 5 or later.
2. Run `./udan doctor`. It must not fail on a missing tool or a Bash syntax error.
3. Run `./udan up infra`, then run it a second time. The second run must not regenerate the certificates.
4. Run `./scripts/test-udan.sh`.
5. Run `./scripts/test-infra-env-certs.sh`.
6. Run `./scripts/test-check-realms.sh`.
7. Run `node scripts/seed-dev-env.mjs` twice. The second run must change no file.
8. In the Server repository, run `./pre-flight-check.sh` with the infrastructure up. It must pass with `gtimeout`
   from `coreutils`.

## Checklist: Windows (WSL 2)

Run every command inside the WSL terminal.

1. Clone the workspace inside the WSL filesystem. Confirm that the files have LF line endings.
2. If JDK 21, Node 22 or `jq` is missing, run `scripts/setup-wsl-toolchain.sh`. Try it on x86_64 and on arm64 if
   you can.
3. Run `./udan bootstrap`.
4. Run `./udan up infra`, then run it a second time. The second run must not regenerate the certificates.
5. Run `./udan doctor`.
6. Run `./scripts/test-udan.sh`, `./scripts/test-infra-env-certs.sh` and `./scripts/test-check-realms.sh`.
7. Run `node scripts/seed-dev-env.mjs` twice. The second run must change no file.
8. Load the Client build folder in Windows Chrome as an unpacked extension. The steps are in
   [`windows-setup.md`](windows-setup.md).

## Out of scope

- CI scripts under the Client and SDK `scripts/ci/` folders. They target Ubuntu runners. On a Mac they work when
  the `coreutils` `gnubin` directory is on `PATH`.
- A PowerShell wrapper and any workflow that runs the workspace from `/mnt/<drive>`. It is slow and breaks file
  watchers.
- Tests on a real Mac or a real Windows machine inside the change that added this page. Your run is that test.
