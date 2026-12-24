#!/bin/zsh
# vendor.sh — inspect and upgrade the nethack/ git subtree (see VENDORING.md).
#
#   tools/vendor.sh base                          # upstream commit we are on
#   tools/vendor.sh diff [git-diff options]       # our delta against it
#   tools/vendor.sh upgrade <ref> [full-commit]   # 3-way merge a newer upstream
set -euo pipefail

PREFIX=nethack
URL=https://github.com/NetHack/NetHack.git

cd "$(dirname "$0")/.."

die() { print -u2 "error: $*"; exit 1; }

# Newest squash commit made by "git subtree"; its tree is pristine upstream.
squash_commit() {
    local commit
    commit=$(git log --topo-order -1 --format=%H --all-match \
        --grep="^Squashed '$PREFIX/'" --grep="^git-subtree-split: ")
    [[ -n "$commit" ]] || die "no subtree record found (shallow clone?)"
    print $commit
}

upstream_commit() {
    local squash
    squash=$(squash_commit)
    git log -1 --format=%B $squash | sed -n 's/^git-subtree-split: //p' | tail -1
}

case "${1:-}" in
    base)
        upstream_commit
        ;;
    diff)
        shift
        squash=$(squash_commit)
        git diff $squash "HEAD:$PREFIX" "$@"
        ;;
    upgrade)
        [[ -n "${2:-}" ]] || die "usage: $0 upgrade <ref> [full-commit]"
        [[ -z "$(git status --porcelain --untracked-files=no)" ]] ||
            die "commit or stash your changes first"
        old=$(squash_commit)
        git fetch --no-tags "$URL" "$2"
        new=$(git rev-parse 'FETCH_HEAD^{commit}')
        [[ -z "${3:-}" || "$new" == "$3" ]] || die "$2 is $new, expected $3"
        [[ "$new" != "$(upstream_commit)" ]] || die "already on $2"
        # Same record "git subtree --squash" makes, without copying upstream's
        # log (huge, and GitHub would act on its "#123" references).
        squash=$(printf "Squashed '%s/' content from %s\n\ngit-subtree-dir: %s\ngit-subtree-split: %s\n" \
            $PREFIX "$2" $PREFIX $new | git commit-tree "$new^{tree}" -p $old)
        if ! git merge --no-ff -Xsubtree=$PREFIX \
                -m "Vendoring: merge NetHack $2 into $PREFIX/" $squash; then
            print -u2 "\nIf there are conflicts: resolve them, 'git add' the files, then 'git commit'."
            exit 1
        fi
        ;;
    *)
        die "usage: $0 base | diff [options] | upgrade <ref> [full-commit]"
        ;;
esac
