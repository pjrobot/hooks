# Changelog

Releases of this repository, newest first. A release is a tag, `v<version>`, and covers every
hook in it.

## 0.1.0

- `secret-scan`: new. Scans the staged changes with Betterleaks 1.x, using its default rules
  less obvious placeholders, and blocks the commit on a finding. `--allow-path` and
  `--allow-regex` add to the shipped config for one repository.
