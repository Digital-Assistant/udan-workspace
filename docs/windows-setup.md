# Windows setup (WSL 2)

On Windows, run the whole workspace inside WSL 2 and clone it into the Linux filesystem. Nothing runs natively
in Windows. This page is for a developer who sets up the local stack on a Windows machine.

## Requirements

| Tool | Setting |
|---|---|
| Windows | 10 (version 2004 or later) or 11, with WSL 2 enabled |
| Linux distro | Any WSL 2 distro. Check with `wsl -l -v`: the `VERSION` column must say `2` |
| Docker | Docker Desktop with Settings > Resources > WSL integration turned on for your distro, or Docker Engine installed in the distro (see [Docker Engine inside WSL](#docker-engine-inside-wsl)) |
| Docker memory | 8 GB for the WSL 2 VM (see [Elasticsearch runs out of memory](#elasticsearch-runs-out-of-memory)) |
| VS Code | With the Remote - WSL extension (optional, recommended) |
| Browser | Chrome, to load the unpacked Client extension |

The tools for building the repositories (JDK 21, Node 22, `jq`, `git`, `curl`, `openssl`) live in the distro. The
[toolchain script](#first-run) installs the first three into `~/.local/udan`. It checks only its own folder, not
the distro's packages, so skip it if your distro already has them.

## Docker Engine inside WSL

Docker Desktop is not required. You can install Docker Engine in the distro instead. These commands are for
Ubuntu; for another distro, see the Docker Engine install page for it.

1. Check that systemd is on: `/etc/wsl.conf` must hold `systemd=true` under `[boot]`. New Ubuntu installs have it.
   If you add it, run `wsl --shutdown` in PowerShell and open the distro again.
2. Install Docker Engine and the Compose plugin from Docker's apt repository:

   ```bash
   sudo install -m 0755 -d /etc/apt/keyrings
   sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
   echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] \
     https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo "$VERSION_CODENAME") stable" |
     sudo tee /etc/apt/sources.list.d/docker.list >/dev/null
   sudo apt-get update
   sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
   ```

3. Let your user run Docker without `sudo`, and start it now and at every boot:

   ```bash
   sudo usermod -aG docker "$USER"
   sudo systemctl enable --now docker
   ```

4. Open a new WSL terminal (the group change needs a new login) and run `docker ps`.
5. Keep the distro running when no WSL terminal is open. By default WSL stops a distro 15 seconds after its last
   session ends, and Docker Engine and the whole stack stop with it: Keycloak is then down, and the Client's
   sign-in window cannot load. Turn the idle shutdown off in `%UserProfile%\.wslconfig` on Windows:

   ```ini
   [general]
   instanceIdleTimeout=-1
   ```

   Then run `wsl --shutdown` in PowerShell and open the distro again. The containers start again by themselves.
   Docker Desktop users do not need this: Docker Desktop keeps its own VM running.

WSL forwards the published ports to the Windows host, so Windows programs reach the stack on `localhost` as they do
with Docker Desktop.

## Put the WSL disk on another drive

The distro's disk is on `C:` by default. To keep the clone in the Linux filesystem and still use another drive, move
the whole disk. In PowerShell:

```powershell
wsl --shutdown
wsl --manage <distro> --move D:\wsl\<distro>
```

If the move stops with an error, check whether `ext4.vhdx` already arrived in the target folder. When it did, and
`wsl -d <distro>` now fails, register the disk where it is under a new name, then make that name the default:

```powershell
wsl --import-in-place <new-name> D:\wsl\<distro>\ext4.vhdx
wsl --set-default <new-name>
```

A distro registered this way signs in as `root`. Add your user to `/etc/wsl.conf`, then run
`wsl --terminate <new-name>`:

```ini
[user]
default=<user>
```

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

### A script fails with `Permission denied`

Symptoms: `./scripts/<name>.sh: Permission denied`, and `git diff --summary` shows `mode change 100755 => 100644`.
A Windows program that saved the file through `\\wsl.localhost\...` wrote it again without the executable bit.

Fix: `chmod +x <file>`. To stop it from coming back, edit with VS Code Remote - WSL or an editor inside WSL.

### Windows programs do not start from WSL

Symptoms: `code .` or `explorer.exe .` fails with `cannot execute binary file: Exec format error`, and tools that
open a browser or copy to the clipboard (for example `gh auth login`) cannot. `/proc/sys/fs/binfmt_misc/` holds
only `register` and `status`: with systemd on, systemd mounts a new `binfmt_misc` over the one where WSL
registered `WSLInterop`, the handler that runs Windows programs. A file in `/etc/binfmt.d/` does not help, because
WSL turns `systemd-binfmt` off.

Fix: add a service that registers the handler at every boot.

```bash
sudo tee /etc/systemd/system/wsl-interop.service >/dev/null <<'EOF'
[Unit]
Description=Register the WSL interop handler so Windows programs run from WSL
After=proc-sys-fs-binfmt_misc.automount proc-sys-fs-binfmt_misc.mount

[Service]
Type=oneshot
ExecStart=/bin/sh -c '[ -e /proc/sys/fs/binfmt_misc/WSLInterop ] || echo ":WSLInterop:M::MZ::/init:PF" > /proc/sys/fs/binfmt_misc/register'
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
EOF
sudo systemctl enable wsl-interop.service
```

Then run `wsl --terminate <distro>` in PowerShell, open a new WSL terminal and run `cmd.exe /c ver`. Until it is
fixed, open the URL that `gh auth login` prints in a Windows browser yourself.

### Docker is not found in WSL

Symptoms: `docker: command not found`, or `./udan doctor` reports that Docker is down.

With Docker Desktop:

1. Start Docker Desktop on Windows.
2. Open Settings > Resources > WSL integration and turn on your distro. Choose Apply and restart.
3. Open a new WSL terminal and run `docker ps`.

With [Docker Engine inside WSL](#docker-engine-inside-wsl): if the stack stops whenever you close the last WSL
terminal, set `instanceIdleTimeout=-1` (step 5 there). Otherwise run `sudo systemctl start docker`. If `docker ps` says
`permission denied` on the socket, your user is not in the `docker` group yet: run the `usermod` step and open a new
WSL terminal.

### `scripts/check.sh` fails the Mermaid check

Symptoms: `FAIL mermaid`, with `error while loading shared libraries: libnspr4.so` in the output. The headless
Chrome that renders the diagrams needs libraries that a WSL distro does not ship. On Ubuntu 24.04:

```bash
sudo apt-get install -y libnss3 libnspr4 libatk1.0-0t64 libatk-bridge2.0-0t64 libcups2t64 libxkbcommon0 \
  libxcomposite1 libxdamage1 libxfixes3 libxrandr2 libgbm1 libpango-1.0-0 libcairo2 libasound2t64
```

`check.sh` skips `shellcheck` and `gitleaks` when they are missing. Install them to run every check:
`sudo apt-get install -y shellcheck gitleaks`.

### Elasticsearch runs out of memory

Symptoms: the `elasticsearch-local` container restarts or exits with code 137.

WSL 2 uses half of the machine's RAM by default. Set 8 GB in `%UserProfile%\.wslconfig` on Windows:

```ini
[wsl2]
memory=8GB
```

Then run `wsl --shutdown` in PowerShell and start your distro again (and Docker Desktop, if you use it).

### A port is already in use

The stack needs these ports free on the Windows host: 80, 443, 3306, 5432, 8080, 8443, 9200 and 11081. Windows
services such as IIS, a local MySQL or Postgres, or another Docker project often hold them.

1. Find the owner in PowerShell: `netstat -ano | findstr :3306`, then `tasklist /fi "pid eq <pid>"`.
2. Stop that program, then run `./udan up infra` again.

### Keycloak is slow to start the first time

Keycloak needs a minute or more on the first start, longer on a cold Docker VM. `./udan up infra` waits for it
and exits 1 with the last log lines if it does not become ready. Run `./udan up infra` again: running containers
stay as they are. Then run `./udan doctor`. If it still fails, read `docker logs keycloak-local`.
