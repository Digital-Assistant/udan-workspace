#!/usr/bin/env bash
# Install JDK 21 (Temurin), Node 22 and jq for the UDAN workspace in your home folder. No sudo.
# Usage: scripts/setup-wsl-toolchain.sh [--no-bashrc]
#   --no-bashrc   do not add the "source env.sh" line to ~/.bashrc
# Installs to ~/.local/udan and writes ~/.config/udan/env.sh, which sets JAVA_HOME and PATH. The script is for
# Linux, including WSL 2 (x86_64 and aarch64). It is optional: skip it when you already have these tools.
# Run it again at any time: it skips what is installed. Change the versions in the variables below.
# Needs: bash, curl, tar, xz, and sha256sum or shasum.
set -euo pipefail

# Versions. Raise them here, then run the script again.
JDK_VERSION="21.0.5"
JDK_BUILD="11"
NODE_VERSION="22.12.0"
JQ_VERSION="1.7.1"

INSTALL_DIR="${UDAN_TOOLCHAIN_DIR:-$HOME/.local/udan}"
ENV_FILE="${UDAN_ENV_FILE:-$HOME/.config/udan/env.sh}"
BASHRC="$HOME/.bashrc"
MARKER="# UDAN toolchain"

update_bashrc=1
while (( $# > 0 )); do
  case "$1" in
    --no-bashrc)
      update_bashrc=0
      shift
      ;;
    -h | --help)
      sed -n '2,8p' "${BASH_SOURCE[0]}"
      exit 0
      ;;
    *)
      echo "unknown argument: $1" >&2
      exit 2
      ;;
  esac
done

die() {
  echo "FAIL: $*" >&2
  exit 1
}

[[ "$(uname -s)" == "Linux" ]] || die "this script is for Linux and WSL 2. On macOS use Homebrew (see README.md)."

# Map the CPU to each vendor's name for it. Any other CPU stops here with a clear message.
machine="$(uname -m)"
case "$machine" in
  x86_64)
    jdk_arch="x64"
    node_arch="x64"
    jq_asset="jq-linux-amd64"
    ;;
  aarch64 | arm64)
    jdk_arch="aarch64"
    node_arch="arm64"
    jq_asset="jq-linux-arm64"
    ;;
  *)
    die "unsupported CPU architecture '$machine'. Supported: x86_64, aarch64 (arm64). Install JDK 21, Node 22 and jq by hand."
    ;;
esac

for tool in curl tar xz; do
  command -v "$tool" >/dev/null 2>&1 || die "'$tool' not found. Install it with your distro's package manager, then run this script again."
done

sha256_of() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | awk '{print $1}'
  elif command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "$1" | awk '{print $1}'
  else
    die "neither sha256sum nor shasum found."
  fi
}

work="$(mktemp -d "${TMPDIR:-/tmp}/udan-toolchain.XXXXXX")"
trap 'rm -rf "$work"' EXIT

# download URL FILE: fetch a file, fail with the URL when it does not work.
download() {
  echo "  downloading $1"
  curl -fsSL --retry 3 -o "$2" "$1" || die "download failed: $1"
}

# verify FILE EXPECTED_SHA256
verify() {
  local actual
  actual="$(sha256_of "$1")"
  [[ "$actual" == "$2" ]] || die "checksum mismatch for $(basename "$1"): expected $2, got $actual"
}

mkdir -p "$INSTALL_DIR/bin" "$(dirname "$ENV_FILE")"

# --- JDK 21 (Temurin) ---------------------------------------------------------------------------------
jdk_dir="$INSTALL_DIR/jdk-${JDK_VERSION}+${JDK_BUILD}"
if [[ -x "$jdk_dir/bin/java" ]]; then
  echo "JDK ${JDK_VERSION}+${JDK_BUILD}: already installed"
else
  echo "JDK ${JDK_VERSION}+${JDK_BUILD}: installing"
  jdk_file="OpenJDK21U-jdk_${jdk_arch}_linux_hotspot_${JDK_VERSION}_${JDK_BUILD}.tar.gz"
  jdk_url="https://github.com/adoptium/temurin21-binaries/releases/download/jdk-${JDK_VERSION}%2B${JDK_BUILD}/${jdk_file}"
  download "$jdk_url" "$work/$jdk_file"
  download "${jdk_url}.sha256.txt" "$work/$jdk_file.sha256.txt"
  verify "$work/$jdk_file" "$(awk '{print $1; exit}' "$work/$jdk_file.sha256.txt")"
  mkdir -p "$work/jdk"
  tar -xzf "$work/$jdk_file" -C "$work/jdk"
  extracted="$(find "$work/jdk" -mindepth 1 -maxdepth 1 -type d | head -n 1)"
  [[ -n "$extracted" ]] || die "the JDK archive is empty."
  rm -rf "$jdk_dir"
  mv "$extracted" "$jdk_dir"
fi
ln -sfn "$jdk_dir" "$INSTALL_DIR/jdk"

# --- Node 22 ------------------------------------------------------------------------------------------
node_name="node-v${NODE_VERSION}-linux-${node_arch}"
node_dir="$INSTALL_DIR/$node_name"
if [[ -x "$node_dir/bin/node" ]]; then
  echo "Node ${NODE_VERSION}: already installed"
else
  echo "Node ${NODE_VERSION}: installing"
  node_base="https://nodejs.org/dist/v${NODE_VERSION}"
  node_file="${node_name}.tar.xz"
  download "$node_base/$node_file" "$work/$node_file"
  download "$node_base/SHASUMS256.txt" "$work/SHASUMS256.txt"
  node_sum="$(awk -v f="$node_file" '$2 == f {print $1}' "$work/SHASUMS256.txt")"
  [[ -n "$node_sum" ]] || die "no checksum for $node_file in SHASUMS256.txt."
  verify "$work/$node_file" "$node_sum"
  mkdir -p "$work/node"
  tar -xJf "$work/$node_file" -C "$work/node"
  rm -rf "$node_dir"
  mv "$work/node/$node_name" "$node_dir"
fi
ln -sfn "$node_dir" "$INSTALL_DIR/node"

# --- jq -----------------------------------------------------------------------------------------------
if [[ -x "$INSTALL_DIR/bin/jq" ]] && "$INSTALL_DIR/bin/jq" --version 2>/dev/null | grep -q -F "jq-${JQ_VERSION}"; then
  echo "jq ${JQ_VERSION}: already installed"
else
  echo "jq ${JQ_VERSION}: installing ($jq_asset)"
  jq_base="https://github.com/jqlang/jq/releases/download/jq-${JQ_VERSION}"
  download "$jq_base/$jq_asset" "$work/$jq_asset"
  download "$jq_base/sha256sum.txt" "$work/jq-sha256sum.txt"
  jq_sum="$(awk -v f="$jq_asset" '$2 == f {print $1}' "$work/jq-sha256sum.txt")"
  [[ -n "$jq_sum" ]] || die "no checksum for $jq_asset in the jq release."
  verify "$work/$jq_asset" "$jq_sum"
  chmod +x "$work/$jq_asset"
  mv "$work/$jq_asset" "$INSTALL_DIR/bin/jq"
fi

# --- Environment file ---------------------------------------------------------------------------------
cat >"$ENV_FILE" <<EOF
# Written by scripts/setup-wsl-toolchain.sh. Run the script again to refresh it.
export JAVA_HOME="$INSTALL_DIR/jdk"
export PATH="\$JAVA_HOME/bin:$INSTALL_DIR/node/bin:$INSTALL_DIR/bin:\$PATH"
EOF
echo "Wrote $ENV_FILE"

if (( update_bashrc == 1 )); then
  if [[ -f "$BASHRC" ]] && grep -q -F "$MARKER" "$BASHRC"; then
    echo "$BASHRC already loads the toolchain"
  else
    printf '\n%s\n[ -f "%s" ] && . "%s"\n' "$MARKER" "$ENV_FILE" "$ENV_FILE" >>"$BASHRC"
    echo "Added a line to $BASHRC"
  fi
fi

# Check the result in a clean subshell that loads the env file.
echo
echo "Installed versions:"
(
  # shellcheck disable=SC1090
  . "$ENV_FILE"
  java -version 2>&1 | head -n 1
  echo "node $(node --version)"
  jq --version
)
echo
echo "Open a new terminal, or run: source $ENV_FILE"
