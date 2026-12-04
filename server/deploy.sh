#!/usr/bin/env bash
# Deploys main's server/ to a host over ssh: `server/deploy.sh <ssh target>`,
# the target a host or an alias of ~/.ssh/config.
#
# On the host, in OVERLOAD_DEPLOY_DIR (default /opt/overload): server/ replaced
# by main's, server/.env kept, then `docker compose up -d --build`. The admin
# token is made or copied so that ~/.config/overload-admin/token here and
# server/.env there hold the same one; it travels on ssh's input, never as an
# argument. Then the API is checked through its public URL (admin.py's).
#
# OVERLOAD_DEPLOY_KEY: a private key for ssh, when the target's config has none.
# One ssh connection serves every step: a key's passphrase is asked once.
set -euo pipefail

die() { echo "deploy: $*" >&2; exit 1; }

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo="$(git -C "$here" rev-parse --show-toplevel)"
if [ $# -ne 1 ] || [ -z "$1" ]; then
  die "usage: server/deploy.sh <ssh target>"
fi
target="$1"
dir="${OVERLOAD_DEPLOY_DIR:-/opt/overload}"
case "$dir" in
  /*) ;;
  *) die "OVERLOAD_DEPLOY_DIR must be an absolute path: $dir" ;;
esac
[ "$(git -C "$repo" symbolic-ref --short -q HEAD || true)" = main ] \
  || die "deploys main only: check it out first"
[ -z "$(git -C "$repo" status --porcelain)" ] \
  || die "uncommitted changes: commit or stash them first"
commit="$(git -C "$repo" rev-parse --short main)"

token_file="$HOME/.config/overload-admin/token"
local_token=""
if [ -e "$token_file" ]; then
  local_token="$(python3 - "$here" <<'PY'
import sys
sys.path.insert(0, sys.argv[1])
import admin
try:
    print(admin.read_token())
except admin.Failed as failed:
    sys.exit("deploy: %s" % failed)
PY
)"
fi

control="$(mktemp -d)"
ssh_opts=(-o ControlMaster=auto -o "ControlPath=$control/socket" -o ControlPersist=60)
if [ -n "${OVERLOAD_DEPLOY_KEY:-}" ]; then
  ssh_opts+=(-i "$OVERLOAD_DEPLOY_KEY" -o IdentitiesOnly=yes)
fi
cleanup() {
  ssh "${ssh_opts[@]}" -O exit "$target" 2>/dev/null || true
  rm -rf "$control"
}
trap cleanup EXIT
# shellcheck disable=SC2029 # the remote command is built here on purpose, its paths quoted
remote() { ssh "${ssh_opts[@]}" "$target" "$1"; }

qdir="$(printf '%q' "$dir")"
env_file="$qdir/server/.env"

# The token: whichever side has one gives it to the other; neither, a new one.
remote_token="$(remote "if [ -f $env_file ]; then sed -n 's/^OVERLOAD_ADMIN_TOKEN=//p' $env_file; fi")"
token="${local_token:-$remote_token}"
if [ -z "$token" ]; then
  token="$(python3 -c 'import secrets; print(secrets.token_urlsafe(32))')"
  echo "deploy: made a new admin token"
fi
if [ -z "$remote_token" ]; then
  printf 'OVERLOAD_ADMIN_TOKEN=%s\n' "$token" \
    | remote "mkdir -p $qdir/server && umask 077 && cat > $env_file"
  echo "deploy: wrote the admin token to $dir/server/.env"
fi
if [ -z "$local_token" ]; then
  (umask 077 && mkdir -p "$(dirname "$token_file")" \
    && printf '%s\n' "$token" > "$token_file")
  echo "deploy: wrote the admin token to $token_file"
fi

# The code: main's server/ in a new folder, the .env moved in, then swapped.
git -C "$repo" archive --prefix=server.new/ main:server \
  | remote "cd $qdir && rm -rf server.new server.old && tar -x"
remote "cd $qdir && mv server/.env server.new/.env && mv server server.old \
  && mv server.new server && rm -rf server.old"
echo "deploy: $commit in $dir/server"

remote "cd $qdir/server && docker compose up -d --build"

python3 - "$here" <<'PY'
import sys, time, urllib.error, urllib.request
sys.path.insert(0, sys.argv[1])
import admin

url, token = admin.base_url(), admin.read_token()

def call(method, path, body=None):
    request = urllib.request.Request(url + path, data=body, method=method)
    request.add_header("Authorization", "Bearer " + token)
    if body is not None:
        request.add_header("Content-Type", "application/json")
    try:
        with urllib.request.urlopen(request, timeout=10) as response:
            return response.status
    except urllib.error.HTTPError as error:
        return error.code

status = None
for _ in range(30):
    try:
        status = call("GET", "/v1/stats")
    except OSError as error:
        status = error
    if status in (200, 401):
        break
    time.sleep(1)
if status == 401:
    sys.exit("deploy: %s refuses the token: the local one and the host's .env differ" % url)
if status != 200:
    sys.exit("deploy: GET %s/v1/stats: %s" % (url, status))
status = call("POST", "/v1/records", b"{}")
if status != 422:
    sys.exit("deploy: POST %s/v1/records of {}: %s, not 422" % (url, status))
print("deploy: %s answers: stats 200, an empty record 422" % url)
PY
