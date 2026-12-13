#!/bin/zsh
#
# sync-vendor.sh — rebuild nethack/ from pristine upstream + iOS patch series.
#
# The pristine upstream tree lives on the vendor/nethack branch, pinned to an
# upstream release tag (see VENDORING.md). This script:
#
#   1. Verifies the vendor branch is checked out at the pinned tag.
#   2. Extracts the pristine tree (flat upstream layout: src/, include/, ...).
#   3. Applies every patch in ios-patches/ (paths are a/nethack/... so -p2
#      maps them onto the flat tree).
#   4. Rsyncs the result over ./nethack/ WITHOUT --delete, so generated and
#      tracked-but-generated artifacts (compiled dat/*.lev, tile.c, date.h,
#      util binaries, ...) survive. Use --clean to wipe them first and force
#      full regeneration via the VS Code build tasks.
#
# Usage:
#   tools/sync-vendor.sh          # sync in place (idempotent)
#   tools/sync-vendor.sh --clean  # wipe nethack/ first (regenerate data after)
#
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$REPO_ROOT"

VENDOR_BRANCH="vendor/nethack-5.0.0"
PINNED_TAG="NetHack-5.0.0_Released"
UPSTREAM_REMOTE="nethack-upstream"

CLEAN=0
if [[ "${1:-}" == "--clean" ]]; then
    CLEAN=1
fi

# --- 1. Verify the vendor branch pin -----------------------------------------
if ! git rev-parse --verify "$VENDOR_BRANCH" >/dev/null 2>&1; then
    echo "error: $VENDOR_BRANCH does not exist." >&2
    echo "Fetch it with:" >&2
    echo "  git fetch $UPSTREAM_REMOTE refs/tags/$PINNED_TAG:refs/tags/$PINNED_TAG" >&2
    echo "  git branch $VENDOR_BRANCH $PINNED_TAG" >&2
    exit 1
fi

PINNED_COMMIT="$(git rev-parse "$PINNED_TAG^{commit}")"
VENDOR_COMMIT="$(git rev-parse "$VENDOR_BRANCH")"
if [[ "$PINNED_COMMIT" != "$VENDOR_COMMIT" ]]; then
    echo "error: $VENDOR_BRANCH is not pinned to $PINNED_TAG." >&2
    echo "  vendor branch: $VENDOR_COMMIT" >&2
    echo "  tag:           $PINNED_COMMIT" >&2
    exit 1
fi
echo "vendor branch $VENDOR_BRANCH pinned to $PINNED_TAG ($(git rev-parse --short "$VENDOR_COMMIT"))"

# --- 2. Extract pristine tree -------------------------------------------------
WORKDIR="$(mktemp -d "${TMPDIR:-/tmp}/nethack-sync.XXXXXX")"
trap 'rm -rf "$WORKDIR"' EXIT

echo "extracting pristine tree ..."
git archive "$VENDOR_BRANCH" | tar -x -C "$WORKDIR"

# --- 3. Apply the iOS patch series --------------------------------------------
setopt null_glob
PATCHES=(ios-patches/*.patch)
if (( ${#PATCHES[@]} == 0 )); then
    echo "error: no patches found in ios-patches/" >&2
    exit 1
fi
for p in "${PATCHES}"; do
    echo "applying $p ..."
    if ! git -C "$WORKDIR" apply -p2 --whitespace=nowarn "$REPO_ROOT/$p"; then
        echo "error: $p failed to apply against pristine $PINNED_TAG." >&2
        echo "The pristine tree is left in $WORKDIR for inspection." >&2
        trap - EXIT
        exit 1
    fi
done

# --- 4. Sync into nethack/ ----------------------------------------------------
if (( CLEAN )); then
    echo "removing nethack/ (clean mode) ..."
    rm -rf nethack
fi
echo "syncing into nethack/ ..."
rsync -a "$WORKDIR"/ nethack/

# --- 5. Report drift -----------------------------------------------------------
echo
echo "done. Files in nethack/ that are not in pristine+patches (generated or"
echo "locally added, e.g. compiled dat/*.lev, tile.c, *.o):"
diff -rq "$WORKDIR" nethack 2>/dev/null | grep '^Only in nethack' | head -20 || true
COUNT=$(diff -rq "$WORKDIR" nethack 2>/dev/null | grep -c '^Only in nethack' || true)
DIFFS=$(diff -rq "$WORKDIR" nethack 2>/dev/null | grep -c 'differ' || true)
echo
echo "summary: $COUNT extra files/dirs, $DIFFS differing files (should be 0)"
if [[ "$DIFFS" != "0" ]]; then
    echo "error: sync did not reproduce nethack/ exactly." >&2
    exit 1
fi