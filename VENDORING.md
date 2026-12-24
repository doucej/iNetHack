# Vendoring NetHack

`nethack/` is a [subtree](https://git-scm.com/docs/git-merge)
of upstream [NetHack](https://github.com/NetHack/NetHack) with our iOS changes
committed directly on top. There are no patch files: edit `nethack/`, build,
and commit as usual.

History records the pristine upstream tree as a "squash" commit, so comparing
against it needs no network, extra remote or vendor branch.

## Seeing our changes

```sh
tools/vendor.sh base                  # upstream commit we are based on
tools/vendor.sh diff --stat           # files we changed
tools/vendor.sh diff -- src/cmd.c     # one file (paths are relative to nethack/)
```

`diff` compares committed content (`HEAD`), not the working tree.

## Upgrading NetHack

Start from a clean working tree on a new branch:

```sh
tools/vendor.sh upgrade <release-tag> [full-commit-sha]
```

This records the new upstream tree as a squash commit and runs
`git merge -Xsubtree=nethack`. Non-overlapping changes merge automatically; the
rest become ordinary merge conflicts. Resolve them, commit,
then regenerate build outputs, build and play-test. A merge without conflicts
can still fail to compile or behave differently.

## Generated files

`nethack/src/tile.c` is committed build output, so it appears in the diff and
must be regenerated when tiles, objects or monsters change. With the current
5.0 tree, after `tools/build-lua-ios.sh` has run:

```sh
out=$(mktemp -d)
mkdir -p "$out/util" "$out/src" "$out/win/share" "$out/obj"
cp nethack/win/share/*.txt "$out/win/share/"
for src in win/share/tilemap.c src/{objects,monst,drawing,hacklib}.c; do
    clang -w -I nethack/include -I nethack/lib/lua-5.4.8/src \
        -DNOTTYGRAPHICS -DTILES_IN_GLYPHMAP -DNOMAIL \
        -c "nethack/$src" -o "$out/obj/$(basename "$src" .c).o"
done
clang "$out"/obj/*.o -o "$out/util/tilemap"
(cd "$out/util" && ./tilemap)
cp "$out/src/tile.c" nethack/src/tile.c
rm -rf "$out"
```

## Rules

- **Merge pull requests that touch subtree history with "Create a merge
  commit".** Squashing or rebasing them discards the upstream record and breaks
  both commands above.
- Do not rebase a branch across a subtree merge.
- Keep changes to upstream files small. New iOS-only code never conflicts when
  it lives in its own files.
