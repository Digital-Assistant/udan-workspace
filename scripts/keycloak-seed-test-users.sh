#!/usr/bin/env bash
# Create or refresh the LOCAL test users and the test sign-in client in the local Keycloak. Idempotent: run it as
# often as you like; ./udan up infra runs it after Keycloak is ready.
# Usage: scripts/keycloak-seed-test-users.sh [--base-url URL] [--dry-run]
#   --base-url URL  Keycloak base URL (default http://127.0.0.1:8080, or UDAN_KEYCLOAK_URL). Only localhost,
#                   127.0.0.1 and [::1] are accepted: these are dev-only accounts with a public password.
#   --dry-run       read the current state and print what would change; change nothing
# In each realm (UDAN, UDAN-Plugin) it ensures:
#   client  udan-local-test  public, direct access grants only (password sign-in for scripts and agents), no secret
#   user    local-tester     realm role "user"
#   user    local-admin      realm roles "user" and "admin"
# In UDAN-Plugin it also brings an existing udan-extension client up to the realm file: the redirect URIs and web
# origins in infra/keycloak/realms/udan-plugin-realm.json are added when missing. It only adds; ids added through
# the admin API stay. A realm import seeds only a fresh Keycloak, so without this an older volume keeps old values.
# Both users get LOCAL_TEST_PASSWORD from infra/.env (falls back to infra/.env.example), re-applied on every run.
# Admin login: KEYCLOAK_ADMIN and KEYCLOAK_ADMIN_PASSWORD from infra/.env. The password goes to curl on stdin and
# the token through a mode-600 header file; neither is printed or put on a command line.
# Needs: bash, curl, jq. Exit codes: 0 ok, 1 Keycloak/admin call failed or .env incomplete, 2 bad arguments.
set -euo pipefail

ROOT="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/.." && pwd -P)"
# shellcheck source=scripts/lib/dotenv.sh
source "$ROOT/scripts/lib/dotenv.sh"

REALMS=(UDAN UDAN-Plugin)
CLIENT_ID="udan-local-test"
base="${UDAN_KEYCLOAK_URL:-http://127.0.0.1:8080}"
dry=0

die() { echo "error: $1" >&2; exit "${2:-1}"; }
while (( $# )); do
  case "$1" in
    --base-url) base="${2:?--base-url needs a value}"; shift 2 ;;
    --dry-run) dry=1; shift ;;
    -h | --help) sed -n '2,19p' "${BASH_SOURCE[0]}"; exit 0 ;;
    *) die "unknown argument: $1" 2 ;;
  esac
done
base="${base%/}"
[[ "$base" =~ ^https?://(localhost|127\.0\.0\.1|\[::1\])(:[0-9]+)?$ ]] \
  || die "refusing $base: the test users are for a LOCAL Keycloak only" 2
command -v curl >/dev/null 2>&1 || die "curl not installed"
command -v jq >/dev/null 2>&1 || die "jq not installed"

# env_get NAME: the value in infra/.env, else in infra/.env.example (so an older .env still works).
env_get() {
  local v
  v="$(dotenv_get "$ROOT/infra/.env" "$1" 2>/dev/null)" && [[ -n "$v" ]] && { printf '%s' "$v"; return 0; }
  dotenv_get "$ROOT/infra/.env.example" "$1" 2>/dev/null || true
}
admin_user="$(env_get KEYCLOAK_ADMIN)"
admin_pass="$(env_get KEYCLOAK_ADMIN_PASSWORD)"
test_pass="$(env_get LOCAL_TEST_PASSWORD)"
[[ -n "$admin_user" && -n "$admin_pass" ]] || die "KEYCLOAK_ADMIN / KEYCLOAK_ADMIN_PASSWORD missing in infra/.env"
[[ -n "$test_pass" ]] || die "LOCAL_TEST_PASSWORD missing in infra/.env and infra/.env.example"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
hdr="$tmp/hdr"
urlenc() { printf '%s' "$1" | jq -sRr @uri; }

# Admin token into a mode-600 header file.
resp="$(printf 'grant_type=password&client_id=admin-cli&username=%s&password=%s' "$(urlenc "$admin_user")" "$(urlenc "$admin_pass")" \
  | curl -s -m 15 -H 'Content-Type: application/x-www-form-urlencoded' --data-binary @- \
    "$base/realms/master/protocol/openid-connect/token" 2>/dev/null || true)"
token="$(jq -r '.access_token // empty' <<<"$resp" 2>/dev/null || true)"
[[ -n "$token" ]] || die "Keycloak admin login failed at $base (is Keycloak up, and do KEYCLOAK_ADMIN/KEYCLOAK_ADMIN_PASSWORD match its volume?)"
(umask 077; printf 'Authorization: Bearer %s\n' "$token" >"$hdr")
unset token resp admin_pass

# kc <method> <path> [json]: admin API call; prints the body; fails on HTTP >= 400.
kc() {
  local m="$1" p="$2" body="${3:-}" out code
  local args=(-s -m 20 -X "$m" -H "@$hdr" -o "$tmp/out" -w '%{http_code}')
  if [[ -n "$body" ]]; then
    # The body (it can hold the password) goes through a mode-600 file, never a command line.
    (umask 077; printf '%s' "$body" >"$tmp/body")
    args+=(-H 'Content-Type: application/json' --data-binary "@$tmp/body")
  fi
  code="$(curl "${args[@]}" "$base/admin/realms$p" 2>/dev/null || true)"
  out="$(cat "$tmp/out" 2>/dev/null || true)"
  if [[ ! "$code" =~ ^2 ]]; then die "$m $p answered HTTP ${code:-000}: ${out:0:200}"; fi
  printf '%s' "$out"
}
act() { if (( dry )); then echo "would: $*"; else echo "      $*"; fi; }

seed_client() {
  local realm="$1" id
  id="$(kc GET "/$realm/clients?clientId=$CLIENT_ID" | jq -r '.[0].id // empty')"
  if [[ -n "$id" ]]; then
    act "$realm: client $CLIENT_ID present"
    return 0
  fi
  act "$realm: create client $CLIENT_ID"
  (( dry )) || kc POST "/$realm/clients" "$(jq -n --arg c "$CLIENT_ID" \
    '{clientId:$c, enabled:true, publicClient:true, directAccessGrantsEnabled:true, standardFlowEnabled:false,
      implicitFlowEnabled:false, serviceAccountsEnabled:false, redirectUris:[]}')" >/dev/null
}

# seed_user <realm> <username> <role>...
seed_user() {
  local realm="$1" name="$2" id role rid have
  shift 2
  local rep
  rep="$(jq -n --arg u "$name" '{username:$u, enabled:true, emailVerified:true, email:($u + "@example.invalid"),
    firstName:"Local", lastName:$u, requiredActions:[]}')"
  id="$(kc GET "/$realm/users?username=$(urlenc "$name")&exact=true" | jq -r '.[0].id // empty')"
  if [[ -z "$id" ]]; then
    act "$realm: create user $name"
    (( dry )) && return 0
    kc POST "/$realm/users" "$rep" >/dev/null
    id="$(kc GET "/$realm/users?username=$(urlenc "$name")&exact=true" | jq -r '.[0].id')"
  else
    act "$realm: refresh user $name"
    (( dry )) || kc PUT "/$realm/users/$id" "$rep" >/dev/null
  fi
  (( dry )) && return 0
  kc PUT "/$realm/users/$id/reset-password" "$(jq -n --arg p "$test_pass" '{type:"password", value:$p, temporary:false}')" >/dev/null
  have="$(kc GET "/$realm/users/$id/role-mappings/realm" | jq -r '.[].name')"
  for role in "$@"; do
    grep -qx "$role" <<<"$have" && continue
    rid="$(kc GET "/$realm/roles/$role" | jq -c '{id, name}')"
    act "$realm: $name gets role $role"
    kc POST "/$realm/users/$id/role-mappings/realm" "[$rid]" >/dev/null
  done
}

# sync_extension_client: add the realm file's redirect URIs and web origins to the running udan-extension client.
# Without its web origin Keycloak sends no CORS header on the token answer and the extension cannot sign in.
sync_extension_client() {
  local realm="UDAN-Plugin" client="udan-extension" file="$ROOT/infra/keycloak/realms/udan-plugin-realm.json"
  local want cur id merged added
  [[ -f "$file" ]] || { echo "      $realm: $file not found; $client not checked"; return 0; }
  want="$(jq -c --arg c "$client" '.clients[] | select(.clientId == $c)
    | {redirectUris: (.redirectUris // []), webOrigins: (.webOrigins // [])}' "$file")"
  [[ -n "$want" ]] || return 0
  cur="$(kc GET "/$realm/clients?clientId=$client" | jq -c '.[0] // empty')"
  if [[ -z "$cur" ]]; then
    act "$realm: client $client absent (a fresh realm import creates it); not changed"
    return 0
  fi
  id="$(jq -r '.id' <<<"$cur")"
  merged="$(jq -c --argjson w "$want" '.redirectUris = ((.redirectUris // []) + ($w.redirectUris - (.redirectUris // [])))
    | .webOrigins = ((.webOrigins // []) + ($w.webOrigins - (.webOrigins // [])))' <<<"$cur")"
  added="$(jq -nr --argjson a "$cur" --argjson b "$merged" \
    '(($b.redirectUris - ($a.redirectUris // [])) + ($b.webOrigins - ($a.webOrigins // []))) | join(", ")')"
  if [[ -z "$added" ]]; then
    act "$realm: client $client up to date"
    return 0
  fi
  act "$realm: client $client gets $added"
  (( dry )) || kc PUT "/$realm/clients/$id" "$merged" >/dev/null
}

echo "Seeding local test users at $base (dry-run: $dry)"
for realm in "${REALMS[@]}"; do
  seed_client "$realm"
  seed_user "$realm" local-tester user
  seed_user "$realm" local-admin user admin
done
sync_extension_client
echo "Local test users ready. Sign in with client $CLIENT_ID; get a token with: ./udan token"
