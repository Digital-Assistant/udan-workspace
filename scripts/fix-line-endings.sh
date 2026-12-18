#!/usr/bin/env bash
# Convert CRLF line endings to LF in tracked text files.
# Usage: scripts/fix-line-endings.sh [--check] [DIR_OR_FILE...]
#   --check        list the files that have CRLF and exit 1 when there are any; change nothing
#   DIR_OR_FILE    a git checkout or a file to fix (default: the workspace and every git checkout in it)
# Why: a Windows editor or `git config core.autocrlf true` can leave CRLF in shell scripts. Bash then fails with
# "bad interpreter" or "$'\r': command not found". Files that end in .cmd or .bat keep CRLF on purpose.
# Works with GNU and BSD tools: it rewrites each file through a temporary file, with no in-place sed.
# Needs: bash, git, grep, awk, mktemp.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CR=$'\r'

check_only=0
targets=()
while (( $# > 0 )); do
  case "$1" in
    --check)
      check_only=1
      shift
      ;;
    -h | --help)
      sed -n '2,9p' "${BASH_SOURCE[0]}"
      exit 0
      ;;
    -*)
      echo "unknown argument: $1" >&2
      exit 2
      ;;
    *)
      targets+=("$1")
      shift
      ;;
  esac
done

if (( ${#targets[@]} == 0 )); then
  targets=("$ROOT")
  for d in "$ROOT"/*/; do
    if [[ -e "${d}.git" ]]; then
      targets+=("${d%/}")
    fi
  done
fi

tmp="$(mktemp "${TMPDIR:-/tmp}/udan-eol.XXXXXX")"
trap 'rm -f "$tmp"' EXIT

found=0
fixed=0

# Rewrite one file: drop the CR before each LF. Copy back with cat so the mode and the inode stay.
fix_file() {
  local f="$1"
  case "$f" in
    *.cmd | *.bat | *.CMD | *.BAT) return 0 ;;
  esac
  [[ -f "$f" && ! -L "$f" ]] || return 0
  # -I skips binary files. -q stops at the first match. Only a CR before a line end counts, so the
  # detection agrees with the fix below (a lone CR inside a line is left alone).
  if ! grep -I -q "${CR}\$" "$f" 2>/dev/null; then
    return 0
  fi
  found=$((found + 1))
  if (( check_only == 1 )); then
    echo "CRLF: $f"
    return 0
  fi
  # Keep the end of the file as it was: add a final newline only when the file already had one.
  local trail=0
  if [[ -z "$(tail -c 1 "$f")" ]]; then
    trail=1
  fi
  awk -v trail="$trail" 'NR > 1 { printf "\n" } { sub(/\r$/, ""); printf "%s", $0 } END { if (trail == 1) printf "\n" }' "$f" >"$tmp"
  cat "$tmp" >"$f"
  fixed=$((fixed + 1))
  echo "fixed: $f"
}

for t in "${targets[@]}"; do
  if [[ -f "$t" ]]; then
    fix_file "$t"
  elif [[ -d "$t" ]]; then
    if ! git -C "$t" rev-parse --git-dir >/dev/null 2>&1; then
      echo "skip: $t is not a git checkout" >&2
      continue
    fi
    # Tracked files only, so ignored build output and node_modules stay untouched.
    # The workspace root lists its own files; nested checkouts are ignored there and get their own pass.
    while IFS= read -r -d '' rel; do
      fix_file "$t/$rel"
    done < <(git -C "$t" ls-files -z)
  else
    echo "skip: $t does not exist" >&2
  fi
done

if (( check_only == 1 )); then
  if (( found > 0 )); then
    echo "FAIL: $found file(s) have CRLF. Run scripts/fix-line-endings.sh to fix them." >&2
    exit 1
  fi
  echo "OK: no CRLF found."
  exit 0
fi

echo "Done: $fixed file(s) converted to LF."
if (( fixed > 0 )); then
  echo "Run 'git status' to review. Run 'git add --renormalize .' if Git still shows changes."
fi
