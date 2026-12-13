# CLAUDE.md

Generic prek/pre-commit hooks, released together by tag. Read README.md first.

## Rules

- **Generic only.** A hook here knows nothing about any repository that uses it: no repo
  names, hostnames, directory layouts or incident history. A check that needs those belongs in
  a hooks repo that builds on this one. This repo is public.
- **The version in `VERSION` is the release.** Bump it, with a `CHANGELOG.md` entry, in the PR
  that changes `.pre-commit-hooks.yaml` or anything in `hooks/`. CI tags it on merge. Never
  tag by hand, and never move a tag.
- **Hooks run tools from `PATH`; they don't install them.** A hook checks the tool's version
  and blocks the commit with a clear message when it is missing or wrong.
- **A hook's config ships beside its script**, and a consumer adds to it with arguments. A
  consumer never copies it.
- **Each hook has a test in `tests/`** that runs it in throwaway repositories, and
  `tests/prek.sh` runs it through prek as a consumer does. Tests build any secret they need at
  run time, so the repository holds none.

## Commands

```sh
bash tests/secret-scan.sh
bash tests/prek.sh    # commit first: prek installs the hook from HEAD
```
