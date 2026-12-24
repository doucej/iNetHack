# iNetHack 5.0 Acceptance Test Plan

Use this plan for regression testing before opening upstream PRs or distributing
a human-playtest build. Record the date, commit, Xcode version, OS/device, and
tester for each run.

## Agent execution contract

An automation agent should execute this file in order. It must not merely inspect
source or mark an item complete because the relevant code exists.

### Required capabilities

The agent needs:

- a shell with `git`, `gh`, `xcodebuild`, `xcrun`, and `simctl`;
- access to the repository and Xcode;
- an iPhone simulator and, when available, an iPad simulator;
- a method to inspect screenshots/accessibility and inject taps or keystrokes;
- debugger attachment (`lldb`) for the cases explicitly identified below;
- enough disk space for clean DerivedData/build outputs and evidence.

If a required capability is unavailable, mark the affected item `BLOCKED`, state
the missing capability, and continue with independent items. Do not report a
blocked item as passed.

### Safety and state rules

1. Work from a recorded commit. Do not fetch upstream answers, patches, or
   hidden solutions.
2. Never run broad destructive commands or uninstall the app during ordinary
   iteration. Simulator uninstall destroys the data container.
3. Before save/bones/death tests, copy valuable simulator state to a
   timestamped directory under `/tmp`.
4. Delete only an exact, inspected save/level/bones path when a test explicitly
   requires it.
5. Use one game state for destructive tests and a separate state for human
   playtest evidence.
6. Do not enable debug/explore mode and then claim the run validates normal-mode
   high score or bones behavior.
7. Stop after an unexpected crash, deadlock, panic, or data-loss event. Preserve
   logs and simulator state; do not repeatedly retry over the evidence.

### Automation rules

Use the simplest reliable method in this order:

1. Accessibility selection/tap.
2. Native app keyboard/touch input.
3. The project's `tools/nhkey.sh` helper.
4. Direct `lldb` event-queue injection.
5. Direct debugger selection of a controller row only when touch scrolling would
   select adjacent commands and the selected row has first been identified by
   its live menu model.

Do not send queued keys while a native menu, direction chooser, alert, or text
entry controller is active. After each injected action, inspect the live UI
before sending another action.

The two known false-positive traps are:

- `sokoban` entered as a name resolves to its parent main-dungeon depth; verify
  the actual Sokoban branch through the `?` wizard menu.
- Debug/explore mode suppresses normal scoring semantics and/or bones loading.
  Switch to normal play before those acceptance checks.

### Required result artifacts

For every run, create:

- `/tmp/inethack-regression-<timestamp>/results.md`
- `/tmp/inethack-regression-<timestamp>/commands.log`
- `/tmp/inethack-regression-<timestamp>/screenshots/`
- `/tmp/inethack-regression-<timestamp>/logs/`

At minimum, preserve:

- `git rev-parse HEAD`;
- `git status --short`;
- Xcode and platform versions;
- build logs and success/failure result;
- one screenshot for startup, gameplay, each modal failure/success, fixed level,
  Sokoban, high score, bones load, and iPad orientation;
- `record`, `logfile`, `paniclog` when they exist;
- final simulator data-file listing;
- binary architecture output from `lipo -info`;
- signed/unsigned status from `codesign -dv`.

`results.md` must contain one row per checkbox with `PASS`, `FAIL`, `BLOCKED`, or
`NOT RUN`, plus a path to supporting evidence. If a command emits noisy output
such as `Install Failed: Authorization is required`, do not infer failure:
launch the app, compare installed/build binary hashes, and record the confirmed
outcome.

### Completion report

End every agent run with:

```markdown
# iNetHack 5.0 Regression Result

- Commit:
- Branch:
- Date:
- Platforms exercised:
- Blocking failures: 0|N
- Passed:
- Failed:
- Blocked:
- Not run:
- Binary locations:
- Evidence root:
- Ready for human playtest: YES|NO

## Failures
1. ...

## Blocked checks
1. ...

## Risks/observations
1. ...
```

## Acceptance threshold

A build is ready for human playtesting only when:

- [ ] Every blocking item in sections 1 through 9 passes.
- [ ] No crash, deadlock, black screen, invisible modal, Lua-load failure, or
      unrecoverable save-state change occurs.
- [ ] The simulator and at least one physical iPhone run use the same commit.
- [ ] Test results are attached to the relevant PR or playtest release notes.

Section 10 may be deferred only when hardware or signing prevents it; record the
reason explicitly.

## 1. Run metadata

Fill in one row per run:

| Date | Commit | Build | Xcode/macOS | Device/simulator | Tester | Result |
|---|---|---|---|---|---|---|
| | | Simulator debug | | | | |
| | | iPhone/iPad device | | | | |
| | | Mac Catalyst | | | | |

Before testing:

- [ ] Start from a known commit and a clean build.
- [ ] Preserve the simulator data container during ordinary iteration. Do not
      uninstall unless intentionally resetting the run.
- [ ] Copy any valuable save and bones files before destructive tests.
- [ ] Run `git status --short` and record any intentional local differences.

## 2. Vendoring and build regression

From the repository root:

```sh
tools/build-lua-ios.sh all
tools/vendor.sh base
tools/vendor.sh diff --stat
git diff --exit-code
```

Pass criteria:

- [ ] `vendor.sh base` prints the upstream commit for the intended release.
- [ ] `vendor.sh diff` lists only intentional iOS changes and generated files.
- [ ] The build does not modify tracked files.
- [ ] Lua libraries exist for `iphonesimulator`, `iphoneos`, and `macosx`.
- [ ] The simulator Lua archive contains `arm64` and `x86_64`.
- [ ] The device Lua archive contains `arm64`.
- [ ] The Catalyst Lua archive contains `arm64` and `x86_64`.

Build all relevant products:

```sh
xcodebuild -project iNetHack.xcodeproj \
  -target iNetHack2 \
  -configuration Debug \
  -sdk iphonesimulator build \
  CODE_SIGNING_ALLOWED=NO \
  CONFIGURATION_BUILD_DIR=build/Debug-iphonesimulator

xcodebuild -project iNetHack.xcodeproj \
  -target iNetHack2 \
  -configuration Debug \
  -sdk iphoneos build \
  CODE_SIGNING_ALLOWED=NO \
  CONFIGURATION_BUILD_DIR=build/Debug-iphoneos

xcodebuild -project iNetHack.xcodeproj \
  -scheme iNetHack2 \
  -configuration Debug \
  -destination 'platform=macOS,variant=Mac Catalyst,id=00008103-001428D11AFB001E' \
  build \
  CODE_SIGNING_ALLOWED=NO \
  ARCHS='arm64 x86_64' \
  ONLY_ACTIVE_ARCH=NO \
  CONFIGURATION_BUILD_DIR=build/Debug-maccatalyst
```

- [ ] All three builds succeed.
- [ ] Simulator binary is `arm64 + x86_64`.
- [ ] Device binary is `arm64`.
- [ ] Catalyst binary is `arm64 + x86_64`.
- [ ] Physical-device or distributable Catalyst testing uses an Apple
      development-team signature.

## 3. Cold start and bundled data

On a clean container:

- [ ] Launch reaches role selection instead of terminating after about five
      seconds.
- [ ] No black-only screen persists after launch.
- [ ] Create a character and skip the tutorial.
- [ ] Dungeon level 1 renders.
- [ ] `Documents/nethack` contains the flat data tables and Lua level files.
- [ ] NetHack creates or reuses its expected save/level directory structure.
- [ ] A normal termination or background/foreground cycle does not orphan the
      game UI.

## 4. Touch, keyboard, and modal UI

### Gameplay input

- [ ] Tap movement in all directions works.
- [ ] A normal single tap in a far quadrant moves only one adjacent square in
      that direction. It must not travel to the tapped tile.
- [ ] The direction chooser opens and **ESC/cancel** returns to gameplay.
- [ ] Double-tap behavior follows the configured sensitivity without depending
      on `UITouch.tapCount`. The default is
      `0.5` seconds for compatibility with the original iNetHack behavior;
      sensitivity `0` disables it. A nonzero value allows the second tap to issue
      `run + last tapped direction`, not travel to the tapped tile.
- [ ] Exact-tile travel remains available only after panning or when NetHack is
      explicitly requesting a location (for example look/travel).
- [ ] A physical hardware keyboard moves with `hjklyubn`.
- [ ] Arrow keys, Return, Escape, Tab, Backspace, and Space are routed correctly.
- [ ] Toolbar buttons work without opening an unrelated direction/menu state.

### Native menus

- [ ] Extended command (`#`) opens a populated list, never an unexplained
      “empty list.”
- [ ] Arrow-key/Return navigation works on the main menu and extended-command
      lists where keyboard navigation is supported.
- [ ] Scroll the extended-command list without selecting an unintended row.
- [ ] Back/cancel returns to the gameplay thread and does not leave it blocked.
- [ ] `Options` and `Optionsfull` are visible.
- [ ] `Wizlevelport` is visible when playmode is `debug`.
- [ ] `getlin` fields start empty. No prompt is prefilled with `Elbereth`.

### Y/N prompts

- [ ] “Do you want to keep the save file?” appears as a centered
      `UIAlertController`, not an invisible action sheet.
- [ ] `y`, `n`, and three-or-more-choice prompts are reachable and responsive.
- [ ] A prompt can be answered once without duplicate game-thread progression.
- [ ] Repeat on iPhone, iPad portrait, and iPad landscape.
- [ ] The shortcut row is wholly above the bottom safe area.
- [ ] Rotate while gameplay is visible, then verify shortcut layers redraw and
      remain fully visible in both orientations.

## 5. Core gameplay smoke test

On an ordinary level:

- [ ] Move for at least 20 turns.
- [ ] Pick up an item.
- [ ] Drop or use an inventory item.
- [ ] Open the inventory and verify names, stack counts, worn/wielded state, and
      text remain aligned.
- [ ] For a stacked throwable item, tapping the row opens the amount picker,
      defaults to the full stack, and exposes an **All** action.
- [ ] Choose **All**, confirm the picker returns the full stack count, and verify
      NetHack throws the complete stack.
- [ ] Repeat for a dropped stacked item and confirm a one-item selection still
      bypasses the amount picker.
- [ ] Engage in combat and observe both hit and miss messages.
- [ ] Search, rest, look, or open a door.
- [ ] Enter a message-heavy situation and confirm `--More--`/message dismissal
      remains usable.
- [ ] Use stairs or another normal level transition.
- [ ] Save, terminate, relaunch, answer the keep-save prompt, and resume.
- [ ] Confirm the restored turn, HP, inventory, position, and level are unchanged
      apart from expected startup messages.

## 6. NetHack 5.0 fixed levels and Lua data

Use `#wizlevelport` with `playmode:debug` for targeted checks.

- [ ] Verify `#optionsfull` shows `playmode [debug]`.
- [ ] Teleport to `oracle` and wait for level creation to finish.
- [ ] Confirm the Oracle level has its expected fixed geometry, monsters, and
      room contents.
- [ ] Teleport to at least one other fixed/special level, such as a demon lair,
      Medusa, Castle, or Mines end.
- [ ] No “cannot load Lua file,” missing data, `impossible`, or panic message
      appears.
- [ ] Movement works after each fixed-level transition.
- [ ] Save/reload works from a fixed level.

### Sokoban

Do not use only the word `sokoban`; it resolves to the parent main-dungeon
depth and is a false positive.

- [ ] Use the wizard teleport `?` menu.
- [ ] Select the actual **Sokoban** dungeon entry, especially `soko4`, rather
      than “Stair to Sokoban: 10.”
- [ ] Confirm the map is a traditional Sokoban puzzle with boulders, pits/holes,
      Sokoban wall tiles, and constrained corridors.
- [ ] If debugger inspection is available, confirm the current dungeon number
      equals `sokoban_dnum` and `sokoban_rules=1`.
- [ ] Push or attempt to push a boulder and observe correct movement rules.
- [ ] Fill a pit/hole if practical.
- [ ] Leave and return to the Sokoban level.
- [ ] Save and restore while in Sokoban.
- [ ] Inventory, pet, position, level, and puzzle state survive restore.

## 7. Tiles and rendering

Run with the default legacy-compatible tileset and with `Nevanda 5.0`.

- [ ] Walls, floors, corridors, hero, pet, items, stairs, doors, traps, boulders,
      and pits align with their logical tiles.
- [ ] No icon is visibly offset by one glyph slot.
- [ ] All 5.0 glyph slots render without a crash or persistent blank tile.
- [ ] Unidentified items are not revealed through the wrong tileset mapping.
- [ ] Tile animation still works where enabled.
- [ ] `Textmode` and color inversion remain readable.
- [ ] Rotate or resize supported surfaces and confirm the map remains aligned.

## 8. Save, crash recovery, high score, and bones

### Save recovery

- [ ] Save through NetHack and relaunch normally.
- [ ] Answer `y` to retain a recovered/abnormally terminated save.
- [ ] Verify the save still restores and the app reaches positional input.
- [ ] Exercise the equivalent prompt on iPhone and iPad.

### High score

Debug/explore deaths do not validate normal score handling.

- [ ] Start or switch to normal play before the death test.
- [ ] Confirm neither debug nor explore mode is active.
- [ ] Die normally at a nontrivial depth.
- [ ] Complete inventory identification/end-of-game prompts.
- [ ] `record` contains a plausible entry with the expected role, depth, score,
      and death cause.
- [ ] The entire top-ten list appears as one scrollable screen, not as one OK
      modal per line.
- [ ] Dismissing the top-ten screen requires one confirmation.
- [ ] Relaunch and view the top-score list successfully.

### Bones

Bones creation is deliberately probabilistic and low-depth creation may fail.

- [ ] Perform the bones test in normal play with bones enabled.
- [ ] Prefer a dungeon level at depth 20 or greater.
- [ ] After death, check `Documents/nethack` for `bonD<dungeon>.<level>`.
- [ ] If no bones were generated, repeat with a new randomized run; do not treat
      the first miss as a defect.
- [ ] Preserve the generated bones file.
- [ ] Start a new non-explore game and enter the matching level.
- [ ] Confirm NetHack loads the bones level or presents its bones confirmation.
- [ ] Verify a ghost and/or prior death monster/possessions are present.
- [ ] Declining `Unlink bones?` preserves the file for repeat testing.
- [ ] The next entry/cleanup path does not corrupt the bones file or panic.

## 9. Platform matrix

### iPhone simulator

- [ ] Launch and play on the current primary iPhone simulator.
- [ ] Exercise role selection, gameplay, save prompt, menus, text entry, fixed
      levels, Sokoban, and rotation if supported.
- [ ] Reinstall without uninstalling and verify the existing save survives.
- [ ] Do not trust an `Install Failed: Authorization is required` line alone;
      confirm by launching and comparing the installed binary hash with the
      build binary.

### Physical iPhone

- [ ] Install a signed build on the iPhone.
- [ ] Verify touch input, direction overlay, onscreen shortcuts, modal prompts,
      keyboard dismissal, inventory, and save/restore.
- [ ] Attach a physical keyboard and repeat the keyboard subset.
- [ ] Repeat the cold-start and background/foreground tests.

### iPad

- [ ] Install and launch on iPad Pro 11-inch or equivalent.
- [ ] Character creation and native menu rows span the screen cleanly.
- [ ] Y/N and three-choice alerts are centered and fully visible in portrait.
- [ ] Rotate during gameplay, text entry, inventory, and an active alert.
- [ ] Repeat those checks in landscape.
- [ ] Verify touch targets remain reachable and the map/input toolbar do not
      overlap navigation or the home indicator.
- [ ] Save/restore in both orientations.

### Mac Catalyst on Apple Silicon

- [ ] Build with **My Mac (Mac Catalyst)**.
- [ ] Launch a signed build and start a game.
- [ ] Verify keyboard, window resizing, menus, alerts, save paths, and
      foreground/background behavior.
- [ ] Confirm the binary has `arm64`.

### Mac Catalyst on Intel

- [ ] Check out the same commit on macOS 12.0 or newer.
- [ ] Run:

  ```sh
  tools/build-lua-ios.sh catalyst
  ```

- [ ] Select **My Mac (Mac Catalyst)** in Xcode and sign with a development
      team.
- [ ] Launch and repeat the gameplay smoke test.
- [ ] Confirm the binary contains `x86_64`.
- [ ] Do not use the “Designed for iPad” destination for the Intel Mac; it
      requires Apple Silicon. Catalyst is the Intel path.

## 10. Failure capture and triage

For any failure, capture:

- [ ] Commit and branch.
- [ ] Device/simulator and OS version.
- [ ] Xcode version and target/destination.
- [ ] Reproduction steps and whether the save was retained.
- [ ] Screenshot or short video.
- [ ] Accessibility description for invisible UI, if available.
- [ ] Thread backtrace if the game is blocked.
- [ ] `paniclog`, `logfile`, and relevant NetHack save/bones filenames.
- [ ] Whether the app is waiting for positional input, a native menu, a Y/N
      prompt, or `getlin`.

Known diagnostic pattern:

```text
NethackEventQueue waitForNextEvent
iphone_nh_poskey
```

means normal game input is waiting. A native menu blocks in
`displayMenuWindow:`; queue key injection will not dismiss it.

## 11. Acceptance sign-off

- [ ] All blocking items pass.
- [ ] No unresolved crash/data-loss issue remains.
- [ ] iPhone human playtest completed for at least 30 minutes.
- [ ] iPad human playtest completed for at least 15 minutes.
- [ ] Catalyst human playtest completed on Apple Silicon or Intel.
- [ ] Results documented in the stacked PR.

Tester:

Date:

Commit:

Notes:
