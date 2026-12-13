#!/bin/sh
# secret-scan: scan the staged changes for secrets with Betterleaks 1.x.
#
# Runs Betterleaks over the staged diff with the config shipped beside this script
# (secret-scan.toml). Arguments add to that config for one repository:
#
#   --allow-path REGEX    changes to a path matching REGEX are not scanned
#   --allow-regex REGEX   a secret matching REGEX is not reported
#
# Either may be repeated. Betterleaks comes from PATH: `betterleaks-v1` if there is one, so v1
# can sit beside a later major, otherwise `betterleaks`. Only a 1.x release is accepted.
set -eu

here=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
config="$here/secret-scan.toml"

blocked() {
	echo "BLOCKED: $*"
	exit 1
}

usage() {
	echo "secret-scan: $*" >&2
	echo "usage: secret-scan.sh [--allow-path REGEX]... [--allow-regex REGEX]..." >&2
	exit 2
}

# Each value becomes a TOML literal string, which can hold anything but its own delimiter.
paths=""
regexes=""
while [ $# -gt 0 ]; do
	case "$1" in
	--allow-path | --allow-regex)
		[ $# -ge 2 ] || usage "$1 needs a value"
		case "$2" in
		"" | *"'''"*) usage "$1 needs a value without three single quotes in a row" ;;
		esac
		if [ "$1" = --allow-path ]; then
			paths="$paths    '''$2''',
"
		else
			regexes="$regexes    '''$2''',
"
		fi
		shift 2
		;;
	*) usage "unknown argument: $1" ;;
	esac
done

if command -v betterleaks-v1 >/dev/null 2>&1; then
	scanner=betterleaks-v1
elif command -v betterleaks >/dev/null 2>&1; then
	scanner=betterleaks
else
	blocked "Betterleaks 1.x is not installed, so the staged changes can't be scanned."
fi

# v1 only: v2 changes both the staged-diff interface and the config format.
version=$("$scanner" --version 2>&1 | grep -Eo '[0-9]+[.][0-9]+[.][0-9]+[^[:space:]]*' | head -n 1 || true)
case "$version" in
1.*-*) blocked "this hook requires a Betterleaks 1.x release; $scanner is $version" ;;
1.*) ;;
*) blocked "this hook requires Betterleaks 1.x; $scanner is ${version:-of an unknown version}" ;;
esac

if [ -n "$paths$regexes" ]; then
	case "$config" in
	*"'''"*) blocked "the hook's own path holds three single quotes in a row: $config" ;;
	esac
	tmp=$(mktemp -d)
	trap 'rm -rf "$tmp"' EXIT
	{
		printf "[extend]\npath = '''%s'''\n" "$config"
		if [ -n "$paths" ]; then
			printf '\n[[allowlists]]\ndescription = "Paths allowed by --allow-path"\npaths = [\n%s]\n' "$paths"
		fi
		if [ -n "$regexes" ]; then
			printf '\n[[allowlists]]\ndescription = "Secrets allowed by --allow-regex"\nregexes = [\n%s]\n' "$regexes"
		fi
	} >"$tmp/secret-scan.toml"
	config="$tmp/secret-scan.toml"
fi

root=$(git rev-parse --show-toplevel)
if ! "$scanner" git "$root" --pre-commit --staged --config "$config" --no-banner --redact -v; then
	echo ""
	echo "Commit aborted. (Bypass only if you are certain: git commit --no-verify)"
	exit 1
fi
