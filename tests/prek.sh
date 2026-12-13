#!/usr/bin/env bash
# The hook through prek, as a consumer gets it: a .pre-commit-config.yaml pinning this
# repository at its HEAD commit, so .pre-commit-hooks.yaml is what's under test.
#
#   bash tests/prek.sh                      # prek on PATH
#   PREK="uvx prek@0.6.1" bash tests/prek.sh
#
# Commit first: prek installs the hook from HEAD, not from the working tree. Betterleaks 1.x
# must be on PATH, as it must for a consumer.
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
repo="$(cd "$here/.." && pwd)"
read -r -a prek <<< "${PREK:-prek}"
rev="$(git -C "$repo" rev-parse HEAD)"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
# prek's own cache of hook repositories, kept out of the user's.
export PREK_HOME="$tmp/prek-home"

failures=0
pass() { echo "ok   - $1"; }
fail() {
  echo "FAIL - $1"
  [ -z "${out:-}" ] || printf '%s\n' "$out" | sed 's/^/       /'
  failures=$((failures + 1))
}

# run <command ...>: runs it, leaving its output in $out. Returns its status.
run() {
  set +e
  out="$("$@" 2>&1)"
  local status=$?
  set -e
  return $status
}

token="ghp_$(printf 'q7Wm2Kx9Lp4Rt8Yv3Nb6Hc1Zd5Fg0Js2Ae7U')"

mkdir -p "$tmp/consumer"
cd "$tmp/consumer"
git init -q -b main
git config user.email test@example.invalid
git config user.name test
git config commit.gpgsign false
cat > .pre-commit-config.yaml <<EOF
repos:
  - repo: $repo
    rev: $rev
    hooks:
      - id: secret-scan
        args: [--allow-path, '^allowed/']
EOF
echo "# consumer" > README.md
git add .pre-commit-config.yaml README.md

if run "${prek[@]}" run secret-scan; then
  pass "prek runs the hook on a clean change"
else
  fail "prek runs the hook on a clean change"
fi

echo "token = \"$token\"" > config.txt
git add config.txt
if ! run "${prek[@]}" run secret-scan && grep -q "Commit aborted" <<< "$out" \
  && ! grep -qF "$token" <<< "$out"; then
  pass "prek run blocks a staged secret"
else
  fail "prek run blocks a staged secret"
fi

git rm -q --cached config.txt
mkdir -p allowed
mv config.txt allowed/
git add allowed/config.txt
if run "${prek[@]}" run secret-scan; then
  pass "args from .pre-commit-config.yaml reach the hook"
else
  fail "args from .pre-commit-config.yaml reach the hook"
fi
git rm -q --cached allowed/config.txt

if run "${prek[@]}" install && run git commit -q -m "clean change"; then
  pass "the installed git hook lets a clean commit through"
else
  fail "the installed git hook lets a clean commit through"
fi

echo "token = \"$token\"" > leaked.txt
git add leaked.txt
if ! run git commit -q -m "leak"; then
  pass "the installed git hook blocks a commit with a secret"
else
  fail "the installed git hook blocks a commit with a secret"
fi

echo
if [ "$failures" -gt 0 ]; then
  echo "$failures failed"
  exit 1
fi
echo "all passed"
