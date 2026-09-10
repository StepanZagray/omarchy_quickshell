#!/usr/bin/env bash
# Classification contract for omarchy-network-portal: what a captive portal
# looks like from the outside. Every case is served by a throwaway local HTTP
# server, so the test never depends on the machine's real internet.
set -euo pipefail

root_dir="$(cd "$(dirname "$0")/.." && pwd)"
probe="$root_dir/bin/omarchy-network-portal"
port_file=$(mktemp)
server_pid=""

cleanup() {
  [[ -n $server_pid ]] && kill "$server_pid" 2>/dev/null || true
  rm -f "$port_file"
}
trap cleanup EXIT

python3 - "$port_file" <<'PY' &
import sys, http.server, socketserver

class Handler(http.server.BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_GET(self):
        if self.path == "/generate204":
            self.send_response(204)
            self.end_headers()
        elif self.path == "/redirect":
            self.send_response(302)
            self.send_header("Location", "http://gateway.test/login?token=abc")
            self.end_headers()
        elif self.path == "/hijack":
            body = b"<!DOCTYPE html><html><body>Sign in to continue</body></html>"
            self.send_response(200)
            self.send_header("Content-Type", "text/html")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
        elif self.path == "/authrequired":
            self.send_response(511)
            self.end_headers()
        elif self.path == "/jsonportal":
            body = b'{"captive": true, "user-portal-url": "http://gateway.test/login", "seconds-remaining": 0, "venue-info-url": "http://gateway.test/about"}'
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
        elif self.path == "/broken":
            self.send_response(503)
            self.end_headers()
        else:
            body = b"success\n"
            self.send_response(200)
            self.send_header("Content-Type", "text/plain")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

with socketserver.TCPServer(("127.0.0.1", 0), Handler) as httpd:
    with open(sys.argv[1], "w") as f:
        f.write(str(httpd.server_address[1]))
    httpd.serve_forever()
PY
server_pid=$!

for _ in $(seq 1 50); do
  [[ -s $port_file ]] && break
  sleep 0.1
done
port=$(cat "$port_file")
[[ -n $port ]] || {
  echo "FAIL could not start the local probe server" >&2
  exit 1
}

expect() {
  local path=$1 want_state=$2 want_url=$3
  local out
  out=$("$probe" --uri "http://127.0.0.1:$port$path" --timeout 4)
  local state url
  state=$(awk -F'\t' '$1 == "state" { print $2 }' <<<"$out")
  url=$(awk -F'\t' '$1 == "url" { print $2 }' <<<"$out")
  if [[ $state != "$want_state" ]]; then
    echo "FAIL $path: state '$state', wanted '$want_state'" >&2
    exit 1
  fi
  if [[ $url != "$want_url" ]]; then
    echo "FAIL $path: url '$url', wanted '$want_url'" >&2
    exit 1
  fi
  echo "ok $path -> $state ${url:+($url)}"
}

# The check URI answering as itself: the internet is reachable.
expect /generate204 online ""
expect /success online ""

# A portal redirecting the check to its own sign-in form. The Location header is
# the address the panel hands the browser, session token and all.
expect /redirect portal "http://gateway.test/login?token=abc"

# A portal that hijacks DNS and answers 200 in the check host's place. Only the
# body gives it away -- the check URIs answer in short plain text. There is no
# Location header to name a sign-in page, so no url is emitted and the panel
# falls back to its decoy URL.
expect /hijack portal ""

# RFC 6585 511, a portal saying outright that sign-in is required.
expect /authrequired portal ""

# A portal answering in JSON rather than HTML. Length alone gives it away: a
# check URI answers with a token, not a document.
expect /jsonportal portal ""

# Nothing listening: connected, but nothing gets through. The panel still offers
# sign-in here, because a portal that blackholes traffic looks exactly like this.
closed_port=$((port + 1))
out=$("$probe" --uri "http://127.0.0.1:$closed_port/generate204" --timeout 3)
state=$(awk -F'\t' '$1 == "state" { print $2 }' <<<"$out")
[[ $state == offline ]] || {
  echo "FAIL refused connection: state '$state', wanted 'offline'" >&2
  exit 1
}
echo "ok refused connection -> offline"

# One unreachable check host is not proof of an unreachable internet: a DNS
# filter or a host outage must not have the panel announcing "no internet" over
# a working connection, so the probe falls through to a second URI.
out=$("$probe" --uri "http://127.0.0.1:$closed_port/generate204" \
  --uri "http://127.0.0.1:$port/success" --timeout 3)
state=$(awk -F'\t' '$1 == "state" { print $2 }' <<<"$out")
[[ $state == online ]] || {
  echo "FAIL fallback URI: state '$state', wanted 'online'" >&2
  exit 1
}
echo "ok dead first URI, live second -> online"

# A portal on the first URI is decisive; the second is never consulted.
out=$("$probe" --uri "http://127.0.0.1:$port/redirect" \
  --uri "http://127.0.0.1:$port/success" --timeout 3)
state=$(awk -F'\t' '$1 == "state" { print $2 }' <<<"$out")
url=$(awk -F'\t' '$1 == "url" { print $2 }' <<<"$out")
[[ $state == portal && $url == "http://gateway.test/login?token=abc" ]] || {
  echo "FAIL portal first: state '$state' url '$url'" >&2
  exit 1
}
echo "ok portal on the first URI wins"

# A broken check host says nothing about this network. It must not be reported
# as a portal, and the next URI decides.
out=$("$probe" --uri "http://127.0.0.1:$port/broken" --uri "http://127.0.0.1:$port/success" --timeout 3)
state=$(awk -F'\t' '$1 == "state" { print $2 }' <<<"$out")
[[ $state == online ]] || {
  echo "FAIL 503 from the check host: state '$state', wanted 'online'" >&2
  exit 1
}
echo "ok 503 from the check host -> next URI decides"

# A flag with no value is a usage error, not an infinite loop.
if "$probe" --timeout 3 --uri >/dev/null 2>&1; then
  echo "FAIL a trailing --uri must be rejected" >&2
  exit 1
fi
echo "ok trailing option value rejected"

echo "PASS network portal probe classification"
