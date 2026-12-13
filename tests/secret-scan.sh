#!/usr/bin/env bash
# Tests for hooks/secret-scan.sh, run directly in throwaway repositories.
#
#   bash tests/secret-scan.sh
#
# The first group puts a stub Betterleaks on PATH, to check the version rule and the arguments
# the hook passes. The second runs the real Betterleaks 1.x, which must be on PATH. The secrets
# are assembled here at run time, so this file holds none.
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
hook="$here/../hooks/secret-scan.sh"
shipped="$(cd "$here/../hooks" && pwd)/secret-scan.toml"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

failures=0
pass() { echo "ok   - $1"; }
fail() {
  echo "FAIL - $1"
  [ -z "${out:-}" ] || printf '%s\n' "$out" | sed 's/^/       /'
  failures=$((failures + 1))
}

# A GitHub token shape the default rules report, and a placeholder of the same shape.
token="ghp_$(printf 'q7Wm2Kx9Lp4Rt8Yv3Nb6Hc1Zd5Fg0Js2Ae7U')"
placeholder="ghp_EXAMPLE$(printf 'r4Tn8Wq2Mk6Yp1Lx9Bv3Cz7Hd5Gs0J')"

# new_repo <name>: an empty repository with one commit, as the current directory.
new_repo() {
  rm -rf "${tmp:?}/$1"
  mkdir -p "$tmp/$1"
  cd "$tmp/$1"
  git init -q -b main
  git config user.email test@example.invalid
  git config user.name test
  git config commit.gpgsign false
  echo "# $1" > README.md
  git add README.md
  git commit -q -m init
}

# hook_run [arg ...]: runs the hook in the current repository with $path_prefix (if any) in
# front of PATH, leaving its output in $out. Returns its status.
path_prefix=""
hook_run() {
  set +e
  out="$(PATH="${path_prefix:+$path_prefix:}$PATH" sh "$hook" "$@" 2>&1)"
  local status=$?
  set -e
  return $status
}

# --- With a stub Betterleaks --------------------------------------------------------------------

stub="$tmp/stub"
mkdir -p "$stub"
cat > "$stub/betterleaks" <<'STUB'
#!/bin/sh
if [ "$1" = --version ]; then echo "betterleaks version ${STUB_VERSION:-1.10.1}"; exit 0; fi
printf '%s\n' "$(basename "$0")" "$@" > "$STUB_LOG"
for arg in "$@"; do
  case "$prev" in --config) cp "$arg" "$STUB_LOG.config" ;; esac
  prev="$arg"
done
exit "${STUB_STATUS:-0}"
STUB
chmod +x "$stub/betterleaks"
export STUB_LOG="$tmp/stub.log"
path_prefix="$stub"

new_repo stubbed

rm -f "$STUB_LOG"*
if hook_run && [ "$(sed -n 2,3p "$STUB_LOG" | tr '\n' ' ')" = "git $tmp/stubbed " ] \
  && grep -qx -- --pre-commit "$STUB_LOG" && grep -qx -- --staged "$STUB_LOG" \
  && grep -qx -- --redact "$STUB_LOG" && grep -qxF -- "$shipped" "$STUB_LOG"; then
  pass "scans the staged diff, redacted, with the shipped config"
else
  fail "scans the staged diff, redacted, with the shipped config"
fi

if ! STUB_STATUS=1 hook_run && grep -q "Commit aborted" <<< "$out"; then
  pass "a finding blocks the commit"
else
  fail "a finding blocks the commit"
fi

ok=1
for v in 1.10.1 v1.10.2 1.11.0; do
  rm -f "$STUB_LOG"*
  STUB_VERSION=$v hook_run && [ -f "$STUB_LOG" ] || ok=0
done
if [ $ok = 1 ]; then pass "accepts any 1.x release"; else fail "accepts any 1.x release"; fi

ok=1
for v in 2.0.0 v2.0.0-rc.16 8.30.1 1.11.0-rc.1 dev; do
  rm -f "$STUB_LOG"*
  if STUB_VERSION=$v hook_run || ! grep -q "requires.*Betterleaks 1.x" <<< "$out" || [ -f "$STUB_LOG" ]; then
    ok=0
  fi
done
if [ $ok = 1 ]; then pass "refuses other majors, pre-releases and unknown versions"; else fail "refuses other majors, pre-releases and unknown versions"; fi

v1="$tmp/stub-v1"
mkdir -p "$v1"
cp "$stub/betterleaks" "$v1/betterleaks-v1"
rm -f "$STUB_LOG"*
if path_prefix="$stub:$v1" hook_run && [ "$(head -n 1 "$STUB_LOG")" = betterleaks-v1 ]; then
  pass "prefers betterleaks-v1 over betterleaks"
else
  fail "prefers betterleaks-v1 over betterleaks"
fi

rm -f "$STUB_LOG"*
if hook_run --allow-path '(^|/)fixtures/' --allow-regex 'sk_test_[0-9a-z]+' --allow-path 'x\.txt$' \
  && cfg="$STUB_LOG.config" \
  && grep -qxF "path = '''$shipped'''" "$cfg" \
  && grep -qxF "    '''(^|/)fixtures/'''," "$cfg" && grep -qxF "    '''x\.txt\$'''," "$cfg" \
  && grep -qxF "    '''sk_test_[0-9a-z]+'''," "$cfg"; then
  pass "arguments extend the shipped config"
else
  fail "arguments extend the shipped config"
fi

ok=1
refused() {
  rm -f "$STUB_LOG"*
  local status=0
  hook_run "$@" || status=$?
  [ $status = 2 ] && [ ! -f "$STUB_LOG" ] || ok=0
}
refused --allow-path
refused --allow-regex ""
refused --allow-path "a'''b"
refused --config x.toml
refused x.txt
if [ $ok = 1 ]; then pass "refuses bad arguments before scanning"; else fail "refuses bad arguments before scanning"; fi

# A PATH with what the hook needs to get as far as looking for the scanner, and no scanner.
bare="$tmp/bare"
mkdir -p "$bare"
for tool in sh dirname grep head; do ln -s "$(command -v "$tool")" "$bare/$tool"; done
set +e
out="$(PATH="$bare" sh "$hook" 2>&1)"
status=$?
set -e
if [ $status = 1 ] && grep -q "Betterleaks 1.x is not installed" <<< "$out"; then
  pass "blocks the commit when Betterleaks is missing"
else
  fail "blocks the commit when Betterleaks is missing"
fi

# --- With the real Betterleaks ------------------------------------------------------------------

path_prefix=""
if ! command -v betterleaks >/dev/null 2>&1 && ! command -v betterleaks-v1 >/dev/null 2>&1; then
  out=""
  fail "the real-scanner tests need Betterleaks 1.x on PATH"
  exit 1
fi

new_repo real
echo "notes" > notes.txt
git add notes.txt
if hook_run; then pass "passes a clean change"; else fail "passes a clean change"; fi

echo "token = \"$token\"" > config.txt
git add config.txt
if ! hook_run && grep -q "Commit aborted" <<< "$out" && ! grep -qF "$token" <<< "$out"; then
  pass "blocks a staged secret without printing it"
else
  fail "blocks a staged secret without printing it"
fi

if hook_run --allow-path '^config\.txt$'; then pass "--allow-path skips a path"; else fail "--allow-path skips a path"; fi
if hook_run --allow-regex 'q7Wm2K'; then pass "--allow-regex skips a secret"; else fail "--allow-regex skips a secret"; fi
if ! hook_run --allow-path '^other\.txt$'; then pass "--allow-path leaves other paths scanned"; else fail "--allow-path leaves other paths scanned"; fi

git rm -q --cached config.txt
echo "token = \"$placeholder\"" > example.txt
git add example.txt
if hook_run; then pass "allows a placeholder"; else fail "allows a placeholder"; fi

# Ansible Vault ciphertext is lines of hex-encoded hex; the default rules must not mistake it
# for a key. A hash chain stands in for the ciphertext, so every run scans the same bytes.
git rm -q --cached example.txt
{
  echo "\$ANSIBLE_VAULT;1.1;AES256"
  h=seed
  for _ in $(seq 1 100); do
    h="$(printf '%s' "$h" | sha256sum | cut -c1-64)"
    printf '%s' "$h"
  done | od -An -v -tx1 | tr -d ' \n' | fold -w 80
  echo
} > vault.yml
git add vault.yml
if hook_run; then pass "allows encrypted vault content"; else fail "allows encrypted vault content"; fi

echo
if [ "$failures" -gt 0 ]; then
  echo "$failures failed"
  exit 1
fi
echo "all passed"
