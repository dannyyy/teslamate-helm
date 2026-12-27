#!/usr/bin/env bash
# Prints the pull request text for a TeslaMate update.
# Usage: hack/update-notes.sh <old> <new> <release.json from the GitHub API>
set -euo pipefail
old="$1" new="$2" release="$3"

cat <<EOF
Updates TeslaMate, its Grafana image and the dashboards from $old to $new.

**Before merging**
- [ ] The release notes contain no step the chart has to support, such as new settings
- [ ] The supported PostgreSQL versions in the chart README are still right
- [ ] The database is backed up before this version is installed

[Release notes](https://github.com/teslamate-org/teslamate/releases/tag/v$new) · [All changes](https://github.com/teslamate-org/teslamate/compare/v$old...v$new)

## Summary by TeslaMate

EOF
# Only the introduction. Without "@" and "#" being escaped, GitHub would notify contributors
# and link to unrelated issues of this repository.
jq -r '.body' "$release" | tr -d '\r' | sed '/^### /,$d' | sed -e 's/@/@<!-- -->/g' -e 's/#\([0-9]\)/#<!-- -->\1/g'
