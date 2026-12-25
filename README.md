<p align="center">
  <img src="assets/icon.png" width="160" alt="">
</p>

<h1 align="center">
  <picture>
    <source media="(prefers-color-scheme: light)"
            srcset="assets/title-light.svg">
    <img src="assets/title-dark.svg"
         height="48" alt="hooks">
  </picture>
</h1>

Generic git hooks for [prek](https://github.com/j178/prek) or [pre-commit](https://pre-commit.com),
released together under one version. Each hook does one job and assumes nothing about the
repository using it.

| Hook | What |
| --- | --- |
| [`secret-scan`](hooks/secret-scan.sh) | Scan the staged changes for secrets with Betterleaks 1.x, and block the commit when it finds one |

## Using a hook

Pin a release tag in the repository's `.pre-commit-config.yaml`:

```yaml
repos:
  - repo: https://github.com/pjrobot/hooks
    rev: v0.1.0
    hooks:
      - id: secret-scan
```

Then install it once per clone. With git 2.54 or later, prek registers the hook in the clone's
`.git/config` (`git hook list pre-commit` shows it) and writes no file; with an older git, it
writes `.git/hooks/pre-commit`:

```sh
prek install
```

The hooks run tools from `PATH` rather than installing them. A repository that uses mise can
pin both there:

```toml
[tools]
prek = "0.6.1"
betterleaks = "1.10.1"
```

Pin an exact tag, not a branch. To have Renovate open the bump PRs, enable its pre-commit
manager, which is off by default:

```json
{ "pre-commit": { "enabled": true } }
```

### `secret-scan`

Runs `betterleaks git --pre-commit --staged` over the staged diff with
[`hooks/secret-scan.toml`](hooks/secret-scan.toml): Betterleaks' default rules, less values
that are obviously placeholders (`EXAMPLE`, `CHANGEME`, `REPLACE_ME`, `<UPPER_CASE>`). Findings
are redacted in its output.

It needs Betterleaks 1.x on `PATH`. A `betterleaks-v1` is used before `betterleaks`, so v1 can
sit beside a later major. Any other version, a pre-release, or no Betterleaks at all blocks
the commit.

A repository adds to the shipped config with arguments, rather than by copying it:

| Argument | Effect |
| --- | --- |
| `--allow-path REGEX` | Changes to a path matching `REGEX`, from the repository root, are not scanned |
| `--allow-regex REGEX` | A secret matching `REGEX` is not reported |

Either may be repeated:

```yaml
      - id: secret-scan
        args: [--allow-path, '^tests/fixtures/', --allow-regex, 'sk_test_[0-9a-zA-Z]+']
```

A pre-commit hook is the first layer only. Scan the whole history in CI as well, since a hook
can be skipped with `git commit --no-verify`.

## Releasing

`VERSION` holds the version, and a tag `v<version>` is the release. A PR that changes a shipped
file (`.pre-commit-hooks.yaml` or anything in `hooks/`) bumps `VERSION` and adds a
`CHANGELOG.md` entry; CI fails it otherwise. On merge, CI tags the new version. Tags are never
made by hand or moved.

## Testing

```sh
bash tests/secret-scan.sh                    # the hook directly; needs Betterleaks 1.x
bash tests/prek.sh                           # through prek, from HEAD; commit first
PREK="uvx prek@0.6.1" bash tests/prek.sh     # the same with a prek from PyPI
```

## License

MIT
