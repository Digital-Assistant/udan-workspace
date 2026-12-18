# Windows setup (WSL 2)

On Windows, run the whole workspace inside WSL 2 and clone it into the Linux filesystem. Nothing runs natively
in Windows. This page is for a developer who sets up the local stack on a Windows machine.

## Requirements

| Tool | Setting |
|---|---|
| Windows | 10 (version 2004 or later) or 11, with WSL 2 enabled |
| Linux distro | Any WSL 2 distro. Check with `wsl -l -v`: the `VERSION` column must say `2` |
| Docker Desktop | Settings > Resources > WSL integration: turn it on for your distro |
| Docker memory | 8 GB for the WSL 2 VM (see [Elasticsearch runs out of memory](#elasticsearch-runs-out-of-memory)) |
| VS Code | With the Remote - WSL extension (optional, recommended) |
| Browser | Chrome, to load the unpacked Client extension |

The tools for building the repositories (JDK 21, Node 22, `jq`, `git`, `curl`, `openssl`) live in the distro. The
[toolchain script](#first-run) installs the first three if you do not have them.

## Clone inside WSL

Clone into your WSL home folder, for example `~/projects/udan-workspace`:

```bash
mkdir -p ~/projects
cd ~/projects
git clone https://github.com/Digital-Assistant/udan-workspace.git
cd udan-workspace
```

Do not clone into `/mnt/<drive>` (a Windows drive mounted in WSL). This setup does not support it:

- `npm ci`, Gradle builds and `git status` run 5 to 20 times slower, because every file access crosses from
  Linux to the Windows filesystem.
- inotify events do not arrive reliably, so webpack watch and Quarkus live reload miss changes.
- File modes and line endings differ, which breaks shell scripts.

To open the folder in VS Code, run `code .` in the WSL terminal. VS Code then runs its server inside WSL.

## First run

Run these steps in the WSL terminal, in the workspace folder.

1. Optional: install JDK 21, Node 22 and `jq` into your home folder. No `sudo` needed. Skip this if you already
   have them.

   ```bash
   scripts/setup-wsl-toolchain.sh
   source ~/.config/udan/env.sh
   ```

2. Clone and build the repositories:

   ```bash
   ./udan bootstrap
   ```

3. Start the shared infrastructure. The first run pulls images and takes several minutes.

   ```bash
   ./udan up infra
   ```

4. Check the result:

   ```bash
   ./udan doctor
   ```

```mermaid
flowchart LR
  A["Clone into ~/projects"] --> B["scripts/setup-wsl-toolchain.sh (optional)"]
  B --> C["./udan bootstrap"]
  C --> D["./udan up infra"]
  D --> E["./udan doctor"]
  E -->|fail| F["Troubleshooting"]
  F --> D
```

The Server and the Client steps after that are the same as on Linux: see the [README](../README.md).

## Load the Client extension in Chrome

Chrome runs on Windows, so it reads the build output through the WSL network share. After
`./udan bootstrap` has built the Client:

1. Open `chrome://extensions` and turn on Developer mode.
2. Choose Load unpacked.
3. Enter this path, with your distro and user name:

   ```text
   \\wsl.localhost\<distro>\home\<user>\projects\udan-workspace\Digital_Assistant_Client\build
   ```

   To find the values, run `wsl -l -v` in PowerShell for `<distro>` and `whoami` in WSL for `<user>`.

After a rebuild, choose Reload on the extension card.

## Troubleshooting

### Scripts fail with a CRLF error

Symptoms: `bad interpreter: /usr/bin/env: 'bash\r'` or `$'\r': command not found`. A Windows editor or Git for
Windows (`core.autocrlf true`) wrote CRLF line endings.

Fix: convert the files to LF, then check Git's view.

```bash
scripts/fix-line-endings.sh
git status
```

Use `scripts/fix-line-endings.sh --check` to list the affected files without changing them. To stop it from coming
back, clone inside WSL and edit with VS Code Remote - WSL.

### Docker is not found in WSL

Symptoms: `docker: command not found`, or `./udan doctor` reports that Docker is down.

1. Start Docker Desktop on Windows.
2. Open Settings > Resources > WSL integration and turn on your distro. Choose Apply and restart.
3. Open a new WSL terminal and run `docker ps`.

### Elasticsearch runs out of memory

Symptoms: the `elasticsearch-local` container restarts or exits with code 137.

WSL 2 uses half of the machine's RAM by default. Set 8 GB in `%UserProfile%\.wslconfig` on Windows:

```ini
[wsl2]
memory=8GB
```

Then run `wsl --shutdown` in PowerShell and start Docker Desktop and your distro again.

### A port is already in use

The stack needs these ports free on the Windows host: 80, 443, 3306, 5432, 8080, 8443, 9200 and 11081. Windows
services such as IIS, a local MySQL or Postgres, or another Docker project often hold them.

1. Find the owner in PowerShell: `netstat -ano | findstr :3306`, then `tasklist /fi "pid eq <pid>"`.
2. Stop that program, then run `./udan up infra` again.

### Keycloak is slow to start the first time

Keycloak needs a minute or more on the first start, longer on a cold Docker VM. `./udan up infra` waits for it
and exits 1 with the last log lines if it does not become ready. Run `./udan up infra` again: running containers
stay as they are. Then run `./udan doctor`. If it still fails, read `docker logs keycloak-local`.
