#! /usr/bin/env bash
# Copies the shared addons from the MeatEngine repo into addons/:
#   bdg_retro_menu, bdg_context, bdg_hex, gdUnit4
# Edit those addons in MeatEngine, not here, then re-run this script and commit.
#
# Usage: ./sync_addons.sh [--check] [path-to-MeatEngine]
#   --check   only list what would change (rsync dry run); change nothing
# The source defaults to $MEATENGINE_DIR, then ../MeatEngine next to this repo.
# rsync --delete makes each addon folder an exact copy, so a file that was
# removed upstream is removed here too.
set -euo pipefail

root="$(cd "$(dirname "$0")" && pwd)"
check=0
if [ "${1:-}" = "--check" ]; then
	check=1
	shift
fi
src="${1:-${MEATENGINE_DIR:-$root/../MeatEngine}}"

if [ ! -d "$src/addons" ]; then
	echo "sync_addons.sh: no addons folder at '$src'." >&2
	echo "Pass the MeatEngine path, or set MEATENGINE_DIR." >&2
	exit 1
fi

commit="$(git -C "$src" rev-parse --short HEAD 2>/dev/null || echo 'not a git repo')"
if [ -n "$(git -C "$src" status --porcelain addons 2>/dev/null)" ]; then
	commit="$commit, with uncommitted changes in addons/"
fi
echo "Source: $src ($commit)"

# Compare by checksum, not by timestamp: copies made at different times would
# otherwise all look changed.
flags=(-rlpc --delete)
if [ "$check" = 1 ]; then
	flags+=(--dry-run --itemize-changes)
	echo "Dry run: nothing will be changed."
fi

for name in bdg_retro_menu bdg_context bdg_hex gdUnit4; do
	mkdir -p "$root/addons/$name"
	echo "== $name"
	rsync "${flags[@]}" "$src/addons/$name/" "$root/addons/$name/"
done
echo "Done."
