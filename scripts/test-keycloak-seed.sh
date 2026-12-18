#!/usr/bin/env bash
# Test for scripts/keycloak-seed-test-users.sh against a fake Keycloak (a stateful fake curl on PATH; no network).
# Covers: creation, idempotent reruns, role mappings, dry-run, the local-only guard, the password never on a
# command line, failures (admin login refused, admin API error) and the udan-extension sync (add-only).
# Usage: scripts/test-keycloak-seed.sh. Needs: bash, jq. Exit code: 0 ok, 1 a case failed, 2 a tool missing.
set -uo pipefail

command -v jq >/dev/null 2>&1 || { echo "test-keycloak-seed: jq not installed" >&2; exit 2; }
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
fails=0
pass() { echo "  ok    $1"; }
fail() { echo "  FAIL  $1" >&2; fails=$((fails + 1)); }
check() { local d="$1"; shift; if "$@"; then pass "$d"; else fail "$d"; fi; }

# A workspace copy with its own infra/.env, so the real one is never read.
ws="$tmp/ws"
mkdir -p "$ws/scripts/lib" "$ws/infra/keycloak/realms" "$tmp/bin" "$tmp/state"
cp "$ROOT/infra/keycloak/realms/udan-plugin-realm.json" "$ws/infra/keycloak/realms/"
cp "$ROOT/scripts/keycloak-seed-test-users.sh" "$ws/scripts/"
cp "$ROOT/scripts/lib/dotenv.sh" "$ws/scripts/lib/"
printf 'KEYCLOAK_ADMIN=kcadmin\nKEYCLOAK_ADMIN_PASSWORD=admin-pass-xyz\nLOCAL_TEST_PASSWORD=test-pass-abc\n' >"$ws/infra/.env"
cp "$ws/infra/.env" "$ws/infra/.env.example"
seed="$ws/scripts/keycloak-seed-test-users.sh"

export FAKE_STATE="$tmp/state"
cat >"$tmp/bin/curl" <<'FAKE'
#!/usr/bin/env bash
# Fake Keycloak admin API. State: $FAKE_STATE/{clients,users,roles-<user>} (one name per line), and
# $FAKE_STATE/ext.json, the UDAN-Plugin udan-extension client (absent: no such client).
# Logs "METHOD path" to requests.log, the request body to bodies.log and all arguments to argv.log.
echo "curl $*" >>"$FAKE_STATE/argv.log"
method=GET out="" wfmt="" url="" body=""
while (( $# )); do
  case "$1" in
    -X) method="$2"; shift 2 ;;
    -o) out="$2"; shift 2 ;;
    -w) wfmt="$2"; shift 2 ;;
    -m | -H) shift 2 ;;
    --data-binary)
      if [[ "$2" == @- ]]; then body="$(cat)"; else body="$(cat "${2#@}")"; fi
      shift 2 ;;
    -*) shift ;;
    *) url="$1"; shift ;;
  esac
done
[[ "$method" == GET && -n "$body" ]] && method=POST   # curl turns a body into a POST
path="${url#*://*/}"; path="/${path}"
echo "$method $path" >>"$FAKE_STATE/requests.log"
[[ -n "$body" ]] && echo "$body" >>"$FAKE_STATE/bodies.log"
code=200 resp=""
case "$method $path" in
  "POST /realms/master/protocol/openid-connect/token")
    if [[ -f "$FAKE_STATE/admin-refused" ]]; then code=401 resp='{"error":"invalid_grant"}'
    else resp='{"access_token":"fake-token"}'; fi ;;
  "GET /admin/realms/UDAN-Plugin/clients?clientId=udan-extension")
    [[ -f "$FAKE_STATE/ext.json" ]] && resp="[$(cat "$FAKE_STATE/ext.json")]" || resp='[]' ;;
  "PUT /admin/realms/UDAN-Plugin/clients/ext1") printf '%s' "$body" >"$FAKE_STATE/ext.json"; code=204 ;;
  "GET /admin/realms/"*"/clients?clientId="*)
    r="${path#/admin/realms/}"; r="${r%%/*}"
    grep -qx "$r" "$FAKE_STATE/clients" 2>/dev/null && resp='[{"id":"c1"}]' || resp='[]' ;;
  "POST /admin/realms/"*"/clients") r="${path#/admin/realms/}"; echo "${r%%/*}" >>"$FAKE_STATE/clients"; code=201 ;;
  "GET /admin/realms/"*"/users?username="*)
    r="${path#/admin/realms/}"; r="${r%%/*}"; u="${path#*username=}"; u="${u%%&*}"
    grep -qx "$r/$u" "$FAKE_STATE/users" 2>/dev/null && resp="[{\"id\":\"id-$u\"}]" || resp='[]' ;;
  "POST /admin/realms/"*"/users")
    [[ -f "$FAKE_STATE/api-error" ]] && { code=500 resp='{"error":"boom"}'; } || {
      r="${path#/admin/realms/}"; r="${r%%/*}"; echo "$r/$(jq -r .username <<<"$body")" >>"$FAKE_STATE/users"; code=201; } ;;
  "PUT /admin/realms/"*"/reset-password") code=204 ;;
  "PUT /admin/realms/"*"/users/"*) code=204 ;;
  "GET /admin/realms/"*"/role-mappings/realm")
    id="${path#*/users/}"; id="${id%%/*}"
    resp="$(jq -R -s 'split("\n") | map(select(length>0)) | map({name:.})' <"$FAKE_STATE/roles-$id" 2>/dev/null || echo '[]')" ;;
  "GET /admin/realms/"*"/roles/"*) n="${path##*/}"; resp="{\"id\":\"role-$n\",\"name\":\"$n\"}" ;;
  "POST /admin/realms/"*"/role-mappings/realm")
    id="${path#*/users/}"; id="${id%%/*}"; jq -r '.[].name' <<<"$body" >>"$FAKE_STATE/roles-$id"; code=204 ;;
esac
if [[ -n "$out" ]]; then printf '%s' "$resp" >"$out"; else printf '%s' "$resp"; fi
[[ -n "$wfmt" ]] && printf "${wfmt//%\{http_code\}/$code}"
exit 0
FAKE
chmod +x "$tmp/bin/curl"
export PATH="$tmp/bin:$PATH"

reset() { rm -rf "$FAKE_STATE"; mkdir -p "$FAKE_STATE"; }
run() { "$seed" --base-url http://127.0.0.1:8080 "$@" >"$tmp/out" 2>&1; }
rc() { local want="$1"; shift; "$@"; local got=$?; (( got == want )) || { echo "    (exit $got, want $want)" >&2; sed 's/^/    | /' "$tmp/out" | tail -n 6 >&2; return 1; }; }
reqs() { grep -c -- "$1" "$FAKE_STATE/requests.log" 2>/dev/null || true; }

echo "first run"
reset
check "exits 0" rc 0 run
check "creates the client in both realms" [ "$(sort "$FAKE_STATE/clients" | paste -sd ' ')" == "UDAN UDAN-Plugin" ]
check "creates four users" [ "$(wc -l <"$FAKE_STATE/users")" -eq 4 ]
check "local-tester gets role user only" [ "$(sort -u "$FAKE_STATE/roles-id-local-tester" | paste -sd ' ')" == "user" ]
check "local-admin gets user and admin" [ "$(sort -u "$FAKE_STATE/roles-id-local-admin" | paste -sd ' ')" == "admin user" ]
check "the password is set for each user" [ "$(reqs 'PUT .*reset-password')" -eq 4 ]
check "the password body is permanent" bash -c "grep -qE '\"temporary\": ?false' '$FAKE_STATE/bodies.log'"
check "the password never reaches a command line" bash -c "! grep -qE 'test-pass-abc|admin-pass-xyz|fake-token' '$FAKE_STATE/argv.log'"
check "the password is not printed" bash -c "! grep -qE 'test-pass-abc|admin-pass-xyz|fake-token' '$tmp/out'"
check "created users are enabled and email-verified" bash -c "grep -qE '\"emailVerified\": ?true' '$FAKE_STATE/bodies.log' && grep -qE '\"enabled\": ?true' '$FAKE_STATE/bodies.log'"

echo "second run (idempotent)"
: >"$FAKE_STATE/requests.log"
check "exits 0" rc 0 run
check "creates no client" [ "$(reqs 'POST .*/clients$')" -eq 0 ]
check "creates no user" [ "$(reqs 'POST .*/users$')" -eq 0 ]
check "adds no role" [ "$(reqs 'POST .*role-mappings')" -eq 0 ]
check "re-applies the password" [ "$(reqs 'PUT .*reset-password')" -eq 4 ]

echo "udan-extension sync"
id_uri='https://lcnkfnijlogkgifbfhkcnmndhabnloco.chromiumapp.org/*'
id_origin='chrome-extension://lcnkfnijlogkgifbfhkcnmndhabnloco'
other='https://abcdefghijklmnopabcdefghijklmnop.chromiumapp.org/*'
ext() { jq -r "$1" "$FAKE_STATE/ext.json"; }
reset
check "no extension client: exits 0" rc 0 run
check "no extension client: creates none" [ ! -f "$FAKE_STATE/ext.json" ]
check "no extension client: says so" bash -c "grep -q 'udan-extension absent' '$tmp/out'"
reset
jq -n --arg u "$id_uri" '{id:"ext1", clientId:"udan-extension", publicClient:true, redirectUris:[$u], webOrigins:[]}' >"$FAKE_STATE/ext.json"
check "an old client without web origin: exits 0" rc 0 run
check "...gets the extension origin" [ "$(ext '.webOrigins | join(" ")')" == "$id_origin" ]
check "...keeps its other fields" [ "$(ext '.publicClient')" == "true" ]
check "...says what it added" bash -c "grep -q 'udan-extension gets $id_origin' '$tmp/out'"
: >"$FAKE_STATE/requests.log"
check "a second run: exits 0" rc 0 run
check "...changes nothing" [ "$(reqs 'PUT .*/clients/')" -eq 0 ]
reset
jq -n --arg u "$other" --arg o "chrome-extension://abcdefghijklmnopabcdefghijklmnop" \
  '{id:"ext1", clientId:"udan-extension", redirectUris:[$u], webOrigins:[$o]}' >"$FAKE_STATE/ext.json"
check "a client with another id: exits 0" rc 0 run
check "...keeps the other redirect URI and adds the pinned one" [ "$(ext '.redirectUris | sort | join(" ")')" == "$(printf '%s\n' "$other" "$id_uri" | sort | paste -sd ' ')" ]
check "...keeps the other origin and adds the pinned one" [ "$(ext '.webOrigins | length')" -eq 2 ]
reset
jq -n --arg u "$id_uri" '{id:"ext1", clientId:"udan-extension", redirectUris:[$u], webOrigins:[]}' >"$FAKE_STATE/ext.json"
check "sync dry run: exits 0" rc 0 run --dry-run
check "...changes nothing" [ "$(ext '.webOrigins | length')" -eq 0 ]
check "...says what it would add" bash -c "grep -q 'would: UDAN-Plugin: client udan-extension gets' '$tmp/out'"

echo "dry run"
reset
check "exits 0" rc 0 run --dry-run
check "changes nothing" bash -c "! grep -qE '^(POST|PUT) /admin' '$FAKE_STATE/requests.log'"
check "says what it would do" bash -c "grep -q 'would: UDAN: create user local-tester' '$tmp/out'"

echo "guards and failures"
reset
check "a non-local URL exits 2" rc 2 bash -c "'$seed' --base-url https://iamtest.example.com >'$tmp/out' 2>&1"
check "a non-local URL makes no request" [ ! -f "$FAKE_STATE/requests.log" ]
check "a look-alike host is refused" rc 2 bash -c "'$seed' --base-url http://localhost.evil.example >'$tmp/out' 2>&1"
check "unknown argument exits 2" rc 2 bash -c "'$seed' --frob >'$tmp/out' 2>&1"
touch "$FAKE_STATE/admin-refused"
check "admin login refused: exit 1" rc 1 run
check "admin login refused: says so" bash -c "grep -q 'admin login failed' '$tmp/out'"
rm -f "$FAKE_STATE/admin-refused"; touch "$FAKE_STATE/api-error"
check "admin API error: exit 1" rc 1 run
check "admin API error: names the call" bash -c "grep -q 'HTTP 500' '$tmp/out'"
reset
rm -f "$ws/infra/.env"
check "without infra/.env the example values are used" rc 0 run
rm -f "$ws/infra/.env.example"
check "without .env and .env.example it exits 1" rc 1 run
check "...and names the missing admin variable" bash -c "grep -q 'KEYCLOAK_ADMIN' '$tmp/out'"

if (( fails > 0 )); then echo "test-keycloak-seed: ${fails} case(s) failed." >&2; exit 1; fi
echo "test-keycloak-seed: all cases passed."
