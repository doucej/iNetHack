# Vendoring NetHack

The `nethack/` directory is a vendored copy of upstream [NetHack](https://github.com/NetHack/NetHack)
plus a small, explicit iOS delta. This document describes the scheme so the
tree can be upgraded (e.g. to 5.0.x) without repliying years of merge conflicts.

## Layout

| Path | Role |
|---|---|
| `vendor/nethack` branch | **Pristine** upstream tree, pinned to a release tag. Never commit to it. |
| `ios-patches/*.patch` | The complete iOS delta vs. the pinned tag, applied in lexical order. |
| `tools/sync-vendor.sh` | Rebuilds `nethack/` = pristine + patches (idempotent). |
| `nethack/` | Working tree: pristine + delta + generated artifacts. Never edit by hand except via a new patch. |

Current pin: **`NetHack-5.0.0_Released`** (commit `16ff591`) on branch
`vendor/nethack-5.0.0`. The previous 3.6.7 pin (`ed600d9`, branch
`vendor/nethack`) is kept around for diffing.

### What lives where

- **Pristine upstream** tracks only sources: `dat/*.des`, `help/`, `sys/unix/hints/`, etc.
  Upstream ships **no** compiled dungeon data.
- **`nethack/` additionally contains generated/tracked artifacts** that the Xcode
  build consumes but does not produce (they are NOT part of the patch):
  - compiled `dat/*.lev`, `dat/dungeon`, `dat/options`, `dat/data`, ... (via `lev_comp`/`dgn_comp`)
  - `include/date.h`, `include/onames.h`, `include/pm.h`, `include/vis_tab.{c,h}` (via `makedefs`)
  - `src/tile.c` (untracked; via `make tile.c`)
  - `nethack/dat/nhdat` (untracked; via `dlb` — see tasks.json)
  These survive `sync-vendor.sh` because it rsyncs **without `--delete`**.
  Use `tools/sync-vendor.sh --clean` to force full regeneration (then run the
  "Regenerate nhdat" / "Regenerate tile.c" VS Code tasks).
- **`nethack/win/iphone/`** is the iOS window backend (`iphone_procs`). It is
  part of the delta patch, not upstream.

## Adding a change to the vendored tree

1. Edit files under `nethack/` as needed and verify the app builds/runs.
2. Regenerate the delta patch (see below) and commit both together, so
   `nethack/` and `ios-patches/` never drift.

### Regenerating the delta patch

```zsh
# from repo root, with nethack/ in its final state:
rm -rf /tmp/vroot-a /tmp/vroot-b
git archive vendor/nethack | tar -x -C /tmp/vroot-a   # pristine
cp -R nethack /tmp/vroot-b                            # ours
rm -rf /tmp/vroot-a/.git /tmp/vroot-b/.git
diff -rq /tmp/vroot-a /tmp/vroot-b | grep differ |
  sed 's|^Files /tmp/vroot-a/||; s| and .*||' > /tmp/delta-files.txt
{ while read -r f; do
    git diff --no-index --src-prefix=a/ --dst-prefix=b/ "/tmp/vroot-a/$f" "/tmp/vroot-b/$f"
  done < /tmp/delta-files.txt
  # plus any files that exist only in ours (new files, e.g. win/iphone/):
  git diff --no-index --src-prefix=a/ --dst-prefix=b/ /dev/null nethack/<newfile>
} | sed -e 's|a/tmp/vroot-a/|a/nethack/|g; s|b/tmp/vroot-b/|b/nethack/|g' \
  > ios-patches/0001-nethack-<tag>-ios-delta.patch
```

Verify: `tools/sync-vendor.sh` must end with "0 differing files" and leave
`git status` clean.

## Upgrading to a new upstream release (e.g. 5.0.0)

The port is done **once, forward**, against the new pristine tree — we never
rebase our history onto upstream.

1. Fetch and pin the new tag on a fresh vendor branch:
   ```zsh
   git fetch nethack-upstream refs/tags/NetHack-5.0.0_Released:refs/tags/NetHack-5.0.0_Released
   git branch vendor/nethack-5.0.0 NetHack-5.0.0_Released
   # point tools/sync-vendor.sh at the new branch/tag
   ```
2. Extract the new pristine tree and attempt to apply the existing patch
   series (`git apply -p2 --3way` or `patch -p2`). Expect conflicts.
3. Resolve conflicts by porting each delta hunk onto the new code. Known
   5.0 hotspots (from upgrade research):
   - `src/cmd.c` — heavily rewritten (skills/spells rework)
   - `include/monst.h` — split; `monattk.h`/`monflag.h` now separate
   - `include/you.h`, `include/global.h` — reorganized
   - `src/windows.c` — window procs registry moved to `include/winprocs.h`
   - build system — Lua (`libnhlua.a`) replaces `lev_comp`/`dgn_comp` text
     generation; `makedefs` slimmer; `src/tile.c` now generated from
     `win/share/tilemap.c`
   - `src/options.c` — option parsing reworked
4. Regenerate the delta patch as a new numbered file (or replace 0001), verify
   with `sync-vendor.sh`, rebuild the Xcode app, and smoke-test in the
   simulator (see the build/test notes in repo memory / tasks.json).
5. Keep the old vendor branch around for diffing: `git diff
   vendor/nethack vendor/nethack-5.0.0 -- src/ include/` shows exactly what
   upstream changed.

## Remotes

- `nethack-upstream` → https://github.com/NetHack/NetHack.git (read-only,
  shallow-fetched tags only). Add with:
  `git remote add nethack-upstream https://github.com/NetHack/NetHack.git`
- `origin` / `upstream` are iNetHack forks; never merge from them into
  `vendor/nethack`.