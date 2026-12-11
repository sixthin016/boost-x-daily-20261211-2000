#!/bin/sh
# Sixteen checks for main.ts. Run from anywhere: sh test_main.sh
set -u
HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
PASS=0
FAIL=0

# expect <name> <wanted-exit> <json-file> [extra args...]
expect() {
  name=$1; want=$2; file=$3; shift 3
  node "$HERE/main.ts" --in "$file" "$@" >"$TMP/out" 2>"$TMP/err"
  got=$?
  if [ "$got" -eq "$want" ]; then
    PASS=$((PASS + 1)); echo "ok   $name (exit $got)"
  else
    FAIL=$((FAIL + 1)); echo "FAIL $name (want $want, got $got)"
  fi
}

mk() { printf '%s' "$2" >"$TMP/$1"; }

mk empty.json '{"posts":[]}'
expect "empty list" 0 "$TMP/empty.json"
expect "empty list strict" 1 "$TMP/empty.json" --strict

mk four.json '{"posts":[
 "https://x.com/srjdnn16/status/2131122369636810847",
 "https://twitter.com/srjdnn16/status/2131120759557005810",
 "https://mobile.twitter.com/srjdnn16/status/2131121174083985556",
 "https://x.com/i/web/status/2131121566909940207"]}'
expect "four valid posts" 0 "$TMP/four.json"
node "$HERE/main.ts" --in "$TMP/four.json" >"$TMP/run1" 2>/dev/null
node "$HERE/main.ts" --in "$TMP/four.json" >"$TMP/run2" 2>/dev/null
if cmp -s "$TMP/run1" "$TMP/run2"; then
  PASS=$((PASS + 1)); echo "ok   identical output twice"
else
  FAIL=$((FAIL + 1)); echo "FAIL output differs between runs"
fi
# Canonical form: x.com host, handle filled in, ids ascending.
if grep -q 'https://x.com/srjdnn16/status/2131120759557005810' "$TMP/run1" \
   && grep -q 'https://x.com/srjdnn16/status/2131121566909940207' "$TMP/run1" \
   && [ "$(grep -o 'status/[0-9]*' "$TMP/run1" | head -1)" = "status/2131120759557005810" ]; then
  PASS=$((PASS + 1)); echo "ok   canonical urls sorted by id"
else
  FAIL=$((FAIL + 1)); echo "FAIL canonical form"; cat "$TMP/run1"
fi

mk query.json '{"posts":["https://x.com/srjdnn16/status/2131120759557005810?s=20&t=abc#frag"]}'
expect "query and fragment dropped" 0 "$TMP/query.json"

mk dup.json '{"posts":[
 "https://x.com/srjdnn16/status/2131120759557005810",
 "https://x.com/srjdnn16/status/2131120759557005810"]}'
expect "duplicate url" 1 "$TMP/dup.json"

mk dupid.json '{"posts":[
 "https://x.com/srjdnn16/status/2131120759557005810",
 "https://twitter.com/i/web/status/2131120759557005810"]}'
expect "duplicate id via other host" 1 "$TMP/dupid.json"

mk five.json '{"posts":[
 "https://x.com/srjdnn16/status/2131120759557005810",
 "https://x.com/srjdnn16/status/2131121174083985556",
 "https://x.com/srjdnn16/status/2131121566909940207",
 "https://x.com/srjdnn16/status/2131122369636810847",
 "https://x.com/srjdnn16/status/2131123000000000000"]}'
expect "five posts" 1 "$TMP/five.json"

mk two.json '{"posts":[
 "https://x.com/srjdnn16/status/2131120759557005810",
 "https://x.com/makefunai/status/2131121174083985556"]}'
expect "two handles" 1 "$TMP/two.json"

mk short.json '{"posts":["https://x.com/srjdnn16/status/12345"]}'
expect "short id" 1 "$TMP/short.json"

mk host.json '{"posts":["https://example.com/srjdnn16/status/2131120759557005810"]}'
expect "non-X host" 1 "$TMP/host.json"

node "$HERE/main.ts" --bogus >"$TMP/out" 2>"$TMP/err"
if [ $? -eq 1 ]; then PASS=$((PASS + 1)); echo "ok   unknown flag"; else
  FAIL=$((FAIL + 1)); echo "FAIL unknown flag"; fi

mk broken.json '{"posts": ['
expect "invalid json" 1 "$TMP/broken.json"

# Bare run from / must find POSTS.json beside main.ts.
(cd / && node "$HERE/main.ts" >"$TMP/out" 2>"$TMP/err")
if [ $? -eq 0 ]; then PASS=$((PASS + 1)); echo "ok   bare run from /"; else
  FAIL=$((FAIL + 1)); echo "FAIL bare run from /"; cat "$TMP/err"; fi

mk one.json '{"posts":["https://x.com/srjdnn16/status/2131120759557005810"]}'
node "$HERE/main.ts" --in "$TMP/one.json" >"$TMP/out" 2>"$TMP/err"
if [ $? -eq 0 ] && [ -s "$TMP/err" ]; then
  PASS=$((PASS + 1)); echo "ok   one post warns"
else
  FAIL=$((FAIL + 1)); echo "FAIL one post warning"; fi

node "$HERE/main.ts" --help >"$TMP/out" 2>"$TMP/err"
if [ $? -eq 0 ]; then PASS=$((PASS + 1)); echo "ok   --help"; else
  FAIL=$((FAIL + 1)); echo "FAIL --help"; fi

mk shape.json '{"url":"https://x.com/srjdnn16/status/2131120759557005810"}'
expect "single-url shape" 1 "$TMP/shape.json"

echo "passed $PASS, failed $FAIL"
[ "$FAIL" -eq 0 ]
